// Uang (artboard F-*): Buku Kas, catat kas, transfer, Hutang Piutang, bayar hutang, modal & dividen, rekonsiliasi, tagihan lain.
import 'hpp.dart' show pilihDariDaftar;
import '../../core/template_chat.dart';
import 'dart:convert' show latin1;
import 'dart:math' as math;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/aturan_mutasi.dart';
import '../../core/akuntansi.dart' show BebanRutin, KELOMPOK_BEBAN, bacaKategoriBeban, normalTanggal, refBebanRutin;
import '../../core/entities.dart';
import '../../core/excel_service.dart';
import '../../core/helpers.dart' show BarisMutasiBank, Formatters, ImporMutasiBank, PREFIX_MUTASI_KELUAR, PREFIX_MUTASI_MASUK, KATEGORI_EKUITAS, KATEGORI_PEMAKAIAN_OWNER, KATEGORI_SALDO_AWAL, KATEGORI_TRANSFER_INTERNAL, PREFIX_KREDIT_CUSTOMER;
import '../../core/indopack_repository.dart';
import '../../core/kategori_kas.dart';
import '../../core/laporan_excel.dart';
import '../../core/mutasi_bayar.dart';
import '../../core/payment_methods.dart';
import '../../core/vps_sync_client.dart';
import '../../core/xlsx.dart' show bacaBarisXlsx;
import '../../core/pdf_service.dart';
import '../app.dart';
import '../bukti.dart';
import '../data.dart' show namaCustomer;
import '../format.dart';
import '../kit.dart';
import '../nav.dart';
import '../widgets.dart';
import '../widgets/indopack_bento_kit.dart';
import '../widgets/interactive_bank_wallet_stack.dart';
import '../widgets/stitch_exact_components.dart';
import 'aturan_mutasi.dart';
import 'ekspor.dart' show bagikanXlsx, pilihPeriodeEkspor;
import 'order_sheets.dart' show pilihTanggal;

bool _sah(CashflowTransactionEntity t) => !const {'Menunggu Persetujuan', 'Ditolak', 'PENDING', 'REJECTED'}.contains(t.statusApproval);

/// CashflowViewModel.exportCashflowExcelWithRange Kotlin: saldo awal = semua kas sebelum periode (termasuk saldo awal rekening).
Future<void> _eksporExcel(BuildContext context) async {
  final p = await pilihPeriodeEkspor(context);
  if (p == null) return;
  try {
    final semua = gk.db.store.cashflowTransactions.values.where(_sah).toList();
    final sebelum = semua.where((t) => normalTanggal(t.tanggal).compareTo(p.dari) < 0);
    final saldoAwal = sebelum.fold(0.0, (a, t) => a + (t.tipe.toUpperCase() == 'MASUK' ? t.nominal : -t.nominal));
    final txs = semua.where((t) => normalTanggal(t.tanggal).compareTo(p.dari) >= 0 && normalTanggal(t.tanggal).compareTo(p.sampai) <= 0).toList();
    final profil = gk.db.store.companyProfile;
    final xlsx = LaporanExcel.cashflowBukuKas(
      txs,
      saldoAwal,
      namaUsaha: (profil?.namaPerusahaan ?? '').trim().isEmpty ? 'Indopack Lestari' : profil!.namaPerusahaan.trim(),
      hutangPiutang: gk.db.store.hutangPiutangs,
      kelompokBeban: bacaKategoriBeban(profil?.kategoriBeban),
    );
    await bagikanXlsx(xlsx, 'Buku_Kas_${p.dari}_sd_${p.sampai}.xlsx');
  } catch (e) {
    if (context.mounted) toast(context, 'Gagal export: $e');
  }
}

/// Nama rekening sebuah transaksi (Kas Tunai bila tanpa sumber dana & tunai).
String rekeningTx(CashflowTransactionEntity t) {
  final s = t.sumberDana?.trim();
  if (s != null && s.isNotEmpty) return s;
  return t.metodePembayaran.toLowerCase().contains('tunai') ? 'Kas Tunai' : 'Bank';
}

Map<String, double> saldoPerRekening() {
  final m = <String, double>{};
  for (final t in gk.db.store.cashflowTransactions.values.where(_sah)) {
    m.update(rekeningTx(t), (v) => v + (t.tipe == 'MASUK' ? t.nominal : -t.nominal), ifAbsent: () => t.tipe == 'MASUK' ? t.nominal : -t.nominal);
  }
  return m;
}

String nomorWa(String? hp) {
  var n = (hp ?? '').replaceAll(RegExp(r'[^0-9]'), '');
  if (n.startsWith('0')) n = '62${n.substring(1)}';
  return n;
}

// ───────────────────────── Cashflow ─────────────────────────

class CashflowScreen extends StatefulWidget {
  const CashflowScreen({super.key});

  @override
  State<CashflowScreen> createState() => _CashflowScreenState();
}

class _CashflowScreenState extends State<CashflowScreen> {
  String _f = 'Semua';

  @override
  Widget build(BuildContext context) => Live(builder: (context) {
        final now = DateTime.now();
        final bulan = '${now.year}-${now.month.toString().padLeft(2, '0')}';
        final semua = gk.db.store.cashflowTransactions.values.where(_sah).toList()
          ..sort((a, b) => normalTanggal(b.tanggal).compareTo(normalTanggal(a.tanggal)) != 0 ? normalTanggal(b.tanggal).compareTo(normalTanggal(a.tanggal)) : b.timestamp.compareTo(a.timestamp));
        final bulanIni = semua.where((t) => normalTanggal(t.tanggal).startsWith(bulan) && t.kategori != KATEGORI_TRANSFER_INTERNAL && t.kategori != KATEGORI_SALDO_AWAL).toList();
        final masuk = bulanIni.where((t) => t.tipe == 'MASUK').fold(0.0, (a, t) => a + t.nominal);
        final keluar = bulanIni.where((t) => t.tipe == 'KELUAR').fold(0.0, (a, t) => a + t.nominal);
        final saldo = saldoPerRekening();
        final total = saldo.values.fold(0.0, (a, b) => a + b);
        final rek = saldo.keys.toList();
        final list = semua.where((t) {
          return switch (_f) { 'Semua' => true, 'Masuk' => t.tipe == 'MASUK', 'Keluar' => t.tipe == 'KELUAR', _ => rekeningTx(t) == _f };
        }).take(80).toList();
        final perHari = <String, List<CashflowTransactionEntity>>{};
        for (final t in list) {
          perHari.putIfAbsent(normalTanggal(t.tanggal), () => []).add(t);
        }
        final menunggu = gk.db.store.cashflowTransactions.values.where((t) => t.statusApproval == 'Menunggu Persetujuan').length;
        return GkPage(
          title: 'Arus Kas & Multi-Bank',
          subtitle: 'Rekonsiliasi & Mutasi · ${bulanPendek[now.month - 1]} ${now.year}',
          back: true,
          actions: [
            GkIconButton(icon: Icons.account_balance_wallet_outlined, label: 'Saldo Awal', onTap: () => _saldoAwalDialog(context)),
            GkIconButton(icon: Icons.table_chart_outlined, label: 'Ekspor Excel', onTap: () => _eksporExcel(context)),
          ],
          children: [
            Builder(builder: (context) {
              final rekAktif = gk.rekening.all.where((m) => m.aktif).toList();
              final byId = <String, double>{
                for (final m in rekAktif) m.id: saldo[m.nama] ?? 0.0,
              };
              return Interactive3DBankCardStack(
                totalSaldo: total,
                rekeningAktif: rekAktif,
                rekeningUtama: gk.rekening.utama ?? rekAktif.firstOrNull,
                saldoPerRekening: byId,
                onCatatKas: (m) => catatKasSheet(context, rekeningAwal: m),
              );
            }),
            if (menunggu > 0) ...[
              gap10,
              IndoPackActionAlertStrip(
                message: '$menunggu transaksi kas menunggu persetujuan Owner',
                actionLabel: 'Periksa',
                onAction: () => bukaRute(context, 'approvals'),
              ),
            ],
            const SizedBox(height: 14),
            // Stitch 17: Bilah aksi cepat pill (+ Catat Kas, Transfer Bank, Rekonsiliasi, Hutang)
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              clipBehavior: Clip.none,
              child: Row(
                children: [
                  StitchHeaderCtaPill(
                    label: 'Catat Kas',
                    icon: Icons.add_rounded,
                    onTap: () => catatKasSheet(context),
                  ),
                  const SizedBox(width: 8),
                  _CashflowQuickPill(
                    icon: Icons.swap_horiz_rounded,
                    iconColor: const Color(0xFF1D4ED8),
                    label: 'Transfer Bank',
                    onTap: () => transferSheet(context),
                  ),
                  const SizedBox(width: 8),
                  _CashflowQuickPill(
                    icon: Icons.fact_check_outlined,
                    iconColor: const Color(0xFF15803D),
                    label: 'Rekonsiliasi',
                    onTap: () => bukaRute(context, 'rekonsiliasi'),
                  ),
                  const SizedBox(width: 8),
                  _CashflowQuickPill(
                    icon: Icons.request_quote_outlined,
                    iconColor: GK.amber,
                    label: 'Hutang Piutang',
                    onTap: () => bukaRute(context, 'hutang_piutang'),
                  ),
                  if (gk.lihatSemua) ...[
                    const SizedBox(width: 8),
                    _CashflowQuickPill(
                      icon: Icons.account_balance_wallet_outlined,
                      iconColor: GK.ink,
                      label: 'Modal & Dividen',
                      onTap: () => bukaRute(context, 'modal'),
                    ),
                  ],
                  const SizedBox(width: 8),
                  _CashflowQuickPill(
                    icon: Icons.menu_book_outlined,
                    iconColor: StitchTokens.primary,
                    label: 'Jurnal Umum',
                    onTap: () => bukaRute(context, 'jurnal'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Mutasi Kas Multi-Bank', style: TextStyle(fontFamily: GK.font, fontSize: 15, fontWeight: FontWeight.w800, color: GK.ink)),
                      Text(
                        'Masuk ${rpRingkas(masuk)} · Keluar ${rpRingkas(keluar)}',
                        style: TextStyle(fontFamily: GK.font, fontSize: 11.5, fontWeight: FontWeight.w600, color: GK.muted),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                InkWell(
                  onTap: () async {
                    final pilih = await pilihDariDaftar(context, 'Filter Mutasi Kas', [
                      ('Semua', 'Semua Bank & Tipe'),
                      ('Masuk', 'Kas Masuk Saja'),
                      ('Keluar', 'Kas Keluar Saja'),
                      for (final r in rek) (r, 'Rekening: $r'),
                    ]);
                    if (pilih != null && mounted) setState(() => _f = pilih);
                  },
                  borderRadius: BorderRadius.circular(999),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                    decoration: BoxDecoration(
                      color: GK.surface,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: GK.line),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(_f == 'Semua' ? 'Semua Bank' : _f, style: TextStyle(fontFamily: GK.font, fontSize: 12, fontWeight: FontWeight.w700, color: StitchTokens.info)),
                        const SizedBox(width: 4),
                        const Icon(Icons.keyboard_arrow_down_rounded, size: 16, color: StitchTokens.info),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            for (final e in perHari.entries) ...[
              StitchCard(
                padding: EdgeInsets.zero,
                child: Column(
                  children: [
                    Container(
                      padding: const EdgeInsets.fromLTRB(14, 11, 14, 10),
                      decoration: BoxDecoration(
                        color: GK.segBg,
                        border: Border(bottom: BorderSide(color: GK.line)),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              _judulHari(e.key),
                              style: TextStyle(fontFamily: GK.font, fontSize: 12, fontWeight: FontWeight.w800, color: GK.ink),
                            ),
                          ),
                          Text(
                            '${e.value.length} Mutasi · ${_selisih(e.value)}',
                            style: TextStyle(fontFamily: GK.font, fontSize: 11.5, fontWeight: FontWeight.w700, color: GK.muted),
                          ),
                        ],
                      ),
                    ),
                    for (final (i, t) in e.value.indexed) ...[
                      if (i > 0) Divider(height: 1, color: GK.line),
                      Padding(padding: const EdgeInsets.symmetric(horizontal: 14), child: _BarisKas(t)),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 12),
            ],
            if (perHari.isEmpty)
              const EmptyState(icon: Icons.account_balance_wallet_outlined, title: 'Belum ada transaksi', message: 'Pembayaran invoice, hutang dan catat kas manual muncul di sini.'),
          ],
        );
      });

  static String _judulHari(String iso) {
    final d = parseTgl(iso);
    if (d == null) return iso;
    final n = DateTime.now();
    if (d.year == n.year && d.month == n.month && d.day == n.day) return 'Hari ini';
    return '${hariPendek[d.weekday - 1]}, ${tglPendek(d)}';
  }

  static String _selisih(List<CashflowTransactionEntity> l) {
    final v = l.fold(0.0, (a, t) => a + (t.tipe == 'MASUK' ? t.nominal : -t.nominal));
    return '${v >= 0 ? '+' : '−'} ${rpRingkas(v.abs())}';
  }

  /// Saldo awal per rekening (cara Odoo: jurnal pembuka Kas lawan Ekuitas Saldo Awal), tersimpan di cloud.
  static Future<void> _saldoAwalDialog(BuildContext context) async {
    final sudah = gk.repo.saldoAwalPerRekening();
    final rekening = <String, bool>{
      for (final m in gk.rekening.all.where((m) => m.aktif)) m.nama: m.tunai,
      for (final n in sudah.keys) n: sudah[n]!.metodePembayaran.toLowerCase().contains('tunai'),
    };
    final ctrl = {
      for (final n in rekening.keys) n: TextEditingController(text: sudah[n] == null ? '' : angka(sudah[n]!.nominal.round())),
    };
    final tglCtrl = TextEditingController(text: sudah.values.firstOrNull?.tanggal ?? Formatters.getCurrentDateStr());
    await showGkSheet<void>(
      context,
      title: 'Saldo awal rekening',
      builder: (ctx) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Note('Isi uang yang ada di tiap rekening saat mulai pakai app. Tersimpan di cloud, sama di semua HP, dan tidak dihitung sebagai laba.'),
          gap10,
          if (rekening.isEmpty) Text('Tambah rekening dulu di Pengaturan > Rekening.', style: tMuted),
          for (final n in rekening.keys) ...[
            GkField(label: n, controller: ctrl[n]!, prefix: 'Rp ', keyboard: TextInputType.number, white: true),
            gap10,
          ],
          GkField(label: 'Tanggal mulai (yyyy-MM-dd)', controller: tglCtrl, white: true),
          const SizedBox(height: 16),
          GkButton('Simpan saldo awal', wide: true, onTap: () async {
            await gk.act(
              context,
              (r) async {
                for (final n in rekening.keys) {
                  await r.setSaldoAwalRekening(n, parseAngka(ctrl[n]!.text).toDouble(), tglCtrl.text.trim(), tunai: rekening[n]!);
                }
              },
              done: 'Saldo awal disimpan',
            );
            if (ctx.mounted) Navigator.pop(ctx);
          }),
        ],
      ),
    );
  }
}

class _BarisKas extends StatelessWidget {
  const _BarisKas(this.t);
  final CashflowTransactionEntity t;

  @override
  Widget build(BuildContext context) {
    final masuk = t.tipe == 'MASUK';
    final inv = t.invoiceId == null ? null : gk.db.store.invoices[t.invoiceId];
    return GkTile(
      leading: IconBox(masuk ? Icons.south_west_rounded : Icons.north_east_rounded, soft: masuk ? Soft.ok : Soft.red),
      title: inv != null ? namaCustomer(inv.customerId) : (t.keterangan.isEmpty ? t.kategori : t.keterangan),
      subWidget: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (inv != null)
          Text.rich(
              TextSpan(
                children: [
                  TextSpan(text: inv.nomorInvoice, style: TextStyle(fontFamily: GK.font, fontSize: 12, fontWeight: FontWeight.w600, fontFeatures: const [FontFeature.tabularFigures()], color: GK.redDeep)),
                  TextSpan(text: ' · ${t.kategori} · ${rekeningTx(t)}', style: tSmall),
                ],
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            )
        else
          Text('${t.kategori} · ${rekeningTx(t)}', style: tSmall, maxLines: 1, overflow: TextOverflow.ellipsis),
        // Baris sendiri: di layar sempit baris di atas terpotong, dan pencatat harus tetap terbaca.
        if (tandaOleh(t.oleh).isNotEmpty) Text(tandaOleh(t.oleh).substring(3), style: tSmall, maxLines: 1, overflow: TextOverflow.ellipsis),
      ]),
      onTap: () => _detailKasSheet(context, t),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if ((t.buktiPath ?? '').isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => lihatFotoBukti(context, t.buktiPath!, judul: 'Foto Nota: ${t.kategori}'),
                child: Icon(Icons.receipt_rounded, size: 16, color: GK.amber),
              ),
            ),
          Text('${masuk ? '+' : '−'}${angka(t.nominal)}', style: TextStyle(fontWeight: FontWeight.w800, color: masuk ? GK.ok : GK.redDeep)),
        ],
      ),
    );
  }
}

Future<void> _detailKasSheet(BuildContext context, CashflowTransactionEntity t) {
  final masuk = t.tipe == 'MASUK';
  final inv = t.invoiceId == null ? null : gk.db.store.invoices[t.invoiceId];
  final refJurnal = t.referensiTransaksi?.isNotEmpty == true
      ? t.referensiTransaksi!
      : (inv?.nomorInvoice.isNotEmpty == true ? inv!.nomorInvoice : t.id);

  return showGkSheet<void>(
    context,
    title: 'Detail transaksi kas',
    builder: (context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      GkCard(
        leafL: true,
        tone: masuk ? Tone.ok : Tone.red,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(masuk ? 'Kas masuk' : 'Kas keluar', style: const TextStyle(color: Color(0xFFD9D5CD), fontWeight: FontWeight.w600)),
          Text(rp(t.nominal), style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800)),
          Text('${t.kategori} · ${rekeningTx(t)}', style: const TextStyle(color: Color(0xFFD9D5CD), fontSize: 13)),
        ]),
      ),
      gap14,
      GkCard(
        child: Column(children: [
          KV('Tanggal', tglHari(DateTime.parse(normalTanggal(t.tanggal)))),
          KV('Kategori', t.kategori),
          KV('Rekening', rekeningTx(t)),
          if (t.keterangan.isNotEmpty) KV('Keterangan', t.keterangan),
          if (t.referensiTransaksi != null && t.referensiTransaksi!.isNotEmpty) KV('Referensi', t.referensiTransaksi!),
          if (inv != null) KV('Invoice', inv.nomorInvoice),
          if (tandaOleh(t.oleh).isNotEmpty) KV('Pencatat', tandaOleh(t.oleh).substring(3)),
        ]),
      ),
      gap14,
      _LampiranKasSection(
        txId: t.id,
        buktiUtama: t.buktiPath,
        judulKonteks: '${t.kategori} · ${rp(t.nominal)}',
      ),
      gap14,
      Row(children: [
        if (inv != null) ...[
          Expanded(
            child: GkButton('Buka invoice', kind: BtnKind.outline, icon: Icons.receipt_long_rounded, onTap: () {
              Navigator.pop(context);
              bukaRute(context, 'order:${inv.id}');
            }),
          ),
          const SizedBox(width: 10),
        ],
        Expanded(
          child: GkButton('Lihat jurnal', kind: BtnKind.tonal, icon: Icons.menu_book_outlined, onTap: () {
            Navigator.pop(context);
            bukaRute(context, 'jurnal:$refJurnal');
          }),
        ),
      ]),
    ]),
  );
}

class _LampiranKasSection extends StatefulWidget {
  const _LampiranKasSection({
    required this.txId,
    this.buktiUtama,
    required this.judulKonteks,
  });

  final String txId;
  final String? buktiUtama;
  final String judulKonteks;

  @override
  State<_LampiranKasSection> createState() => _LampiranKasSectionState();
}

class _LampiranKasSectionState extends State<_LampiranKasSection> {
  List<Map<String, dynamic>> _items = const [];
  bool _loading = true;
  bool _busy = false;
  String? _err;

  @override
  void initState() {
    super.initState();
    _muat();
  }

  Future<void> _muat() async {
    setState(() {
      _loading = true;
      _err = null;
    });
    try {
      final list = await VpsSyncClient.listAttachments(isPo: false, id: widget.txId);
      if (!mounted) return;
      setState(() {
        _items = list;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _err = '$e';
        _loading = false;
      });
    }
  }

  Future<void> _tambah() async {
    if (_busy) return;
    final url = await ambilFotoBukti(
      context,
      judul: 'Tambah Lampiran Kas',
      entityType: 'transaction',
      entityId: widget.txId,
    );
    if (url == null || url.isEmpty) return;
    setState(() => _busy = true);
    try {
      final updated = await VpsSyncClient.addAttachment(
        isPo: false,
        id: widget.txId,
        payload: {
          'url': url,
          'name': 'Lampiran_${DateTime.now().millisecondsSinceEpoch}.jpg',
          'mimeType': 'image/jpeg',
          'docType': 'BUKTI_KAS',
        },
      );
      if (!mounted) return;
      setState(() => _items = updated);
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Lampiran berhasil ditambahkan.')));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Gagal menambah lampiran: $e')));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _hapus(String attId) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final updated = await VpsSyncClient.deleteAttachment(
        isPo: false,
        id: widget.txId,
        attId: attId,
      );
      if (!mounted) return;
      setState(() => _items = updated);
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Lampiran dihapus.')));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Gagal menghapus lampiran: $e')));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final utama = (widget.buktiUtama ?? '').trim();
    final punyaUtamaDiList = utama.isNotEmpty && _items.any((it) => (it['url'] ?? '').toString().trim() == utama);
    final gabungan = <Map<String, dynamic>>[
      if (utama.isNotEmpty && !punyaUtamaDiList)
        {
          'id': '__utama__',
          'url': utama,
          'name': 'Bukti Utama',
          'docType': 'BUKTI_UTAMA',
          'mimeType': utama.toLowerCase().endsWith('.pdf') ? 'application/pdf' : 'image/jpeg',
        },
      ..._items,
    ];

    return GkCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Lampiran & Bukti (${gabungan.length})',
                  style: tB,
                ),
              ),
              GkButton(
                _busy ? 'Mengunggah...' : '+ Tambah',
                kind: BtnKind.tonal,
                small: true,
                icon: Icons.attach_file_rounded,
                onTap: _busy ? null : _tambah,
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (_loading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: LinearProgressIndicator(minHeight: 2),
            )
          else if (_err != null && gabungan.isEmpty)
            Text('Belum bisa memuat daftar lampiran dari server.', style: tSmall)
          else if (gabungan.isEmpty)
            Text('Belum ada file bukti terlampir.', style: tMuted)
          else
            for (final att in gabungan) ...[
              Builder(builder: (context) {
                final url = (att['url'] ?? '').toString();
                final mime = (att['mimeType'] ?? '').toString();
                final name = (att['name'] ?? att['docType'] ?? 'Lampiran').toString();
                final isPdf = mime.toLowerCase().contains('pdf') || url.toLowerCase().endsWith('.pdf');
                final attId = (att['id'] ?? '').toString();
                final canDelete = attId.isNotEmpty && attId != '__utama__';
                return GkTile(
                  leading: IconBox(
                    isPdf ? Icons.picture_as_pdf_rounded : Icons.image_outlined,
                    soft: isPdf ? Soft.red : Soft.gray,
                  ),
                  title: name,
                  sub: isPdf ? 'Dokumen PDF · Ketuk untuk buka' : 'Foto Bukti · Ketuk untuk perbesar',
                  onTap: url.isEmpty
                      ? null
                      : () => bukaLampiranBukti(
                            context,
                            url,
                            judul: '${widget.judulKonteks} · $name',
                            mimeType: mime,
                            namaFile: name,
                          ),
                  trailing: canDelete
                      ? IconButton(
                          icon: Icon(Icons.delete_outline_rounded, size: 20, color: GK.muted),
                          onPressed: _busy ? null : () => _hapus(attId),
                        )
                      : Icon(Icons.open_in_new_rounded, size: 18, color: GK.muted),
                );
              }),
            ],
        ],
      ),
    );
  }
}

// ───────────────────────── Catat kas & transfer ─────────────────────────

const _katMasuk = ['Penjualan tunai lain', 'Jual scrap', 'Bunga bank', 'Pendapatan lain'];

/// Isian awal ([masukAwal], [jumlahAwal], ...) dipakai Rekonsiliasi untuk mencatat mutasi bank yang belum ada di buku kas.
Future<void> catatKasSheet(BuildContext context, {bool masukAwal = false, double? jumlahAwal, String? tanggalAwal, String? keteranganAwal, String? kategoriAwal, bool rekeningBank = false, PaymentMethod? rekeningAwal}) {
  var masuk = masukAwal;
  // Kategori keluar dari Pengaturan → Kategori beban (tersinkron); masuk bawaan; + yang pernah dipakai.
  List<String> kategori(bool m) => daftarKategoriKas(m);
  final daftarAwal = kategori(masuk);
  var kat = kategoriAwal != null && daftarAwal.contains(kategoriAwal) ? kategoriAwal : (kategoriAwal != null ? 'Lainnya' : daftarAwal.first);
  final jumlah = TextEditingController(text: jumlahAwal == null ? '' : angka(jumlahAwal.round())), ket = TextEditingController(text: keteranganAwal);
  final katLain = TextEditingController(text: kategoriAwal != null && !daftarAwal.contains(kategoriAwal) ? kategoriAwal : null);
  final rekening = gk.rekening.all.where((m) => m.aktif).toList();
  PaymentMethod? rek = rekeningAwal ??
      (rekeningBank
          ? (gk.rekening.utama ?? rekening.where((m) => !m.tunai).firstOrNull)
          : (rekening.where((m) => m.tunai).firstOrNull ?? (rekening.isEmpty ? null : rekening.first)));
  var tanggal = tanggalAwal ?? Formatters.getCurrentDateStr();
  String? foto;
  final saldoMap = saldoPerRekening();
  return showGkSheet<void>(
    context,
    title: 'Catat kas',
    builder: (context) => StatefulBuilder(builder: (context, set) {
      final daftar = kategori(masuk);
      final nomSekarang = parseAngka(jumlah.text).toDouble();
      final saldoRek = rek == null ? 0.0 : (saldoMap[rek!.nama] ?? 0.0);
      final proyeksi = masuk ? saldoRek + nomSekarang : saldoRek - nomSekarang;
      void tambahNominal(int delta) {
        final total = parseAngka(jumlah.text).toInt() + delta;
        jumlah.text = angka(total);
        set(() {});
      }

      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        // Stitch 67: 3-way tab Pemasukan | Pengeluaran | Transfer Bank
        StitchSegmentedPill<int>(
          value: masuk ? 0 : 1,
          items: const [
            (0, 'Uang masuk'),
            (1, 'Uang keluar'),
            (2, 'Transfer Bank'),
          ],
          onChanged: (v) {
            if (v == 2) {
              Navigator.pop(context);
              transferSheet(context);
              return;
            }
            set(() {
              masuk = v == 0;
              kat = kategori(masuk).first;
            });
          },
        ),
        const SizedBox(height: 12),
        // Stitch 67: Banner crimson saldo rekening aktif + quick nominal +50 Rb / +100 Rb / +500 Rb / +1 Jt
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [GK.redDeep, GK.red],
            ),
            borderRadius: BorderRadius.circular(20),
            boxShadow: const [BoxShadow(color: Color(0x28991B1B), blurRadius: 16, offset: Offset(0, 6))],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(999)),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon((rek?.tunai ?? false) ? Icons.payments_rounded : Icons.account_balance_rounded, size: 13, color: Colors.white),
                        const SizedBox(width: 6),
                        Text(
                          rek?.nama ?? 'Pilih Rekening',
                          style: const TextStyle(fontFamily: GK.font, fontSize: 11, fontWeight: FontWeight.w700, color: Colors.white),
                        ),
                      ],
                    ),
                  ),
                  const Spacer(),
                  Text(
                    'Saldo ${rpRingkas(saldoRek)}',
                    style: TextStyle(fontFamily: GK.font, fontSize: 11, fontWeight: FontWeight.w600, color: Colors.white.withValues(alpha: 0.85)),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                masuk ? 'Nominal Pemasukan (Rp)' : 'Nominal Pengeluaran (Rp)',
                style: TextStyle(fontFamily: GK.font, fontSize: 11, fontWeight: FontWeight.w600, color: Colors.white.withValues(alpha: 0.8)),
              ),
              const SizedBox(height: 2),
              Text(
                rp(nomSekarang),
                style: const TextStyle(fontFamily: GK.font, fontSize: 24, fontWeight: FontWeight.w800, color: Colors.white, fontFeatures: [FontFeature.tabularFigures()]),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final q in const [(50000, '+50 Rb'), (100000, '+100 Rb'), (500000, '+500 Rb'), (1000000, '+1 Jt')])
                    InkWell(
                      onTap: () => tambahNominal(q.$1),
                      borderRadius: BorderRadius.circular(999),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(color: Colors.white.withValues(alpha: 0.25)),
                        ),
                        child: Text(q.$2, style: const TextStyle(fontFamily: GK.font, fontSize: 11, fontWeight: FontWeight.w700, color: Colors.white)),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              Container(height: 1, color: Colors.white.withValues(alpha: 0.18)),
              const SizedBox(height: 8),
              Text(
                'Proyeksi Saldo ${rek?.nama ?? 'Kas'} Setelah Transaksi: ${rp(proyeksi)}',
                style: TextStyle(fontFamily: GK.font, fontSize: 11, fontWeight: FontWeight.w600, color: Colors.white.withValues(alpha: 0.9)),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        StitchCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            GkField(label: 'Jumlah', controller: jumlah, prefix: 'Rp ', keyboard: TextInputType.number, autofocus: true, onChanged: (_) => set(() {})),
            const SizedBox(height: 10),
            Two(
              GkField(
                key: ValueKey(kat),
                label: 'Kategori',
                initial: kat,
                readOnly: true,
                icon: Icons.keyboard_arrow_down_rounded,
                onTap: () async {
                  const baru = '+ Kategori baru';
                  final k = await pilihDariDaftar(context, 'Pilih kategori', [for (final d in daftar) (d, d), (baru, baru)]);
                  if (k == null) return;
                  final hasil = k == baru && context.mounted ? await _kategoriBaru(context, masuk) : k;
                  if (hasil != null && hasil != baru) set(() => kat = hasil);
                },
              ),
              GkField(
                label: 'Tanggal',
                key: ValueKey(tanggal),
                initial: tglDari(tanggal),
                readOnly: true,
                icon: Icons.calendar_today_outlined,
                onTap: () async {
                  final t = await pilihTanggal(context, tanggal);
                  if (t != null) set(() => tanggal = t);
                },
              ),
            ),
            if (!masuk && gk.repo.kategoriBeban[kat] != null)
              Padding(padding: const EdgeInsets.only(top: 6), child: Text('Kelompok: ${gk.repo.kategoriBeban[kat]}', style: tSmall)),
            if (kat == 'Lainnya') ...[const SizedBox(height: 10), GkField(label: 'Nama kategori', controller: katLain)],
            const SizedBox(height: 12),
            Text('Rekening Tujuan / Sumber', style: TextStyle(fontFamily: GK.font, fontSize: 12, fontWeight: FontWeight.w700, color: GK.muted)),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final m in rekening)
                  StitchPillChoice(
                    label: m.nama,
                    compact: true,
                    icon: m.tunai ? Icons.payments_outlined : Icons.account_balance_outlined,
                    selected: rek?.id == m.id,
                    onTap: () => set(() => rek = m),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            GkField(label: 'Catatan / Rincian', controller: ket, lines: 2),
            const SizedBox(height: 10),
            GkButton(
              foto == null ? 'Foto nota / struk' : 'Nota terlampir',
              kind: foto == null ? BtnKind.outline : BtnKind.tonal,
              icon: foto == null ? Icons.photo_camera_outlined : Icons.image_rounded,
              wide: true,
              small: true,
              onTap: () async {
                if (foto != null) {
                  showGkSheet<void>(
                    context,
                    title: 'Foto Nota',
                    builder: (ctx) => GkList(children: [
                      GkTile(
                        leading: const IconBox(Icons.zoom_in_rounded, soft: Soft.sky),
                        title: 'Lihat Foto Nota',
                        onTap: () {
                          Navigator.pop(ctx);
                          lihatFotoBukti(context, foto!, judul: 'Foto Nota');
                        },
                      ),
                      GkTile(
                        leading: const IconBox(Icons.photo_camera_rounded, soft: Soft.amber),
                        title: 'Ganti Foto',
                        onTap: () async {
                          Navigator.pop(ctx);
                          final f = await ambilFotoBukti(context, judul: 'Foto nota');
                          if (f != null) set(() => foto = f);
                        },
                      ),
                      GkTile(
                        leading: const IconBox(Icons.delete_outline_rounded, soft: Soft.red),
                        title: 'Hapus Foto',
                        onTap: () {
                          Navigator.pop(ctx);
                          set(() => foto = null);
                        },
                      ),
                    ]),
                  );
                } else {
                  final f = await ambilFotoBukti(context, judul: 'Foto nota');
                  if (f != null) set(() => foto = f);
                }
              },
            ),
          ]),
        ),
        const SizedBox(height: 12),
        StitchTicketCard(
          headerTint: masuk ? StitchTokens.successContainer : StitchTokens.stubRose,
          header: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('STRUK DIGITAL KAS · INDOPACK', style: TextStyle(fontFamily: GK.font, fontSize: 10, fontWeight: FontWeight.w800, color: GK.muted)),
                    Text(kat, style: TextStyle(fontFamily: GK.font, fontSize: 13.5, fontWeight: FontWeight.w800, color: GK.ink)),
                  ],
                ),
              ),
              Pill(masuk ? 'Pemasukan' : 'Pengeluaran', soft: masuk ? Soft.ok : Soft.red),
            ],
          ),
          body: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${tglDari(tanggal)} · ${rek?.nama ?? '-'}', style: tSmall),
                    if (ket.text.trim().isNotEmpty) Text(ket.text.trim(), maxLines: 1, overflow: TextOverflow.ellipsis, style: tSmall),
                  ],
                ),
              ),
              Text(
                rp(nomSekarang),
                style: TextStyle(fontFamily: GK.font, fontSize: 15, fontWeight: FontWeight.w800, color: masuk ? StitchTokens.successDeep : StitchTokens.primary),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        const StitchInfoBanner(text: 'Bayar invoice & hutang dicatat dari menunya masing-masing, bukan di sini.'),
        const SizedBox(height: 14),
        GkButton('Simpan', wide: true, icon: Icons.check_circle_outline_rounded, onTap: () async {
          final n = parseAngka(jumlah.text);
          if (n <= 0) return toast(context, 'Isi jumlah.');
          final kategori = kat == 'Lainnya' && katLain.text.trim().isNotEmpty ? katLain.text.trim() : kat;
          final now = DateTime.now().millisecondsSinceEpoch;
          final ok = await gk.act(context, (r) async {
            await r.recordManualCashflow(CashflowTransactionEntity(
              id: 'CSH-$now',
              tanggal: tanggal,
              timestamp: now,
              nominal: n.toDouble(),
              kategori: kategori,
              tipe: masuk ? 'MASUK' : 'KELUAR',
              metodePembayaran: (rek?.tunai ?? false) ? 'Kas Tunai' : 'Transfer Bank',
              sumberDana: rek?.nama,
              keterangan: ket.text.trim().isEmpty ? kategori : ket.text.trim(),
              buktiPath: foto,
              createdAt: now,
            ));
            return true;
          }, done: 'Kas dicatat');
          if (ok == true && context.mounted) Navigator.pop(context);
        }),
      ]);
    }),
  );
}

/// Kategori baru dari Catat kas. Uang keluar langsung masuk daftar kategori beban (dengan kelompok).
Future<String?> _kategoriBaru(BuildContext context, bool masuk) async {
  final c = TextEditingController();
  var kel = 'Operasional';
  final ok = await showGkSheet<bool>(
    context,
    title: masuk ? 'Kategori masuk baru' : 'Kategori beban baru',
    builder: (context) => StatefulBuilder(
      builder: (context, set) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        GkField(label: 'Nama kategori', controller: c, white: true, autofocus: true),
        if (!masuk) ...[
          gap14,
          Text('Kelompok di Laba Rugi', style: TextStyle(fontSize: 12, color: GK.muted, fontWeight: FontWeight.w600)),
          const SizedBox(height: 6),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final k in KELOMPOK_BEBAN.keys) ChoiceTag(k, selected: kel == k, onTap: () => set(() => kel = k)),
          ]),
        ],
        const SizedBox(height: 16),
        GkButton('Tambah', wide: true, onTap: () => Navigator.pop(context, true)),
      ]),
    ),
  );
  final nama = c.text.trim();
  if (ok != true || nama.isEmpty) return null;
  if (!masuk && context.mounted) {
    await gk.act(context, (r) async {
      await r.simpanKategoriBeban({...r.kategoriBeban, nama: kel});
      return true;
    });
  }
  return nama;
}

Future<void> transferSheet(BuildContext context) {
  final rekening = gk.rekening.all.where((m) => m.aktif).toList();
  if (rekening.length < 2) {
    toast(context, 'Butuh minimal 2 rekening (atur di Pengaturan → Rekening).');
    return Future.value();
  }
  var dari = gk.rekening.utama ?? rekening.first, ke = rekening.firstWhere((m) => m.id != (gk.rekening.utama ?? rekening.first).id);
  final jumlah = TextEditingController();
  var tanggal = Formatters.getCurrentDateStr();
  final saldo = saldoPerRekening();
  return showGkSheet<void>(
    context,
    title: 'Pindah uang antar rekening',
    builder: (context) => StatefulBuilder(builder: (context, set) {
      Widget pilih(String label, PaymentMethod v, ValueChanged<PaymentMethod> on) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: TextStyle(fontSize: 12, color: GK.muted, fontWeight: FontWeight.w600)),
            const SizedBox(height: 6),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final m in rekening) ChoiceTag('${m.nama} · ${rpRingkas(saldo[m.nama] ?? 0)}', selected: m.id == v.id, onTap: () => set(() => on(m))),
            ]),
          ]);
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        pilih('Dari', dari, (m) => dari = m),
        Center(child: GkIconButton(icon: Icons.swap_vert_rounded, label: 'Tukar arah', tonal: true, onTap: () => set(() {
              final t = dari;
              dari = ke;
              ke = t;
            }))),
        pilih('Ke', ke, (m) => ke = m),
        gap14,
        GkField(label: 'Jumlah', controller: jumlah, prefix: 'Rp ', keyboard: TextInputType.number, white: true),
        gap10,
        GkField(label: 'Tanggal', key: ValueKey(tanggal), initial: tglDari(tanggal), readOnly: true, white: true, onTap: () async {
          final t = await pilihTanggal(context, tanggal);
          if (t != null) set(() => tanggal = t);
        }),
        gap10,
        const Note('Tidak dihitung pemasukan atau pengeluaran; hanya memindah saldo.'),
        const SizedBox(height: 16),
        GkButton('Pindahkan', icon: Icons.sync_alt_rounded, wide: true, onTap: () async {
          final ok = await gk.act(context, (r) async {
            await r.recordInternalTransfer(dari.nama, ke.nama, parseAngka(jumlah.text).toDouble(), tanggal);
            return true;
          }, done: 'Saldo dipindahkan');
          if (ok == true && context.mounted) Navigator.pop(context);
        }),
      ]);
    }),
  );
}

// ───────────────────────── Hutang Piutang ─────────────────────────

String _jenisHutang(HutangPiutangEntity h) {
  if (h.id.startsWith('HTG-SABLON')) return 'Jasa sablon';
  if (h.id.startsWith('HTG-FEE') || h.id.startsWith('PTG-FEE')) return 'Fee marketing';
  if (PREFIX_KREDIT_CUSTOMER.any(h.id.startsWith)) return 'Kredit customer';
  if (h.tipe == 'PIUTANG') return 'Kasbon & piutang lain';
  return 'Supplier';
}

class HutangPiutangScreen extends StatefulWidget {
  const HutangPiutangScreen({super.key, this.piutang = false});
  final bool piutang;

  @override
  State<HutangPiutangScreen> createState() => _HutangPiutangScreenState();
}

class _HutangPiutangScreenState extends State<HutangPiutangScreen> {
  late bool _piutang = widget.piutang;
  String _jenis = 'Semua';
  String _statusFilter = 'Semua';

  Future<void> _imporHutangPiutang(BuildContext context) async {
    try {
      final f = await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: const ['xlsx']);
      if (f.isEmpty || !context.mounted) return;
      final hasil = parseImportHutangPiutangExcel(
        await f.first.xFile.readAsBytes(),
        defaultPiutang: _piutang,
      );
      if (hasil.baris.isEmpty) {
        if (context.mounted) {
          toast(context, hasil.galat.isNotEmpty ? hasil.galat.first : 'Tidak ada baris hutang/piutang valid.');
        }
        return;
      }
      if (!context.mounted) return;
      showGkSheet<void>(
        context,
        title: _piutang ? 'Konfirmasi Impor Piutang' : 'Konfirmasi Impor Hutang',
        builder: (ctx) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          GkCard(
            child: Column(children: [
              KV('Total baris valid', '${hasil.baris.length}', strong: true),
              KV('Total nominal', rp(hasil.baris.fold(0.0, (a, b) => a + b.nominal))),
              if (hasil.galat.isNotEmpty) KV('Baris dilewati', '${hasil.galat.length}'),
            ]),
          ),
          gap10,
          GkList(children: [
            for (final b in hasil.baris.take(5))
              GkTile(
                title: b.pihak,
                sub: '${b.tipe} · ${b.status} · ${b.tanggal}',
                trailing: Text(rp(b.nominal), style: tB),
              ),
          ]),
          const SizedBox(height: 16),
          GkButton(
            'Impor ${hasil.baris.length} Data',
            wide: true,
            onTap: () async {
              Navigator.pop(ctx);
              final ok = await gk.act(context, (r) async {
                final now = DateTime.now().millisecondsSinceEpoch;
                for (var i = 0; i < hasil.baris.length; i++) {
                  final b = hasil.baris[i];
                  await r.saveHutangPiutang(HutangPiutangEntity(
                    id: 'HP-IMP-$now-$i',
                    tipe: b.tipe,
                    pihak: b.pihak,
                    nominal: b.nominal,
                    tanggal: b.tanggal,
                    jatuhTempo: b.jatuhTempo,
                    status: b.status,
                    keterangan: b.keterangan,
                    nomorFaktur: b.nomorFaktur,
                  ));
                }
                return true;
              }, done: 'Berhasil mengimpor ${hasil.baris.length} data');
              if (ok == true && mounted) setState(() {});
            },
          ),
        ]),
      );
    } catch (e) {
      if (context.mounted) toast(context, 'Gagal membaca Excel: $e');
    }
  }

  @override
  Widget build(BuildContext context) => LiveFuture<List<PiutangCustomer>>(
        load: () => gk.repo.umurPiutang(),
        builder: (context, umur) {
          final hari = isoTgl(DateTime.now());
          final semuaHutang = gk.db.store.hutangPiutangs.values.where((h) => h.tipe == 'HUTANG').toList()
            ..sort((a, b) => (a.jatuhTempo ?? '9').compareTo(b.jatuhTempo ?? '9'));
          final hutangAktif = semuaHutang.where((h) => h.status == 'Belum Lunas').toList();
          final hutangTampil = switch (_statusFilter) {
            'Belum Lunas' => hutangAktif,
            'Lunas' => semuaHutang.where((h) => h.status != 'Belum Lunas').toList(),
            _ => semuaHutang,
          };
          final totalHutang = hutangAktif.fold(0.0, (a, h) => a + h.nominal);
          final totalPiutang = umur.fold(0.0, (a, p) => a + p.belumJatuhTempo + p.telat1sd30 + p.telat31sd60 + p.telatLebih60);
          return GkPage(
            title: 'Piutang, Hutang & PPN',
            subtitle: 'Aging Tagihan, Faktur & Pajak · ${tgl(DateTime.now())}',
            back: true,
            actions: [
              GkIconButton(
                icon: Icons.upload_file_rounded,
                label: _piutang ? 'Impor Piutang Excel' : 'Impor Hutang Excel',
                onTap: () => _imporHutangPiutang(context),
              ),
              GkIconButton(
                icon: Icons.download_rounded,
                label: _piutang ? 'Unduh Piutang Excel' : 'Unduh Hutang Excel',
                onTap: () async {
                  final rows = _piutang
                      ? [
                          for (final p in umur)
                            () {
                              final tot = p.belumJatuhTempo + p.telat1sd30 + p.telat31sd60 + p.telatLebih60;
                              return {
                                'pihak': p.nama,
                                'referensi': '${p.tagihan.length} tagihan',
                                'tanggal': '-',
                                'jatuhTempo': p.hariTerlamaTelat > 0 ? 'Telat ${p.hariTerlamaTelat} hari' : 'Belum jatuh tempo',
                                'total': tot,
                                'sudahBayar': 0.0,
                                'sisa': tot,
                                'status': p.hariTerlamaTelat > 0 ? 'Jatuh Tempo' : 'Aktif',
                                'catatan': 'Belum JT: ${rpRingkas(p.belumJatuhTempo)}',
                              };
                            }(),
                        ]
                      : [
                          for (final h in hutangTampil)
                            {
                              'pihak': h.pihak,
                              'referensi': h.nomorFaktur ?? h.poId ?? h.id,
                              'tanggal': normalTanggal(h.tanggal),
                              'jatuhTempo': (h.jatuhTempo ?? '').isEmpty ? '-' : normalTanggal(h.jatuhTempo!),
                              'total': h.nominal,
                              'sudahBayar': 0.0,
                              'sisa': h.status.toLowerCase().contains('lunas') && !h.status.toLowerCase().contains('belum') ? 0.0 : h.nominal,
                              'status': h.status,
                              'catatan': h.keterangan,
                            },
                        ];
                  final bytes = await ExcelService.exportHutangPiutangRows(
                    isPiutang: _piutang,
                    rows: rows,
                  );
                  if (!context.mounted) return;
                  final tag = DateTime.now().toIso8601String().substring(0, 10).replaceAll('-', '');
                  await bagikanXlsx(
                    bytes,
                    _piutang ? 'Laporan_Piutang_IndoPack_$tag.xlsx' : 'Laporan_Hutang_IndoPack_$tag.xlsx',
                  );
                },
              ),
              GkIconButton(icon: Icons.post_add_rounded, label: 'Tagihan lain', onTap: () => bukaRute(context, 'tagihan_lain')),
            ],
            children: [
              // Stitch 18: Segmented tab Hutang | Piutang | Pajak PPN
              StitchSegmentedPill<int>(
                value: _piutang ? 1 : 0,
                items: const [
                  (0, 'Hutang'),
                  (1, 'Piutang'),
                  (2, 'Pajak PPN'),
                ],
                onChanged: (v) {
                  if (v == 2) {
                    bukaRute(context, 'ppn');
                    return;
                  }
                  setState(() => _piutang = v == 1);
                },
              ),
              gap14,
              ...(_piutang ? _isiPiutang(context, umur, totalPiutang) : _isiHutang(context, hutangTampil, totalHutang, hari)),
            ],
          );
        },
      );

  List<Widget> _isiHutang(BuildContext context, List<HutangPiutangEntity> hutang, double total, String hari) {
    final lewat = hutang.where((h) => h.status == 'Belum Lunas' && (h.jatuhTempo ?? '').isNotEmpty && normalTanggal(h.jatuhTempo!).compareTo(hari) < 0).toList();
    final minggu = isoTgl(DateTime.now().add(const Duration(days: 7)));
    final segera = hutang.where((h) => h.status == 'Belum Lunas' && (h.jatuhTempo ?? '').isNotEmpty && normalTanggal(h.jatuhTempo!).compareTo(hari) >= 0 && normalTanggal(h.jatuhTempo!).compareTo(minggu) <= 0).toList();
    final bLewat = lewat.fold(0.0, (a, h) => a + h.nominal);
    final bSegera = segera.fold(0.0, (a, h) => a + h.nominal);
    final bLancar = (total - bLewat - bSegera).clamp(0.0, double.infinity);
    final jenis = ['Semua', ...{for (final h in hutang) _jenisHutang(h)}];
    final list = hutang.where((h) => _jenis == 'Semua' || _jenisHutang(h) == _jenis).toList();
    final grup = <String, List<HutangPiutangEntity>>{};
    for (final h in list) {
      grup.putIfAbsent(_jenisHutang(h), () => []).add(h);
    }
    final pctLancar = total <= 0 ? 100 : ((bLancar / total) * 100).round().clamp(0, 100);
    return [
      // Stitch 18: Dua filter pill dropdown Status & Jenis
      Row(
        children: [
          Expanded(
            child: StitchFilterDropdownPill(
              label: 'Status: ${_statusFilter == 'Semua' ? 'Semua' : _statusFilter}',
              onTap: () async {
                final picked = await pilihDariDaftar(context, 'Filter Status Hutang', const [
                  ('Semua', 'Semua status'),
                  ('Belum Lunas', 'Belum Lunas'),
                  ('Lunas', 'Lunas'),
                ]);
                if (picked != null && mounted) setState(() => _statusFilter = picked);
              },
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: StitchFilterDropdownPill(
              label: 'Jenis: $_jenis',
              onTap: () async {
                final picked = await pilihDariDaftar(context, 'Filter Jenis Hutang', [
                  for (final j in jenis) (j, j == 'Semua' ? 'Semua jenis' : j),
                ]);
                if (picked != null && mounted) setState(() => _jenis = picked);
              },
            ),
          ),
        ],
      ),
      const SizedBox(height: 12),
      // Stitch 18: White Aging Donut Card
      _StitchAgingDonutCard(
        total: total,
        totalLabel: 'Total Sisa',
        b1Label: 'Belum JT (Lancar)',
        b1Value: bLancar,
        b2Label: 'Segera (<=7 Hari)',
        b2Value: bSegera,
        b3Label: 'Lewat Jatuh Tempo',
        b3Value: bLewat,
        summaryLabel: 'Rasio Hutang Lancar',
        summaryBadge: '$pctLancar% Lancar',
      ),
      gap10,
      if (list.isEmpty) const EmptyState(icon: Icons.check_circle_outline_rounded, title: 'Tidak ada hutang', message: 'Semua hutang sudah lunas.'),
      for (final e in grup.entries) ...[
        SectionHeader(e.key, trailing: Text(rpRingkas(e.value.fold(0.0, (a, h) => a + h.nominal)), style: tSmall)),
        for (final h in e.value) ...[
          _StitchHutangTicketCard(
            h: h,
            hari: hari,
            onTap: () => _detailHutangSheet(context, h),
            onCetak: () => _cetakFakturHutangSheet(context, h),
            onBayar: () => bayarHutangSheet(context, h),
          ),
          gap10,
        ],
      ],
    ];
  }

  List<Widget> _isiPiutang(BuildContext context, List<PiutangCustomer> umur, double total) {
    final b1 = umur.fold(0.0, (a, p) => a + p.belumJatuhTempo);
    final b2 = umur.fold(0.0, (a, p) => a + p.telat1sd30);
    final b3 = umur.fold(0.0, (a, p) => a + p.telat31sd60 + p.telatLebih60);
    final list = umur.toList()..sort((a, b) => b.hariTerlamaTelat.compareTo(a.hariTerlamaTelat));
    final pctLancar = total <= 0 ? 100 : ((b1 / total) * 100).round().clamp(0, 100);
    return [
      _StitchAgingDonutCard(
        total: total,
        totalLabel: 'Total Sisa',
        b1Label: '0-30 Hari (Lancar)',
        b1Value: b1,
        b2Label: '31-60 Hari (Perhatian)',
        b2Value: b2,
        b3Label: '>60 Hari (Jatuh Tempo)',
        b3Value: b3,
        summaryLabel: 'Piutang Dalam Tempo',
        summaryBadge: 'Lancar: $pctLancar%',
      ),
      SectionHeader('Per customer', trailing: Text('${list.length} pelanggan · urut terlama', style: tSmall)),
      if (list.isEmpty) const EmptyState(icon: Icons.check_circle_outline_rounded, title: 'Tidak ada piutang', message: 'Semua pesanan sudah lunas.'),
      for (final p in list) ...[
        _StitchPiutangTicketCard(
          p: p,
          onWa: () {
            final rek = gk.rekening.utama;
            final teks = gk.repo.chat('ingat_piutang', {
              'nama': p.nama,
              'rincian': p.tagihan.map((t) => '- ${t.$1} (${tglDari(normalTanggal(t.$2))}): ${rp(t.$3)}').join('\n'),
              'total': rp(p.tagihan.fold(0.0, (a, t) => a + t.$3)),
              'rekening': (rek == null || rek.nomorRekening.trim().isEmpty)
                  ? null
                  : 'Transfer ke ${rek.nama} ${rek.nomorRekening}${rek.atasNama.trim().isNotEmpty ? ' a.n. ${rek.atasNama}' : ''}.',
            });
            launchUrl(Uri.parse('https://wa.me/${nomorWa(p.phone)}?text=${Uri.encodeComponent(teks)}'), mode: LaunchMode.externalApplication);
          },
          onDetail: () => bukaRute(context, 'customer:${p.customerId}'),
        ),
        gap10,
      ],
    ];
  }

  void _cetakFakturHutangSheet(BuildContext context, HutangPiutangEntity h) {
    final sup = gk.db.store.suppliers.values.where((s) => s.nama == h.pihak || s.id == h.pihak).firstOrNull;
    final po = h.poId != null ? gk.db.store.purchaseOrders[h.poId] : null;
    final deskripsi = h.keterangan.isNotEmpty
        ? h.keterangan
        : po != null
            ? 'Kewajiban Pembelian PO ${po.nomorPO}'
            : 'Hutang Usaha / Kewajiban ke ${h.pihak}';

    final hp = HpInvoiceData(
      nomorInvoice: (h.nomorFaktur ?? '').isNotEmpty ? h.nomorFaktur! : h.id,
      tipe: 'HUTANG',
      pihak: h.pihak,
      pihakKontak: sup?.kontak ?? '',
      pihakAlamat: sup?.alamat ?? '',
      tanggal: h.tanggal.isNotEmpty ? h.tanggal : Formatters.getCurrentDateStr(),
      jatuhTempo: (h.jatuhTempo ?? '').isNotEmpty ? h.jatuhTempo : null,
      items: [
        HpInvoiceItem(
          deskripsi: deskripsi,
          qty: 1.0,
          hargaSatuan: h.nominal,
          isLumpSum: true,
          totalNominal: h.nominal,
        ),
      ],
      catatan: 'Faktur Pengakuan Hutang / Kewajiban ke Supplier',
      status: h.status,
    );

    showGkSheet<void>(
      context,
      title: 'Faktur Hutang (PDF)',
      trailing: Text(rp(h.nominal), style: tSmall),
      builder: (ctx) => GkList(children: [
        GkTile(
          leading: const IconBox(Icons.print_rounded, soft: Soft.amber),
          title: 'Cetak / Preview Faktur Hutang',
          sub: 'Dokumen pengakuan hutang resmi format A4',
          onTap: () {
            Navigator.pop(ctx);
            PdfService.printHpInvoicePdf(
              data: hp,
              profile: gk.repo.getCompanyProfile(),
              rekeningUtama: gk.rekening.utama,
            );
          },
        ),
        GkTile(
          leading: const IconBox(Icons.share_rounded, soft: Soft.sky),
          title: 'Bagikan PDF Faktur Hutang',
          sub: 'Kirim via WhatsApp atau simpan dokumen PDF',
          onTap: () {
            Navigator.pop(ctx);
            PdfService.shareHpInvoicePdf(
              data: hp,
              profile: gk.repo.getCompanyProfile(),
              rekeningUtama: gk.rekening.utama,
            );
          },
        ),
      ]),
    );
  }

  void _detailHutangSheet(BuildContext context, HutangPiutangEntity h) {
    final sup = gk.db.store.suppliers.values.where((s) => s.nama == h.pihak || s.id == h.pihak).firstOrNull;
    final po = h.poId != null ? gk.db.store.purchaseOrders[h.poId] : null;

    showGkSheet<void>(
      context,
      title: 'Detail Hutang Usaha',
      trailing: Text(h.id, style: tSmall),
      builder: (ctx) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          GkCard(
            leaf: true,
            tone: Tone.amber,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(h.pihak, style: TextStyle(color: GK.amberSoft, fontWeight: FontWeight.w600)),
                Text(rp(h.nominal), style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800)),
                if (h.jatuhTempo != null && h.jatuhTempo!.isNotEmpty)
                  Text('Jatuh tempo: ${Formatters.formatDateIndo(h.jatuhTempo!)}', style: const TextStyle(color: Colors.white70, fontSize: 12)),
              ],
            ),
          ),
          gap14,
          GkCard(
            child: Column(
              children: [
                KV('Pihak / Supplier', h.pihak),
                if ((sup?.kontak ?? '').isNotEmpty) KV('Kontak / Telp', sup!.kontak!),
                if (h.keterangan.isNotEmpty) KV('Keterangan', h.keterangan),
                KV('Tanggal Lahir', h.tanggal.isNotEmpty ? Formatters.formatDateIndo(h.tanggal) : '-'),
                if (h.jatuhTempo != null && h.jatuhTempo!.isNotEmpty) KV('Jatuh Tempo', Formatters.formatDateIndo(h.jatuhTempo!)),
                KV('Status Faktur', h.statusFaktur ?? '-'),
                if (h.statusFaktur == 'MENUNGGU' && (h.perkiraanFaktur ?? '').isNotEmpty) KV('Perkiraan faktur datang', tglDari(h.perkiraanFaktur)),
                KV('Status Pelunasan', h.status),
                if (po != null) KV('Referensi PO', po.nomorPO),
              ],
            ),
          ),
          gap14,
          Row(
            children: [
              Expanded(
                child: GkButton(
                  'Cetak Faktur (PDF)',
                  kind: BtnKind.outline,
                  icon: Icons.print_outlined,
                  onTap: () {
                    Navigator.pop(ctx);
                    _cetakFakturHutangSheet(context, h);
                  },
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: GkButton(
                  'Bayar Hutang',
                  icon: Icons.payments_outlined,
                  onTap: () {
                    Navigator.pop(ctx);
                    bayarHutangSheet(context, h);
                  },
                ),
              ),
            ],
          ),
          if (po != null) ...[
            const SizedBox(height: 8),
            GkButton(
              'Buka PO ${po.nomorPO}',
              kind: BtnKind.tonal,
              wide: true,
              icon: Icons.receipt_long_rounded,
              onTap: () {
                Navigator.pop(ctx);
                bukaRute(context, 'po:${po.id}');
              },
            ),
          ],
        ],
      ),
    );
  }
}

Future<void> bayarHutangSheet(BuildContext context, HutangPiutangEntity h) {
  final jumlah = TextEditingController(text: angka(h.nominal));
  final rekening = gk.rekening.untuk('KELUAR');
  PaymentMethod? dari = gk.rekening.utama ?? (rekening.isEmpty ? null : rekening.first);
  final sup = gk.db.store.suppliers.values.where((s) => s.nama == h.pihak).firstOrNull;
  String? bukti;
  final saldo = saldoPerRekening();
  return showGkSheet<void>(
    context,
    title: h.tipe == 'HUTANG' ? 'Bayar hutang' : 'Terima pembayaran',
    trailing: Text(h.pihak, style: tSmall),
    builder: (context) => StatefulBuilder(builder: (context, set) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          GkCard(
            child: Row(children: [
              const IconBox(Icons.receipt_long_rounded, soft: Soft.red, size: 36, tint: true),
              const SizedBox(width: 12),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(rp(h.nominal), style: tB), Text(h.keterangan, style: tSmall, maxLines: 2)])),
            ]),
          ),
          gap10,
          GkField(label: 'Jumlah dibayar', controller: jumlah, prefix: 'Rp ', keyboard: TextInputType.number, white: true),
          Padding(padding: EdgeInsets.fromLTRB(4, 14, 4, 6), child: Text('Dari rekening', style: TextStyle(fontSize: 12, color: GK.muted, fontWeight: FontWeight.w600))),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final m in rekening) ChoiceTag('${m.nama} · ${rpRingkas(saldo[m.nama] ?? 0)}', selected: dari?.id == m.id, onTap: () => set(() => dari = m)),
          ]),
          if ((sup?.rekening ?? '').isNotEmpty) ...[
            Padding(padding: EdgeInsets.fromLTRB(4, 14, 4, 6), child: Text('Ke rekening penerima', style: TextStyle(fontSize: 12, color: GK.muted, fontWeight: FontWeight.w600))),
            GkCard(child: Row(children: [Icon(Icons.account_balance_rounded, color: GK.sky), const SizedBox(width: 10), Expanded(child: Text(sup!.rekening!, style: tB))])),
          ],
          gap10,
          if (bukti == null)
            GkButton('Bukti transfer (opsional)', kind: BtnKind.text, icon: Icons.photo_camera_outlined, onTap: () async {
              final f = await ambilFotoBukti(context);
              if (f != null) set(() => bukti = f);
            })
          else
            Row(
              children: [
                GkButton('Lihat Bukti', kind: BtnKind.tonal, small: true, icon: Icons.zoom_in_rounded, onTap: () => lihatFotoBukti(context, bukti!, judul: 'Bukti Pembayaran')),
                const SizedBox(width: 8),
                GkButton('Ganti', kind: BtnKind.outline, small: true, icon: Icons.photo_camera_outlined, onTap: () async {
                  final f = await ambilFotoBukti(context);
                  if (f != null) set(() => bukti = f);
                }),
              ],
            ),
          const SizedBox(height: 10),
          GkButton('Bayar ${rp(parseAngka(jumlah.text))}', wide: true, onTap: dari == null
              ? null
              : () async {
                  final ok = await gk.act(context, (r) async {
                    await r.recordHutangPiutangPayment(
                      id: h.id,
                      jumlah: parseAngka(jumlah.text).toDouble(),
                      tanggal: Formatters.getCurrentDateStr(),
                      metode: dari!.tunai ? 'Kas Tunai' : 'Transfer Bank',
                      sumberDana: dari!.nama,
                      buktiPath: bukti,
                    );
                    return true;
                  }, done: 'Pembayaran dicatat');
                  if (ok == true && context.mounted) Navigator.pop(context);
                }),
        ])),
  );
}

// ───────────────────────── Modal & dividen ─────────────────────────

class ModalDividenScreen extends StatefulWidget {
  const ModalDividenScreen({super.key});

  @override
  State<ModalDividenScreen> createState() => _ModalDividenScreenState();
}

class _ModalDividenScreenState extends State<ModalDividenScreen> {
  bool _setoran = true;
  final _jumlah = TextEditingController();
  final _ket = TextEditingController();
  String _tanggal = Formatters.getCurrentDateStr();
  PaymentMethod? _rek;

  @override
  void dispose() {
    _jumlah.dispose();
    _ket.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Live(builder: (context) {
        final tx = gk.db.store.cashflowTransactions.values.where((t) => KATEGORI_EKUITAS.contains(t.kategori) && _sah(t)).toList()..sort((a, b) => b.timestamp.compareTo(a.timestamp));
        final setor = tx.where((t) => t.kategori == 'Setoran Modal').fold(0.0, (a, t) => a + t.nominal);
        final dividen = tx.where((t) => t.kategori != 'Setoran Modal').fold(0.0, (a, t) => a + t.nominal);
        final rekening = gk.rekening.all.where((m) => m.aktif).toList();
        final rekAktif = _rek ?? gk.rekening.utama ?? (rekening.isEmpty ? null : rekening.first);
        return GkPage(
          title: 'Modal & Dividen Owner',
          subtitle: 'Buku Ekuitas Pemegang Saham',
          under: Wrap(spacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [const OwnerTag(), Text('Di luar laba rugi', style: tSmall)]),
          back: true,
          children: [
            IndoPackHeroCutoutCard(
              title: 'Saldo Laba & Ekuitas',
              heroValue: rp(setor - dividen),
              subtitle: 'Selisih bersih modal disetor & dividen (di luar laba rugi)',
              trendLabel: 'Tahun Buku ${DateTime.now().year}',
              metrics: [
                (label: 'Total Modal Disetor', value: rpRingkas(setor)),
                (label: 'Total Dividen Ditarik', value: rpRingkas(dividen)),
                (label: 'Mutasi', value: '${tx.length}'),
              ],
            ),
            gap14,
            // Stitch 55: Switch Setoran Modal | Tarik Dividen
            StitchSegmentedPill<bool>(
              value: _setoran,
              items: const [
                (true, 'Setoran Modal'),
                (false, 'Tarik Dividen'),
              ],
              onChanged: (v) => setState(() => _setoran = v),
            ),
            const SizedBox(height: 12),
            // Stitch 55: Form kartu putih Rekening Bank, Nominal & Tanggal
            GkCard(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Rekening Bank Tujuan / Sumber', style: TextStyle(fontFamily: GK.font, fontSize: 12, fontWeight: FontWeight.w600, color: GK.muted)),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 8,
                    children: [
                      for (final m in rekening)
                        StitchPillChoice(
                          label: m.nama,
                          compact: true,
                          icon: m.tunai ? Icons.payments_outlined : Icons.account_balance_outlined,
                          selected: rekAktif?.id == m.id,
                          onTap: () => setState(() => _rek = m),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Two(
                    GkField(label: 'Nominal (Rp)', controller: _jumlah, prefix: 'Rp ', keyboard: TextInputType.number),
                    GkField(
                      key: ValueKey(_tanggal),
                      label: 'Tanggal',
                      initial: tglDari(_tanggal),
                      readOnly: true,
                      icon: Icons.calendar_today_outlined,
                      onTap: () async {
                        final t = await pilihTanggal(context, _tanggal);
                        if (t != null && mounted) setState(() => _tanggal = t);
                      },
                    ),
                  ),
                  const SizedBox(height: 10),
                  GkField(label: 'Keterangan (mis. Ekspansi Rotary / Bagi Hasil)', controller: _ket),
                  const SizedBox(height: 14),
                  SizedBox(
                    width: double.infinity,
                    child: StitchHeaderCtaPill(
                      label: 'Simpan Transaksi Ekuitas',
                      icon: Icons.check_rounded,
                      onTap: () async {
                        final n = parseAngka(_jumlah.text);
                        if (n <= 0) {
                          toast(context, 'Isi nominal terlebih dahulu.');
                          return;
                        }
                        final now = DateTime.now().millisecondsSinceEpoch;
                        final setoran = _setoran;
                        final rek = rekAktif;
                        final ok = await gk.act(context, (r) async {
                          await r.recordManualCashflow(CashflowTransactionEntity(
                            id: 'CSH-EQ-$now',
                            tanggal: _tanggal,
                            timestamp: now,
                            nominal: n.toDouble(),
                            kategori: setoran ? 'Setoran Modal' : 'Pengembalian Modal / Dividen',
                            tipe: setoran ? 'MASUK' : 'KELUAR',
                            metodePembayaran: (rek?.tunai ?? false) ? 'Kas Tunai' : 'Transfer Bank',
                            sumberDana: rek?.nama,
                            keterangan: _ket.text.trim().isEmpty ? (setoran ? 'Setoran modal' : 'Dividen') : _ket.text.trim(),
                            createdAt: now,
                          ));
                          return true;
                        }, done: 'Dicatat');
                        if (ok == true && mounted) {
                          _jumlah.clear();
                          _ket.clear();
                        }
                      },
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            StitchCard(
              padding: EdgeInsets.zero,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
                    decoration: BoxDecoration(border: Border(bottom: BorderSide(color: GK.line))),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text('Riwayat Modal & Dividen', style: TextStyle(fontFamily: GK.font, fontSize: 13.5, fontWeight: FontWeight.w800, color: GK.ink)),
                        ),
                        Text('${tx.length} Mutasi', style: tSmall),
                      ],
                    ),
                  ),
                  if (tx.isEmpty)
                    Padding(padding: const EdgeInsets.all(14), child: Text('Belum ada setoran atau dividen.', style: tMuted))
                  else
                    for (final (i, t) in tx.indexed) ...[
                      if (i > 0) Divider(height: 1, color: GK.line),
                      Padding(padding: const EdgeInsets.symmetric(horizontal: 14), child: _BarisKas(t)),
                    ],
                ],
              ),
            ),
          ],
        );
      });
}

// ───────────────────────── Rekonsiliasi bank ─────────────────────────

/// Kategori kas untuk pilihan: masuk = bawaan; keluar = kategori beban dari Pengaturan (+ Pembelian aset).
/// Ditambah kategori yang pernah dipakai di data cloud; "Lainnya" selalu terakhir.
List<String> daftarKategoriKas(bool masuk) {
  final dasar = masuk ? _katMasuk : [...gk.repo.kategoriBeban.keys.where((k) => k != 'Lainnya'), 'Pembelian aset', KATEGORI_PEMAKAIAN_OWNER];
  final extra = gk.repo.kategoriKasTerpakai(masuk).where((k) => !dasar.contains(k) && k != 'Lainnya');
  return [...dasar, ...extra, 'Lainnya'];
}

Future<String?> pilihKategoriKas(BuildContext context, bool masuk, String? sekarang) => showGkSheet<String>(
      context,
      title: masuk ? 'Kategori uang masuk' : 'Kategori uang keluar',
      builder: (context) {
        final sering = gk.repo.kategoriSering(masuk);
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (sering.isNotEmpty) ...[
            Text('Sering dipakai', style: TextStyle(fontSize: 12, color: GK.muted, fontWeight: FontWeight.w600)),
            const SizedBox(height: 6),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final k in sering) ChoiceTag(k, selected: k == sekarang, onTap: () => Navigator.pop(context, k)),
            ]),
            gap14,
            Text('Semua kategori', style: TextStyle(fontSize: 12, color: GK.muted, fontWeight: FontWeight.w600)),
            const SizedBox(height: 6),
          ],
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final k in daftarKategoriKas(masuk).where((k) => !sering.contains(k))) ChoiceTag(k, selected: k == sekarang, onTap: () => Navigator.pop(context, k)),
          ]),
          gap14,
          GkButton('+ Kategori baru', kind: BtnKind.outline, small: true, onTap: () async {
            final baru = await _kategoriBaru(context, masuk);
            if (baru != null && context.mounted) Navigator.pop(context, baru);
          }),
          if (!masuk) ...[
            gap10,
            GkButton('Atur kategori beban', kind: BtnKind.text, icon: Icons.tune_rounded, onTap: () {
              Navigator.pop(context);
              bukaRute(context, 'kategori_beban');
            }),
          ],
        ]);
      },
    );

class RekonsiliasiScreen extends StatefulWidget {
  const RekonsiliasiScreen({super.key});

  @override
  State<RekonsiliasiScreen> createState() => _RekonsiliasiScreenState();
}

/// Isian admin untuk satu mutasi yang belum tercatat.
class _IsianMutasi {
  _IsianMutasi(this.kategori, String ket) : ket = TextEditingController(text: ket);
  bool pilih = true;
  String? kategori;
  final TextEditingController ket;
}

String _ketMutasi(BankMutationEntity x) => x.keterangan.replaceFirst(PREFIX_MUTASI_MASUK, '').replaceFirst(PREFIX_MUTASI_KELUAR, '');
bool _mutasiMasuk(BankMutationEntity x) => !x.keterangan.startsWith(PREFIX_MUTASI_KELUAR);

/// Impor mutasi = input kas massal (owner 2026-10-28): baris yang sudah ada di buku kas cocok otomatis,
/// yang nominalnya sama dengan tagihan/hutang diarahkan ke pelunasan, sisanya dicatat sekaligus.
class _RekonsiliasiScreenState extends State<RekonsiliasiScreen> {
  String _filter = 'Belum tercatat';
  String? _rekening;
  bool _busy = false;
  final _isian = <String, _IsianMutasi>{};
  final _abaikanSaran = <String>{};

  _IsianMutasi _isi(BankMutationEntity x) => _isian.putIfAbsent(x.id, () => _IsianMutasi(gk.repo.saranKategoriMutasi(x), _ketMutasi(x)));

  Future<void> _impor(List<BarisMutasiBank> baris, String? rekening) async {
    if (baris.isEmpty) return toast(context, 'Tidak ada baris mutasi yang dikenali. Pastikan ada kolom tanggal dan nominal.');
    final jml = await gk.act(
      context,
      (r) async {
        final jml = await r.imporMutasiBank(baris, rekening: rekening);
        await r.runPersistentBankReconciliation();
        return jml;
      },
    );
    if (jml != null && mounted) {
      toast(context, '$jml mutasi baru${baris.length > jml ? ', ${baris.length - jml} sudah pernah diimpor' : ''}');
    }
    if (mounted) setState(() => _rekening = rekening);
  }

  void _bukaSheetImpor() {
    final controller = TextEditingController();
    final bank = gk.rekening.all.where((m) => m.aktif && !m.tunai).toList();
    var rek = bank.where((m) => m.nama == _rekening).firstOrNull ?? gk.rekening.utama ?? bank.firstOrNull;
    showGkSheet<void>(
      context,
      title: 'Impor mutasi bank',
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Rekening', style: TextStyle(fontSize: 12, color: GK.muted, fontWeight: FontWeight.w600)),
          const SizedBox(height: 6),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final m in bank) ChoiceTag(m.nama, selected: rek?.id == m.id, onTap: () => set(() => rek = m)),
          ]),
          if (bank.isEmpty) const Note('Belum ada rekening bank. Tambah di Pengaturan → Rekening.'),
          gap14,
          Text('Rekening koran / mutasi dari internet banking (BCA, Mandiri, BRI, BNI).', style: tMuted),
          const SizedBox(height: 12),
          GkButton('Pilih file (.csv / .txt / .xlsx)', kind: BtnKind.outline, icon: Icons.attach_file_rounded, wide: true, onTap: () async {
            final f = await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: const ['csv', 'txt', 'xlsx']);
            if (f.isEmpty) return;
            final bytes = await f.first.xFile.readAsBytes();
            final nama = f.first.name.toLowerCase();
            final baris = nama.endsWith('.xlsx')
                ? ImporMutasiBank.parseBaris(bacaBarisXlsx(bytes), tahunDefault: DateTime.now().year)
                : ImporMutasiBank.parseCsv(latin1.decode(bytes, allowInvalid: true), tahunDefault: DateTime.now().year);
            if (!ctx.mounted) return;
            Navigator.pop(ctx);
            await _impor(baris, rek?.nama);
          }),
          const SizedBox(height: 12),
          Text('Atau tempel isinya:', style: tSmall),
          const SizedBox(height: 6),
          GkField(label: 'Data CSV / Mutasi', controller: controller, white: true, lines: 5, hint: 'Tanggal, Keterangan, Nominal / Mutasi...'),
          const SizedBox(height: 16),
          GkButton('Impor', icon: Icons.upload_file_rounded, wide: true, onTap: () async {
            final teks = controller.text.trim();
            if (teks.isEmpty) return toast(context, 'Tempel teks mutasi dulu.');
            final baris = ImporMutasiBank.parseCsv(teks, tahunDefault: DateTime.now().year);
            Navigator.pop(ctx);
            await _impor(baris, rek?.nama);
          }),
        ]),
      ),
    );
  }

  Future<void> _catat(List<BankMutationEntity> belum) async {
    final dipilih = belum.where((x) => _isi(x).pilih).toList();
    if (dipilih.isEmpty) return;
    if (dipilih.any((x) => _isi(x).kategori == null)) return toast(context, 'Pilih kategori untuk semua baris yang dicentang.');
    setState(() => _busy = true);
    await gk.act(
      context,
      (r) => r.catatMutasiKeKas(
        [for (final x in dipilih) (mutasiId: x.id, kategori: _isi(x).kategori!, keterangan: _isi(x).ket.text)],
        rekeningBawaan: _rekening,
      ),
      done: '${dipilih.length} transaksi dicatat ke buku kas',
    );
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) => Live(builder: (context) {
        final repo = gk.repo;
        final semua = repo.getAllBankMutations().toList()..sort((a, b) => normalTanggal(b.tanggal).compareTo(normalTanggal(a.tanggal)));
        final daftarRek = {for (final x in semua) if (x.rekening != null) x.rekening!}.toList()..sort();
        final m = _rekening == null ? semua : semua.where((x) => x.rekening == _rekening).toList();
        bool cocok(BankMutationEntity x) => (x.matchedTransactionId ?? '').isNotEmpty;
        bool adaSaran(BankMutationEntity x) => !_abaikanSaran.contains(x.id) && (repo.saranPelunasanMutasi(x) != null || repo.saranHutangMutasi(x) != null || repo.calonPasanganKas(x).length > 1);
        final cek = m.where((x) => !cocok(x) && adaSaran(x)).toList();
        final belum = m.where((x) => !cocok(x) && !adaSaran(x)).toList();
        final sudah = m.where(cocok).toList();
        final tampil = switch (_filter) { 'Perlu dicek' => cek, 'Cocok' => sudah, _ => belum };
        final dipilih = belum.where((x) => _isi(x).pilih).toList();
        final totalPilih = dipilih.fold(0.0, (a, x) => a + x.nominal);
        return GkPage(
          title: 'Rekonsiliasi bank',
          subtitle: '${_rekening ?? 'Semua rekening'} · ${m.length} mutasi',
          back: true,
          actions: [
            GkIconButton(icon: Icons.rule_rounded, label: 'Aturan otomatis', onTap: () => aturanMutasiSheet(context)),
            GkIconButton(icon: Icons.upload_file_rounded, label: 'Impor mutasi', onTap: _bukaSheetImpor),
          ],
          bottom: _filter == 'Belum tercatat' && dipilih.isNotEmpty
              ? StickyBar(children: [
                  GkButton('Catat ${dipilih.length} ke buku kas · ${rpRingkas(totalPilih)}', wide: true, busy: _busy, icon: Icons.playlist_add_check_rounded, onTap: () => _catat(belum)),
                ])
              : null,
          children: [
            // Stitch 71: White Bank Sync Summary Bento Card
            _StitchBankSyncCard(
              rekeningLabel: _rekening ?? (daftarRek.isEmpty ? 'Semua Rekening' : daftarRek.join(' / ')),
              totalMutasi: m.length,
              cocokCount: sudah.length,
              tinjauCount: belum.length + cek.length,
            ),
            gap14,
            if (semua.isEmpty) ...[
              const GkBanner(
                icon: Icons.info_outline_rounded,
                soft: Soft.sky,
                text: 'Impor mutasi rekening supaya pemasukan & pengeluaran tidak perlu diinput satu per satu. Yang sudah ada di buku kas dicocokkan otomatis.',
              ),
              gap14,
              GkButton('Impor mutasi', icon: Icons.upload_file_rounded, wide: true, onTap: _bukaSheetImpor),
            ],
            if (daftarRek.length > 1) ...[
              Wrap(spacing: 6, runSpacing: 6, children: [
                ChoiceTag('Semua', kecil: true, selected: _rekening == null, onTap: () => setState(() => _rekening = null)),
                for (final r in daftarRek) ChoiceTag(r, kecil: true, selected: _rekening == r, onTap: () => setState(() => _rekening = r)),
              ]),
              gap14,
            ],
            for (final r in (_rekening != null ? [_rekening!] : (daftarRek.isNotEmpty ? daftarRek : ['Bank'])))
              if (repo.cekSaldoRekeningKoran(r) != null) ...[
                Builder(builder: (context) {
                  final info = repo.cekSaldoRekeningKoran(r)!;
                  final cocok = info.selisih.abs() < 0.01;
                  return GkBanner(
                    icon: cocok ? Icons.check_circle_outline_rounded : Icons.info_outline_rounded,
                    soft: cocok ? Soft.ok : Soft.amber,
                    text: 'Saldo bank ${rp(info.saldoBank)} vs saldo app ${rp(info.saldoApp)}, selisih ${rp(info.selisih)}'
                        '${daftarRek.length > 1 && _rekening == null ? ' (${info.rekening})' : ''}'
                        '${!cocok && info.belumCocok.isNotEmpty ? ' · ${info.belumCocok.length} mutasi belum cocok' : ''}',
                  );
                }),
                gap10,
              ],
            if (semua.isNotEmpty) ...[
              FilterChips<String>(
                items: [('Belum tercatat', 'Belum tercatat', belum.length), ('Perlu dicek', 'Perlu dicek', cek.length), ('Cocok', 'Cocok', sudah.length)],
                value: _filter,
                onChanged: (v) => setState(() => _filter = v),
              ),
              gap10,
              if (_filter == 'Belum tercatat') KartuAturanSiap(belum: belum, rekening: _rekening),
              if (_filter == 'Belum tercatat' && belum.isNotEmpty)
                const Padding(padding: EdgeInsets.only(bottom: 10), child: Note('Cek kategori & keterangan, lalu catat semua sekaligus. Kategori disarankan dari mutasi sebelumnya.')),
              if (tampil.isEmpty) GkCard(child: Text('Tidak ada mutasi di sini.', style: tMuted)),
            ],
            for (final x in tampil.take(100)) ...[
              switch (_filter) {
                'Perlu dicek' => _KartuSaranMutasi(x, onAbaikan: () => setState(() {
                    _abaikanSaran.add(x.id);
                    _filter = 'Belum tercatat';
                  })),
                'Cocok' => _KartuMutasiCocok(x),
                _ => _KartuCatatMutasi(x, _isi(x), onUbah: () => setState(() {})),
              },
              gap10,
            ],
          ],
        );
      });
}

class _KepalaMutasi extends StatelessWidget {
  const _KepalaMutasi(this.x);
  final BankMutationEntity x;

  @override
  Widget build(BuildContext context) {
    final masuk = _mutasiMasuk(x);
    final ket = _ketMutasi(x);
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(ket.isEmpty ? '(tanpa keterangan)' : ket, style: tB, maxLines: 2, overflow: TextOverflow.ellipsis),
          Text('${tglDari(normalTanggal(x.tanggal))}${x.rekening == null ? '' : ' · ${x.rekening}'}', style: tSmall),
        ]),
      ),
      const SizedBox(width: 8),
      Text('${masuk ? '+' : '−'}${rp(x.nominal)}', style: TextStyle(fontWeight: FontWeight.w800, color: masuk ? GK.ok : GK.redDeep)),
    ]);
  }
}

/// Belum ada di buku kas: centang, kategori (saran), keterangan. Dicatat massal dari tombol bawah.
class _KartuCatatMutasi extends StatelessWidget {
  const _KartuCatatMutasi(this.x, this.isi, {required this.onUbah});
  final BankMutationEntity x;
  final _IsianMutasi isi;
  final VoidCallback onUbah;

  @override
  Widget build(BuildContext context) {
    final masuk = _mutasiMasuk(x);
    final ket = _ketMutasi(x);
    return GkCard(
      padding: const EdgeInsets.all(14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(
          children: [
            InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: () {
                isi.pilih = !isi.pilih;
                onUbah();
              },
              child: Padding(
                padding: const EdgeInsets.only(right: 8),
                child: Icon(isi.pilih ? Icons.check_box_rounded : Icons.check_box_outline_blank_rounded, color: isi.pilih ? GK.red : GK.muted),
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(color: const Color(0xFFFEF3C7), borderRadius: BorderRadius.circular(999)),
              child: const Text('Perlu Tautan Manual', style: TextStyle(fontFamily: GK.font, fontSize: 10.5, fontWeight: FontWeight.w800, color: Color(0xFF92400E))),
            ),
            const Spacer(),
            Text('${tglDari(normalTanggal(x.tanggal))}${x.rekening == null ? '' : ' · ${x.rekening}'}', style: tSmall),
          ],
        ),
        const SizedBox(height: 10),
        _StitchReconcileSideCard(
          koranTitle: ket.isEmpty ? '(tanpa keterangan)' : ket,
          koranAmount: '${masuk ? '+' : '−'}${rp(x.nominal)}',
          koranMasuk: masuk,
          ledgerTitle: isi.kategori != null ? 'Kategori: ${isi.kategori}' : 'Belum ada di Buku Kas',
          ledgerSub: isi.pilih ? 'Siap dicatat massal ke Buku Kas' : 'Lewati pencatatan',
          matched: false,
        ),
        if (isi.pilih) ...[
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              StitchPillChoice(
                label: isi.kategori ?? 'Pilih kategori',
                compact: true,
                icon: Icons.sell_outlined,
                selected: isi.kategori != null,
                onTap: () async {
                  final k = await pilihKategoriKas(context, _mutasiMasuk(x), isi.kategori);
                  if (k != null) {
                    isi.kategori = k;
                    onUbah();
                  }
                },
              ),
              if (isi.kategori != null && gk.repo.saranKategoriMutasi(x) == isi.kategori)
                const Pill('Saran otomatis', soft: Soft.ok),
              if (isi.kategori != null && gk.repo.aturanUntukMutasi(x) == null)
                InkWell(
                  onTap: () => ubahAturanSheet(context, kataAwal: IndopackRepository.kataKunciMutasi(x.keterangan), masukAwal: _mutasiMasuk(x), kategoriAwal: isi.kategori),
                  borderRadius: BorderRadius.circular(999),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    child: Text('Jadikan aturan →', style: TextStyle(fontFamily: GK.font, fontSize: 12, fontWeight: FontWeight.w700, color: GK.red)),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          GkField(label: 'Keterangan', controller: isi.ket),
        ],
      ]),
    );
  }
}

/// Nominal sama dengan sisa tagihan / hutang: dicatat dari pelunasan supaya piutang/hutang ikut tertutup.
class _KartuSaranMutasi extends StatelessWidget {
  const _KartuSaranMutasi(this.x, {required this.onAbaikan});
  final BankMutationEntity x;
  final VoidCallback onAbaikan;

  @override
  Widget build(BuildContext context) {
    final inv = gk.repo.saranInvoiceMutasi(x);
    final h = inv == null ? gk.repo.saranHutangMutasi(x) : null;
    final calonKas = (inv == null && h == null) ? gk.repo.calonPasanganKas(x) : const <CashflowTransactionEntity>[];
    final pas = inv != null && (inv.remainingAmount - x.nominal).abs() < 1;
    final masuk = _mutasiMasuk(x);
    final ket = _ketMutasi(x);
    final ledgerTitle = inv != null
        ? '${inv.nomorInvoice} · ${namaCustomer(inv.customerId)}'
        : h != null
            ? 'Hutang ${h.pihak}'
            : '${calonKas.length} kandidat transaksi kas';
    final ledgerSub = inv != null
        ? '${pas ? 'Cocok sisa tagihan' : 'Sebagian'} · Sisa ${rp(inv.remainingAmount)}'
        : h != null
            ? 'Sisa hutang ${rp(h.nominal)}'
            : 'Tanggal & nominal sama';
    return GkCard(
      padding: const EdgeInsets.all(14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(
          children: [
            Text('Nominal & Tanggal Sama', style: TextStyle(fontFamily: GK.font, fontSize: 11, fontWeight: FontWeight.w700, color: GK.muted)),
            const Spacer(),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(color: const Color(0xFFD1FAE5), borderRadius: BorderRadius.circular(999)),
              child: const Text('Saran Cocok', style: TextStyle(fontFamily: GK.font, fontSize: 10.5, fontWeight: FontWeight.w800, color: Color(0xFF065F46))),
            ),
          ],
        ),
        const SizedBox(height: 10),
        _StitchReconcileSideCard(
          koranTitle: ket.isEmpty ? '(tanpa keterangan)' : ket,
          koranAmount: '${masuk ? '+' : '−'}${rp(x.nominal)}',
          koranMasuk: masuk,
          ledgerTitle: ledgerTitle,
          ledgerSub: ledgerSub,
          matched: true,
        ),
        gap10,
        if (inv != null)
          Text('${pas ? 'Sama dengan sisa tagihan' : 'Pembayaran sebagian untuk'} ${inv.nomorInvoice} · ${namaCustomer(inv.customerId)} (sisa ${rp(inv.remainingAmount)}). '
              'Catat sebagai pembayaran supaya tidak jadi pemasukan dobel.',
              style: TextStyle(fontSize: 12, color: GK.amber))
        else if (h != null)
          Text('Sama dengan sisa hutang ke ${h.pihak}. Catat sebagai pembayaran hutang supaya hutang tertutup.', style: TextStyle(fontSize: 12, color: GK.amber))
        else if (calonKas.length > 1)
          Text('Ada ${calonKas.length} transaksi kas bertanggal dan nominal sama. Pilih pasangan yang sesuai:', style: TextStyle(fontSize: 12, color: GK.amber)),
        gap10,
        Wrap(spacing: 8, runSpacing: 8, children: [
          if (inv != null) ...[
            GkButton('Catat pembayaran ${inv.nomorInvoice}', small: true, icon: Icons.check_rounded,
                onTap: () => gk.act(context, (r) => r.lunasiDariMutasi(x.id, invoiceId: inv.id), done: 'Pembayaran ${inv.nomorInvoice} dicatat')),
            GkButton('Buka pesanan', kind: BtnKind.text, small: true, onTap: () => bukaRute(context, 'order:${inv.id}')),
          ],
          if (h != null)
            GkButton('Catat bayar hutang ${h.pihak}', small: true, icon: Icons.check_rounded,
                onTap: () => gk.act(context, (r) => r.lunasiDariMutasi(x.id, hutangId: h.id), done: 'Pembayaran hutang dicatat')),
          if (calonKas.length > 1)
            for (final tx in calonKas)
              GkButton(
                'Pasangkan dengan ${tx.kategori}${tx.keterangan.isNotEmpty ? ' (${tx.keterangan})' : ''}',
                small: true,
                icon: Icons.link_rounded,
                onTap: () => gk.act(
                  context,
                  (r) => r.pasangkanMutasiDenganKas(x.id, tx.id),
                  done: 'Mutasi dipasangkan dengan ${tx.kategori}',
                ),
              ),
          GkButton('Bukan, catat biasa', kind: BtnKind.text, small: true, onTap: onAbaikan),
        ]),
      ]),
    );
  }
}

class _KartuMutasiCocok extends StatelessWidget {
  const _KartuMutasiCocok(this.x);
  final BankMutationEntity x;

  @override
  Widget build(BuildContext context) {
    final p = gk.db.store.cashflowTransactions[x.matchedTransactionId];
    return GkCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _KepalaMutasi(x),
        const SizedBox(height: 6),
        Row(children: [
          Icon(Icons.link_rounded, size: 16, color: GK.ok),
          const SizedBox(width: 4),
          Expanded(child: Text(p == null ? 'Cocok' : '${p.kategori} · ${p.keterangan}', style: TextStyle(fontSize: 12, color: GK.ok), maxLines: 2, overflow: TextOverflow.ellipsis)),
        ]),
      ]),
    );
  }
}

// ───────────────────────── Kategori beban ─────────────────────────

/// Kategori beban + kelompok akun (Odoo: akun beban per jenis). Disimpan di profil perusahaan, tersinkron ke semua HP.
/// Beban rutin bulanan (Odoo: recurring entries): gaji, sewa, listrik. Tiap bulan tinggal ketuk Catat.
class BebanRutinScreen extends StatefulWidget {
  const BebanRutinScreen({super.key});

  @override
  State<BebanRutinScreen> createState() => _BebanRutinScreenState();
}

class _BebanRutinScreenState extends State<BebanRutinScreen> {
  Future<void> _ubah([BebanRutin? lama]) async {
    final nama = TextEditingController(text: lama?.nama);
    final nominal = TextEditingController(text: lama == null ? '' : angka(lama.nominal));
    final hari = TextEditingController(text: '${lama?.hari ?? 25}');
    final kategori = gk.repo.kategoriBeban.keys.toList();
    var kat = lama?.kategori ?? (kategori.isEmpty ? 'Lainnya' : kategori.first);
    final ok = await showGkSheet<bool>(
      context,
      title: lama == null ? 'Beban rutin baru' : 'Ubah beban rutin',
      builder: (context) => StatefulBuilder(
        builder: (context, set) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          GkField(label: 'Nama (mis. Gaji operator, Sewa gudang)', controller: nama, white: true, autofocus: lama == null),
          gap10,
          Two(
            GkField(label: 'Nominal per bulan', controller: nominal, white: true, prefix: 'Rp ', keyboard: TextInputType.number),
            GkField(label: 'Tanggal tiap bulan', controller: hari, white: true, keyboard: TextInputType.number),
          ),
          gap14,
          Text('Kategori beban', style: TextStyle(fontSize: 12, color: GK.muted, fontWeight: FontWeight.w600)),
          const SizedBox(height: 6),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final k in kategori) ChoiceTag(k, selected: kat == k, onTap: () => set(() => kat = k)),
          ]),
          const SizedBox(height: 16),
          GkButton('Simpan', wide: true, onTap: () => Navigator.pop(context, true)),
          if (lama != null) ...[
            gap10,
            GkButton('Hapus', kind: BtnKind.text, icon: Icons.delete_outline_rounded, wide: true, onTap: () => Navigator.pop(context, false)),
          ],
        ]),
      ),
    );
    if (ok == null || !mounted) return;
    final l = gk.repo.bebanRutin.where((b) => b.teks != lama?.teks).toList();
    final n = parseAngka(nominal.text).toDouble();
    if (ok) {
      if (nama.text.trim().isEmpty || n <= 0) return toast(context, 'Isi nama dan nominal.');
      l.add(BebanRutin(nama.text.trim().replaceAll('|', '/'), kat, n, parseAngka(hari.text).toInt().clamp(1, 31)));
    }
    await gk.act(context, (r) async {
      await r.simpanBebanRutin(l);
      return true;
    }, done: 'Beban rutin disimpan');
    if (mounted) setState(() {});
  }

  Future<void> _catat(BebanRutin b) async {
    final rek = gk.rekening.utama;
    await gk.act(context, (r) async {
      await r.catatBebanRutin(b, sumberDana: rek?.nama, tunai: rek?.tunai ?? false);
      return true;
    }, done: '${b.nama} dicatat ke kas');
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final l = gk.repo.bebanRutin;
    final bulan = Formatters.getCurrentDateStr().substring(0, 7);
    final sudah = {for (final t in gk.db.store.cashflowTransactions.values) t.referensiTransaksi};
    final belum = gk.repo.bebanRutinBelumDicatat().map((b) => b.teks).toSet();
    return GkPage(
      title: 'Beban rutin',
      subtitle: 'Total ${rp(l.fold(0.0, (a, b) => a + b.nominal))} / bulan',
      back: true,
      actions: [GkIconButton(icon: Icons.add_rounded, label: 'Beban rutin baru', onTap: () => _ubah())],
      children: [
        const Note('Gaji, sewa, listrik, internet: isi sekali. Tiap bulan yang sudah jatuh tempo muncul di Perlu tindakan, tinggal ketuk Catat (masuk kas dari rekening Utama).'),
        gap10,
        if (l.isEmpty) GkCard(child: Text('Belum ada beban rutin. Ketuk + untuk menambah.', style: tMuted)),
        if (l.isNotEmpty)
          GkList(children: [
            for (final b in l)
              GkTile(
                title: b.nama,
                sub: '${b.kategori} · tiap tgl ${b.hari} · ${rp(b.nominal)}',
                onTap: () => _ubah(b),
                trailing: sudah.contains(refBebanRutin(b, bulan))
                    ? const Pill('Tercatat', soft: Soft.ok)
                    : GkButton(belum.contains(b.teks) ? 'Catat' : 'Catat awal', kind: belum.contains(b.teks) ? BtnKind.filled : BtnKind.outline, small: true, onTap: () => _catat(b)),
              ),
          ]),
      ],
    );
  }
}

class KategoriBebanScreen extends StatefulWidget {
  const KategoriBebanScreen({super.key});

  @override
  State<KategoriBebanScreen> createState() => _KategoriBebanScreenState();
}

class _KategoriBebanScreenState extends State<KategoriBebanScreen> {
  late final Map<String, String> _m = Map.of(gk.repo.kategoriBeban);
  bool _busy = false;

  Future<void> _ubah([String? nama]) async {
    final c = TextEditingController(text: nama);
    var kel = nama == null ? 'Operasional' : _m[nama]!;
    final ok = await showGkSheet<bool>(
      context,
      title: nama == null ? 'Kategori beban baru' : 'Ubah kategori',
      builder: (context) => StatefulBuilder(
        builder: (context, set) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          GkField(label: 'Nama kategori', controller: c, white: true, autofocus: nama == null),
          gap14,
          Text('Kelompok di Laba Rugi', style: TextStyle(fontSize: 12, color: GK.muted, fontWeight: FontWeight.w600)),
          const SizedBox(height: 6),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final k in KELOMPOK_BEBAN.keys) ChoiceTag(k, selected: kel == k, onTap: () => set(() => kel = k)),
          ]),
          const SizedBox(height: 16),
          GkButton('Simpan', wide: true, onTap: () => Navigator.pop(context, true)),
          if (nama != null && nama != 'Lainnya') ...[
            gap10,
            GkButton('Hapus kategori', kind: BtnKind.text, icon: Icons.delete_outline_rounded, wide: true, onTap: () => Navigator.pop(context, false)),
          ],
        ]),
      ),
    );
    if (ok == null) return;
    setState(() {
      if (nama != null) _m.remove(nama);
      if (ok && c.text.trim().isNotEmpty) _m[c.text.trim()] = kel;
    });
  }

  Future<void> _simpan() async {
    setState(() => _busy = true);
    final ok = await gk.act(context, (r) async {
      await r.simpanKategoriBeban(_m);
      return true;
    }, done: 'Kategori beban disimpan');
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok == true) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => GkPage(
        title: 'Kategori beban',
        subtitle: 'Dipakai di Catat kas & impor mutasi',
        back: true,
        actions: [GkIconButton(icon: Icons.add_rounded, label: 'Kategori baru', onTap: () => _ubah())],
        bottom: StickyBar(children: [GkButton('Simpan', wide: true, busy: _busy, onTap: _simpan)]),
        children: [
          const Note('Setiap kategori masuk satu kelompok, sehingga Laba Rugi menampilkan beban per kelompok (mulai transaksi 1 November 2026).'),
          for (final kel in KELOMPOK_BEBAN.keys) ...[
            SectionHeader(kel),
            GkList(children: [
              for (final e in _m.entries.where((e) => e.value == kel))
                GkTile(title: e.key, trailing: Icon(Icons.chevron_right_rounded, color: GK.hint), onTap: () => _ubah(e.key)),
              if (!_m.values.contains(kel)) const GkTile(title: 'Belum ada kategori'),
            ]),
          ],
        ],
      );
}

// ───────────────────────── Tagihan lain ─────────────────────────

class TagihanLainScreen extends StatefulWidget {
  const TagihanLainScreen({super.key});

  @override
  State<TagihanLainScreen> createState() => _TagihanLainScreenState();
}

class _TagihanLainScreenState extends State<TagihanLainScreen> {
  final _nama = TextEditingController(), _wa = TextEditingController(), _dp = TextEditingController();
  final List<(TextEditingController, TextEditingController, TextEditingController)> _baris = [];
  PaymentMethod? _rek = gk.rekening.utama;
  String? _bukti;
  String? _jatuhTempo;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _tambah();
  }

  void _tambah() => setState(() => _baris.add((TextEditingController(), TextEditingController(text: '1'), TextEditingController())));

  double get _total => _baris.fold(0.0, (a, b) => a + parseAngka(b.$2.text) * parseAngka(b.$3.text));

  @override
  Widget build(BuildContext context) {
    final dp = parseAngka(_dp.text).toDouble();
    return GkPage(
      title: 'Tagihan lain',
      subtitle: 'Di luar pesanan sablon · jadi piutang',
      back: true,
      actions: [
        GkIconButton(icon: Icons.picture_as_pdf_outlined, label: 'PDF', onTap: _previewPdf),
      ],
      bottom: StickyBar(children: [
        Row(children: [
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('Total', style: tSmall), Text(rp(_total), style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800))])),
          if (_total - dp > 0) Pill('Piutang ${rpRingkas(_total - dp)}', soft: Soft.amber),
        ]),
        GkButton('Simpan & kirim WA', kind: BtnKind.ok, icon: Icons.chat_rounded, wide: true, busy: _busy, onTap: _simpan),
      ]),
      children: [
        const GkBanner(icon: Icons.info_outline_rounded, soft: Soft.sky, text: 'Untuk jual barang tanpa sablon/jasa lain. Pesanan cup sablon tetap lewat Buat invoice.'),
        const SectionHeader('Untuk'),
        GkCard(child: Column(children: [GkField(label: 'Nama / usaha', controller: _nama), gap10, GkField(label: 'No. WA', controller: _wa, keyboard: TextInputType.phone)])),
        SectionHeader('Rincian', action: 'Baris', onAction: _tambah),
        for (final (nama, qty, harga) in _baris) ...[
          GkCard(
            child: Column(children: [
              GkField(label: 'Keterangan', controller: nama),
              gap10,
              Two(
                GkField(label: 'Qty', controller: qty, keyboard: TextInputType.number, onChanged: (_) => setState(() {})),
                GkField(label: 'Harga', controller: harga, prefix: 'Rp ', keyboard: TextInputType.number, onChanged: (_) => setState(() {})),
              ),
            ]),
          ),
          gap10,
        ],
        const SectionHeader('Pembayaran'),
        GkCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            GkField(label: 'Dibayar sekarang (DP / lunas)', controller: _dp, prefix: 'Rp ', keyboard: TextInputType.number, onChanged: (_) => setState(() {})),
            gap10,
            Wrap(spacing: 6, runSpacing: 6, children: [for (final m in gk.rekening.untuk('MASUK')) ChoiceTag(m.nama, selected: _rek?.id == m.id, onTap: () => setState(() => _rek = m))]),
            if (dp > 0 && !(_rek?.tunai ?? false)) ...[
              gap10,
              if (_bukti == null)
                GkButton('Foto bukti transfer (wajib)', kind: BtnKind.outline, small: true, icon: Icons.photo_camera_outlined, onTap: () async {
                  final f = await ambilFotoBukti(context);
                  if (f != null) setState(() => _bukti = f);
                })
              else
                Row(
                  children: [
                    GkButton('Lihat Bukti', kind: BtnKind.tonal, small: true, icon: Icons.zoom_in_rounded, onTap: () => lihatFotoBukti(context, _bukti!, judul: 'Bukti Tagihan Lain')),
                    const SizedBox(width: 8),
                    GkButton('Ganti', kind: BtnKind.outline, small: true, icon: Icons.photo_camera_outlined, onTap: () async {
                      final f = await ambilFotoBukti(context);
                      if (f != null) setState(() => _bukti = f);
                    }),
                  ],
                ),
            ],
            gap10,
            GkField(
              key: ValueKey(_jatuhTempo),
              label: 'Jatuh tempo (kapan harus dibayar)',
              initial: _jatuhTempo == null ? '' : tglDari(_jatuhTempo),
              hint: 'Pilih tanggal',
              readOnly: true,
              onTap: () async {
                final t = await pilihTanggal(context, _jatuhTempo ?? Formatters.getCurrentDateStr());
                if (t != null) setState(() => _jatuhTempo = t);
              },
            ),
            gap10,
            KV('Sisa jadi piutang', rp((_total - dp).clamp(0, double.infinity))),
            const Note('Maks 3 pembayaran (DP, pembayaran 2, pelunasan); bukti transfer wajib, tunai tidak.', icon: Icons.receipt_long_outlined),
          ]),
        ),
      ],
    );
  }

  Future<void> _simpan() async {
    if (_nama.text.trim().isEmpty || _total <= 0) return toast(context, 'Isi nama dan rincian.');
    final dp = parseAngka(_dp.text).toDouble();
    if (dp > 0 && !(_rek?.tunai ?? false) && _bukti == null) return toast(context, 'Transfer wajib dengan foto bukti.');
    if (_total - dp > 0 && _jatuhTempo == null) return toast(context, 'Pilih tanggal jatuh tempo.');
    setState(() => _busy = true);
    final rincian = [for (final (n, q, h) in _baris) if (n.text.trim().isNotEmpty) '${n.text.trim()} ${parseAngka(q.text)} × ${rp(parseAngka(h.text))}'];
    final ok = await gk.act(context, (r) async {
      final id = 'PTG-LAIN-${DateTime.now().millisecondsSinceEpoch}';
      await r.saveHutangPiutang(HutangPiutangEntity(
        id: id,
        tipe: 'PIUTANG',
        pihak: _nama.text.trim(),
        keterangan: 'Tagihan lain: ${rincian.join('; ')}',
        nominal: _total,
        tanggal: Formatters.getCurrentDateStr(),
        jatuhTempo: _jatuhTempo,
        status: 'Belum Lunas',
        createdAt: DateTime.now().millisecondsSinceEpoch,
      ));
      if (dp > 0) {
        await r.recordHutangPiutangPayment(
          id: id,
          jumlah: dp,
          tanggal: Formatters.getCurrentDateStr(),
          metode: (_rek?.tunai ?? false) ? 'Kas Tunai' : 'Transfer Bank',
          sumberDana: _rek?.nama,
          buktiPath: _bukti,
        );
      }
      return true;
    }, done: 'Tagihan dibuat');
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok != true) return;
    final rek = gk.rekening.utama;
    final teks = gk.repo.chat('tagihan_lain', {
      'nama': _nama.text.trim(),
      'rincian': rincian.map((x) => '- $x').join('\n'),
      'total': rp(_total),
      'pembayaran': dp > 0 ? ', sudah dibayar ${rp(dp)}, sisa ${rp(_total - dp)}' : '',
      'rekening': (rek == null || rek.nomorRekening.trim().isEmpty)
          ? null
          : 'Transfer ke ${rek.nama} ${rek.nomorRekening}${rek.atasNama.trim().isNotEmpty ? ' a.n. ${rek.atasNama}' : ''}.',
    });
    await launchUrl(Uri.parse('https://wa.me/${nomorWa(_wa.text)}?text=${Uri.encodeComponent(teks)}'), mode: LaunchMode.externalApplication);
    if (mounted) Navigator.pop(context);
  }

  void _previewPdf() {
    final rincian = _baris
        .where((b) => parseAngka(b.$2.text) > 0 && parseAngka(b.$3.text) > 0)
        .map((b) => HpInvoiceItem(
              deskripsi: b.$1.text.trim().isEmpty ? 'Item' : b.$1.text.trim(),
              qty: parseAngka(b.$2.text).toDouble(),
              hargaSatuan: parseAngka(b.$3.text).toDouble(),
            ))
        .toList();
    if (rincian.isEmpty) return toast(context, 'Tambahkan rincian tagihan dulu.');
    final hp = HpInvoiceData(
      nomorInvoice: 'INV-TAG-${DateTime.now().millisecondsSinceEpoch.toString().substring(7)}',
      tipe: 'PIUTANG',
      pihak: _nama.text.trim().isEmpty ? 'Pelanggan' : _nama.text.trim(),
      pihakKontak: _wa.text.trim(),
      tanggal: Formatters.getCurrentDateStr(),
      jatuhTempo: _jatuhTempo,
      items: rincian,
      dpNominal: parseAngka(_dp.text).toDouble(),
      catatan: '',
    );
    showGkSheet<void>(
      context,
      title: 'PDF Tagihan Lain',
      builder: (ctx) => GkList(children: [
        GkTile(
          leading: const IconBox(Icons.print_rounded, soft: Soft.amber),
          title: 'Cetak / Preview Tagihan Lain',
          onTap: () {
            Navigator.pop(ctx);
            PdfService.printHpInvoicePdf(
              data: hp,
              profile: gk.repo.getCompanyProfile(),
              rekeningUtama: gk.rekening.utama,
            );
          },
        ),
        GkTile(
          leading: const IconBox(Icons.share_rounded, soft: Soft.sky),
          title: 'Bagikan PDF Tagihan Lain',
          onTap: () {
            Navigator.pop(ctx);
            PdfService.shareHpInvoicePdf(
              data: hp,
              profile: gk.repo.getCompanyProfile(),
              rekeningUtama: gk.rekening.utama,
            );
          },
        ),
      ]),
    );
  }
}

// ───────────────────────── Widget Bantu Stitch (Uang) ─────────────────────────

class _CashflowQuickPill extends StatelessWidget {
  const _CashflowQuickPill({
    required this.icon,
    required this.iconColor,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final Color iconColor;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: GK.line),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 15, color: iconColor),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(fontFamily: GK.font, fontSize: 12, fontWeight: FontWeight.w700, color: GK.ink),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StitchAgingDonutCard extends StatelessWidget {
  const _StitchAgingDonutCard({
    required this.total,
    required this.totalLabel,
    required this.b1Label,
    required this.b1Value,
    required this.b2Label,
    required this.b2Value,
    required this.b3Label,
    required this.b3Value,
    required this.summaryLabel,
    required this.summaryBadge,
  });

  final double total;
  final String totalLabel;
  final String b1Label;
  final double b1Value;
  final String b2Label;
  final double b2Value;
  final String b3Label;
  final double b3Value;
  final String summaryLabel;
  final String summaryBadge;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: GK.line),
        boxShadow: const [BoxShadow(color: Color(0x0A000000), blurRadius: 14, offset: Offset(0, 4))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              SizedBox(
                width: 96,
                height: 96,
                child: CustomPaint(
                  painter: _StitchAgingDonutPainter(
                    b1: b1Value,
                    b2: b2Value,
                    b3: b3Value,
                  ),
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(totalLabel, style: TextStyle(fontFamily: GK.font, fontSize: 9.5, fontWeight: FontWeight.w600, color: GK.muted)),
                        Text(
                          rpRingkas(total),
                          style: TextStyle(fontFamily: GK.font, fontSize: 12.5, fontWeight: FontWeight.w800, color: GK.ink, fontFeatures: const [FontFeature.tabularFigures()]),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  children: [
                    _AgingLegendRow(color: const Color(0xFF15803D), label: b1Label, value: rpRingkas(b1Value)),
                    const SizedBox(height: 8),
                    _AgingLegendRow(color: const Color(0xFFD97706), label: b2Label, value: rpRingkas(b2Value)),
                    const SizedBox(height: 8),
                    _AgingLegendRow(color: GK.red, label: b3Label, value: rpRingkas(b3Value)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Container(height: 1, color: GK.line),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Text(summaryLabel, style: TextStyle(fontFamily: GK.font, fontSize: 12, fontWeight: FontWeight.w700, color: GK.ink)),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(color: const Color(0xFFD1FAE5), borderRadius: BorderRadius.circular(999)),
                child: Text(summaryBadge, style: const TextStyle(fontFamily: GK.font, fontSize: 10.5, fontWeight: FontWeight.w800, color: Color(0xFF065F46))),
              ),
            ],
          ),
          const SizedBox(height: 8),
          StackedBar([
            (b1Value.round(), const Color(0xFF15803D)),
            (b2Value.round(), const Color(0xFFD97706)),
            (b3Value.round(), GK.red),
          ]),
        ],
      ),
    );
  }
}

class _AgingLegendRow extends StatelessWidget {
  const _AgingLegendRow({required this.color, required this.label, required this.value});
  final Color color;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Row(
        children: [
          Container(width: 8, height: 8, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
          const SizedBox(width: 6),
          Expanded(
            child: Text(label, style: TextStyle(fontFamily: GK.font, fontSize: 11, fontWeight: FontWeight.w600, color: GK.muted), overflow: TextOverflow.ellipsis),
          ),
          Text(value, style: TextStyle(fontFamily: GK.font, fontSize: 11.5, fontWeight: FontWeight.w800, color: GK.ink, fontFeatures: const [FontFeature.tabularFigures()])),
        ],
      );
}

class _StitchAgingDonutPainter extends CustomPainter {
  _StitchAgingDonutPainter({required this.b1, required this.b2, required this.b3});
  final double b1, b2, b3;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = math.min(size.width, size.height) / 2 - 7;
    const stroke = 11.0;
    final bg = Paint()
      ..color = const Color(0xFFF1F5F9)
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke;
    canvas.drawCircle(center, radius, bg);

    final total = b1 + b2 + b3;
    if (total <= 0) return;

    var start = -math.pi / 2;
    void drawSeg(double val, Color c) {
      if (val <= 0) return;
      final sweep = (val / total) * math.pi * 2;
      final paint = Paint()
        ..color = c
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.butt
        ..strokeWidth = stroke;
      canvas.drawArc(Rect.fromCircle(center: center, radius: radius), start, sweep, false, paint);
      start += sweep;
    }

    drawSeg(b1, const Color(0xFF15803D));
    drawSeg(b2, const Color(0xFFD97706));
    drawSeg(b3, GK.red);
  }

  @override
  bool shouldRepaint(covariant _StitchAgingDonutPainter old) => old.b1 != b1 || old.b2 != b2 || old.b3 != b3;
}

class _StitchHutangTicketCard extends StatelessWidget {
  const _StitchHutangTicketCard({
    required this.h,
    required this.hari,
    required this.onTap,
    required this.onCetak,
    required this.onBayar,
  });

  final HutangPiutangEntity h;
  final String hari;
  final VoidCallback onTap;
  final VoidCallback onCetak;
  final VoidCallback onBayar;

  @override
  Widget build(BuildContext context) {
    final lunas = h.status != 'Belum Lunas';
    final jt = (h.jatuhTempo ?? '').isNotEmpty ? normalTanggal(h.jatuhTempo!) : '';
    final telat = !lunas && jt.isNotEmpty && jt.compareTo(hari) < 0;
    final segera = !lunas && !telat && jt.isNotEmpty && (parseTgl(jt)?.difference(DateTime.now()).inDays ?? 99) <= 7;
    final menunggu = h.statusFaktur == 'MENUNGGU';
    final po = h.poId == null ? null : gk.db.store.purchaseOrders[h.poId];

    final Color bgBand;
    final Color chipBg;
    final Color chipFg;
    final String badgeText;
    if (lunas) {
      bgBand = const Color(0xFFE6F7EE);
      chipBg = Colors.white;
      chipFg = const Color(0xFF15803D);
      badgeText = 'Lunas';
    } else if (telat) {
      final d = parseTgl(jt);
      final days = d == null ? 0 : DateTime.now().difference(d).inDays.abs();
      bgBand = const Color(0xFFFCE8EB);
      chipBg = Colors.white;
      chipFg = GK.redDeep;
      badgeText = 'Lewat $days Hari';
    } else if (menunggu) {
      bgBand = const Color(0xFFFEF3C7);
      chipBg = Colors.white;
      chipFg = const Color(0xFFB45309);
      badgeText = 'Menunggu Faktur';
    } else if (segera) {
      bgBand = const Color(0xFFFEF3C7);
      chipBg = Colors.white;
      chipFg = const Color(0xFFB45309);
      badgeText = 'Segera JT';
    } else {
      bgBand = const Color(0xFFE6F7EE);
      chipBg = Colors.white;
      chipFg = const Color(0xFF15803D);
      badgeText = 'Dalam Tempo';
    }

    final ref = (h.nomorFaktur ?? '').isNotEmpty
        ? h.nomorFaktur!
        : (po != null ? po.nomorPO : h.id);
    final tempoText = jt.isNotEmpty ? 'Tempo ${tglDari(jt)}' : h.keterangan;

    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: GK.line),
            boxShadow: const [BoxShadow(color: Color(0x0A000000), blurRadius: 12, offset: Offset(0, 3))],
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              Container(
                color: bgBand,
                padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
                child: Row(
                  children: [
                    Monogram(h.pihak, tone: telat ? Tone.red : (lunas ? Tone.ok : Tone.amber), small: true),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '$ref · $tempoText',
                            style: TextStyle(fontFamily: GK.font, fontSize: 10.5, fontWeight: FontWeight.w600, color: GK.muted),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            h.pihak,
                            style: TextStyle(fontFamily: GK.font, fontSize: 14, fontWeight: FontWeight.w800, color: GK.ink),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                      decoration: BoxDecoration(color: chipBg, borderRadius: BorderRadius.circular(999)),
                      child: Text(badgeText, style: TextStyle(fontFamily: GK.font, fontSize: 10.5, fontWeight: FontWeight.w800, color: chipFg)),
                    ),
                  ],
                ),
              ),
              const _TicketDashLine(),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(lunas ? 'Nominal Lunas' : 'Sisa Hutang', style: TextStyle(fontFamily: GK.font, fontSize: 10.5, fontWeight: FontWeight.w600, color: GK.muted)),
                          Text(
                            rp(h.nominal),
                            style: TextStyle(fontFamily: GK.font, fontSize: 16, fontWeight: FontWeight.w800, color: lunas ? GK.ok : GK.redDeep, fontFeatures: const [FontFeature.tabularFigures()]),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      constraints: const BoxConstraints.tightFor(width: 34, height: 34),
                      padding: EdgeInsets.zero,
                      icon: Icon(Icons.print_outlined, size: 18, color: GK.muted),
                      tooltip: 'Cetak / Bagikan Faktur Hutang',
                      onPressed: onCetak,
                    ),
                    if (!lunas) ...[
                      const SizedBox(width: 4),
                      StitchHeaderCtaPill(label: 'Bayar', icon: Icons.payments_outlined, onTap: onBayar),
                    ],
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

class _StitchPiutangTicketCard extends StatelessWidget {
  const _StitchPiutangTicketCard({
    required this.p,
    required this.onWa,
    required this.onDetail,
  });

  final PiutangCustomer p;
  final VoidCallback onWa;
  final VoidCallback onDetail;

  @override
  Widget build(BuildContext context) {
    final total = p.tagihan.fold(0.0, (a, t) => a + t.$3);
    final telat = p.hariTerlamaTelat;
    final Color bgBand;
    final Color chipFg;
    final String badgeText;
    if (telat > 30) {
      bgBand = const Color(0xFFFCE8EB);
      chipFg = GK.redDeep;
      badgeText = '>$telat Hari Lewat';
    } else if (telat > 0) {
      bgBand = const Color(0xFFFEF3C7);
      chipFg = const Color(0xFFB45309);
      badgeText = 'Telat $telat Hari';
    } else {
      bgBand = const Color(0xFFE6F7EE);
      chipFg = const Color(0xFF15803D);
      badgeText = '0-30 Hari';
    }
    final firstInv = p.tagihan.firstOrNull;
    final subRef = firstInv == null
        ? '${p.tagihan.length} tagihan'
        : '${firstInv.$1} · ${p.tagihan.length} tagihan';

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: GK.line),
        boxShadow: const [BoxShadow(color: Color(0x0A000000), blurRadius: 12, offset: Offset(0, 3))],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          Container(
            color: bgBand,
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
            child: Row(
              children: [
                Monogram(p.nama, tone: toneFor(p.nama), small: true),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(subRef, style: TextStyle(fontFamily: GK.font, fontSize: 10.5, fontWeight: FontWeight.w600, color: GK.muted), maxLines: 1, overflow: TextOverflow.ellipsis),
                      const SizedBox(height: 2),
                      Text(p.nama, style: TextStyle(fontFamily: GK.font, fontSize: 14, fontWeight: FontWeight.w800, color: GK.ink), maxLines: 1, overflow: TextOverflow.ellipsis),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(999)),
                  child: Text(badgeText, style: TextStyle(fontFamily: GK.font, fontSize: 10.5, fontWeight: FontWeight.w800, color: chipFg)),
                ),
              ],
            ),
          ),
          const _TicketDashLine(),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Sisa Tagihan', style: TextStyle(fontFamily: GK.font, fontSize: 10.5, fontWeight: FontWeight.w600, color: GK.muted)),
                      Text(
                        rp(total),
                        style: TextStyle(fontFamily: GK.font, fontSize: 16, fontWeight: FontWeight.w800, color: GK.redDeep, fontFeatures: const [FontFeature.tabularFigures()]),
                      ),
                    ],
                  ),
                ),
                StitchHeaderCtaPill(
                  label: 'Kirim WA',
                  icon: Icons.chat_outlined,
                  color: const Color(0xFF065F46),
                  onTap: onWa,
                ),
                const SizedBox(width: 6),
                StitchHeaderCtaPill(label: 'Detail', icon: Icons.arrow_forward_rounded, onTap: onDetail),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _TicketDashLine extends StatelessWidget {
  const _TicketDashLine();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 14,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: LayoutBuilder(
              builder: (_, c) {
                const w = 5.0;
                const gap = 4.0;
                final count = (c.maxWidth / (w + gap)).floor();
                return Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    for (var i = 0; i < count; i++) Container(width: w, height: 1, color: GK.line),
                  ],
                );
              },
            ),
          ),
          Positioned(
            left: -7,
            child: Container(
              width: 14,
              height: 14,
              decoration: BoxDecoration(color: const Color(0xFFF4F5F7), shape: BoxShape.circle, border: Border.all(color: GK.line)),
            ),
          ),
          Positioned(
            right: -7,
            child: Container(
              width: 14,
              height: 14,
              decoration: BoxDecoration(color: const Color(0xFFF4F5F7), shape: BoxShape.circle, border: Border.all(color: GK.line)),
            ),
          ),
        ],
      ),
    );
  }
}

class _StitchBankSyncCard extends StatelessWidget {
  const _StitchBankSyncCard({
    required this.rekeningLabel,
    required this.totalMutasi,
    required this.cocokCount,
    required this.tinjauCount,
  });

  final String rekeningLabel;
  final int totalMutasi;
  final int cocokCount;
  final int tinjauCount;

  @override
  Widget build(BuildContext context) {
    final pct = totalMutasi == 0 ? 100 : ((cocokCount / totalMutasi) * 100).round().clamp(0, 100);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: GK.line),
        boxShadow: const [BoxShadow(color: Color(0x0A000000), blurRadius: 14, offset: Offset(0, 4))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(color: const Color(0xFFE0F2FE), borderRadius: BorderRadius.circular(12)),
                child: const Icon(Icons.account_balance_rounded, size: 20, color: Color(0xFF0369A1)),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Mutasi $rekeningLabel', style: TextStyle(fontFamily: GK.font, fontSize: 13.5, fontWeight: FontWeight.w800, color: GK.ink), maxLines: 1, overflow: TextOverflow.ellipsis),
                    Text('$totalMutasi mutasi rekening koran', style: TextStyle(fontFamily: GK.font, fontSize: 11, fontWeight: FontWeight.w600, color: GK.muted)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
            decoration: BoxDecoration(color: const Color(0xFFF4F5F7), borderRadius: BorderRadius.circular(14)),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    children: [
                      Text('Total Mutasi', style: TextStyle(fontFamily: GK.font, fontSize: 10.5, fontWeight: FontWeight.w600, color: GK.muted)),
                      const SizedBox(height: 2),
                      Text('$totalMutasi', style: TextStyle(fontFamily: GK.font, fontSize: 18, fontWeight: FontWeight.w800, color: GK.ink)),
                    ],
                  ),
                ),
                Expanded(
                  child: Column(
                    children: [
                      Text('Cocok Otomatis', style: TextStyle(fontFamily: GK.font, fontSize: 10.5, fontWeight: FontWeight.w600, color: GK.muted)),
                      const SizedBox(height: 2),
                      Text('$cocokCount', style: const TextStyle(fontFamily: GK.font, fontSize: 18, fontWeight: FontWeight.w800, color: Color(0xFF15803D))),
                    ],
                  ),
                ),
                Expanded(
                  child: Column(
                    children: [
                      Text('Perlu Ditinjau', style: TextStyle(fontFamily: GK.font, fontSize: 10.5, fontWeight: FontWeight.w600, color: GK.muted)),
                      const SizedBox(height: 2),
                      Text('$tinjauCount', style: TextStyle(fontFamily: GK.font, fontSize: 18, fontWeight: FontWeight.w800, color: GK.redDeep)),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(color: const Color(0xFFECFDF5), borderRadius: BorderRadius.circular(12)),
            child: Row(
              children: [
                const Icon(Icons.check_circle_outline_rounded, size: 16, color: Color(0xFF047857)),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '$pct% mutasi cocok otomatis ($cocokCount dari $totalMutasi)',
                    style: const TextStyle(fontFamily: GK.font, fontSize: 11.5, fontWeight: FontWeight.w700, color: Color(0xFF047857)),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _StitchReconcileSideCard extends StatelessWidget {
  const _StitchReconcileSideCard({
    required this.koranTitle,
    required this.koranAmount,
    required this.koranMasuk,
    required this.ledgerTitle,
    required this.ledgerSub,
    required this.matched,
  });

  final String koranTitle;
  final String koranAmount;
  final bool koranMasuk;
  final String ledgerTitle;
  final String ledgerSub;
  final bool matched;

  @override
  Widget build(BuildContext context) {
    return Stack(
      alignment: Alignment.center,
      children: [
        Row(
          children: [
            Expanded(
              child: Container(
                padding: const EdgeInsets.fromLTRB(10, 10, 14, 10),
                decoration: BoxDecoration(
                  color: const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: GK.line),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Rekening Koran', style: TextStyle(fontFamily: GK.font, fontSize: 10, fontWeight: FontWeight.w600, color: GK.muted)),
                    const SizedBox(height: 2),
                    Text(koranTitle, style: TextStyle(fontFamily: GK.font, fontSize: 11.5, fontWeight: FontWeight.w800, color: GK.ink), maxLines: 2, overflow: TextOverflow.ellipsis),
                    const SizedBox(height: 4),
                    Text(
                      koranAmount,
                      style: TextStyle(fontFamily: GK.font, fontSize: 12, fontWeight: FontWeight.w800, color: koranMasuk ? const Color(0xFF15803D) : GK.redDeep, fontFeatures: const [FontFeature.tabularFigures()]),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Container(
                padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
                decoration: BoxDecoration(
                  color: matched ? const Color(0xFFF0FDF4) : const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: matched ? const Color(0xFFBBF7D0) : GK.line),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text('Ledger Internal', style: TextStyle(fontFamily: GK.font, fontSize: 10, fontWeight: FontWeight.w600, color: GK.muted)),
                    const SizedBox(height: 2),
                    Text(
                      ledgerTitle,
                      textAlign: TextAlign.right,
                      style: TextStyle(
                        fontFamily: GK.font,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        fontStyle: matched ? FontStyle.normal : FontStyle.italic,
                        color: matched ? GK.ink : GK.muted,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      ledgerSub,
                      textAlign: TextAlign.right,
                      style: TextStyle(fontFamily: GK.font, fontSize: 10.5, fontWeight: FontWeight.w600, color: matched ? const Color(0xFF15803D) : GK.muted),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        Container(
          width: 24,
          height: 24,
          decoration: BoxDecoration(
            color: matched ? const Color(0xFF065F46) : GK.redDeep,
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white, width: 2),
          ),
          alignment: Alignment.center,
          child: Text(
            matched ? 'VS' : '?',
            style: const TextStyle(fontFamily: GK.font, fontSize: 9, fontWeight: FontWeight.w800, color: Colors.white),
          ),
        ),
      ],
    );
  }
}

