// Sistem (artboard I-*): persetujuan, pengaturan, profil usaha, rekening, aturan produksi, staf, log aktivitas.
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:http/http.dart' as http;
import 'package:flutter/material.dart';

import '../../core/akuntansi.dart' show normalTanggal;
import '../../core/auth_manager.dart';
import '../../core/entities.dart';
import '../../core/indopack_repository.dart';
import '../../core/jadwal_produksi.dart' show JadwalAturan, JadwalProduksi, Mesin;
import '../../core/helpers.dart' show ALASAN_REJECT_BAWAAN, ALASAN_TELAT_BAWAAN, daftarAlasan;
import '../../core/payment_methods.dart';
import '../../core/pdf_service.dart' show InvoiceTemplate;
import '../../core/pengaturan_lokal.dart';
import '../../core/opname.dart';
import 'opname_acc.dart';
import '../app.dart';
import '../bukti.dart';
import '../data.dart';
import '../format.dart';
import '../kit.dart';
import '../nav.dart';
import '../widgets.dart';
import '../widgets/indopack_bento_kit.dart';
import '../widgets/stitch_exact_components.dart';
import 'wilayah_sheet.dart' show TombolWilayah;
import 'invoices.dart' show marginInvoice;
import 'lainnya.dart' show KartuAkun;

Widget _hanyaOwner(String judul) => GkPage(
      title: judul,
      back: true,
      children: const [EmptyState(icon: Icons.lock_outline_rounded, title: 'Khusus Owner', message: 'Halaman ini hanya bisa dibuka akun Owner.')],
    );

// ───────────────────────── Persetujuan ─────────────────────────

class PersetujuanScreen extends StatefulWidget {
  const PersetujuanScreen({super.key});

  @override
  State<PersetujuanScreen> createState() => _PersetujuanScreenState();
}

class _PersetujuanScreenState extends State<PersetujuanScreen> {
  String _f = 'Semua';

  Future<Map<String, List<String>>> _alasan() async => {
        for (final i in gk.db.store.invoices.values.where((i) => i.statusApproval == 'Menunggu Persetujuan')) i.id: await gk.repo.alasanPerluApproval(i.id),
      };

  @override
  Widget build(BuildContext context) {
    if (!gk.isOwner) return _hanyaOwner('Persetujuan');
    return LiveFuture<Map<String, List<String>>>(
      load: _alasan,
      builder: (context, alasan) {
        final inv = gk.db.store.invoices.values.where((i) => i.statusApproval == 'Menunggu Persetujuan').toList()..sort((a, b) => b.createdAt.compareTo(a.createdAt));
        final kas = gk.db.store.cashflowTransactions.values.where((t) => t.statusApproval == 'Menunggu Persetujuan' || t.statusApproval == 'PENDING').toList()
          ..sort((a, b) => b.timestamp.compareTo(a.timestamp));
        final opname = gk.repo.permintaanOpnameMenunggu;
        final total = inv.length + kas.length + opname.length;
        return GkPage(
          title: 'Persetujuan',
          under: Wrap(spacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [const OwnerTag(), Text('$total menunggu', style: tSmall)]),
          back: true,
          children: [
            Row(children: [
              Expanded(
                child: IndoPackBentoCard(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                  borderRadius: 18,
                  backgroundColor: inv.isNotEmpty ? StitchTokens.primaryContainer : StitchTokens.surface,
                  borderColor: inv.isNotEmpty ? StitchTokens.primary.withValues(alpha: 0.25) : StitchTokens.border,
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Invoice', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: inv.isNotEmpty ? StitchTokens.primary : StitchTokens.muted)),
                    const SizedBox(height: 4),
                    Text('${inv.length}', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, fontFeatures: kIndoPackTabular, color: inv.isNotEmpty ? StitchTokens.primary : StitchTokens.obsidian)),
                  ]),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: IndoPackBentoCard(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                  borderRadius: 18,
                  backgroundColor: kas.isNotEmpty ? StitchTokens.warningContainer : StitchTokens.surface,
                  borderColor: kas.isNotEmpty ? StitchTokens.warning.withValues(alpha: 0.3) : StitchTokens.border,
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Kas', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: kas.isNotEmpty ? StitchTokens.warningInk : StitchTokens.muted)),
                    const SizedBox(height: 4),
                    Text('${kas.length}', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, fontFeatures: kIndoPackTabular, color: kas.isNotEmpty ? StitchTokens.warningInk : StitchTokens.obsidian)),
                  ]),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: IndoPackBentoCard(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                  borderRadius: 18,
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Text('Opname', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: StitchTokens.muted)),
                    const SizedBox(height: 4),
                    Text('${opname.length}', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, fontFeatures: kIndoPackTabular, color: StitchTokens.obsidian)),
                  ]),
                ),
              ),
            ]),
            const SizedBox(height: 12),
            FilterChips<String>(
              items: [('Semua', 'Semua', total), ('Invoice', 'Invoice', inv.length), ('Kas', 'Kas', kas.length), ('Opname', 'Opname', opname.length)],
              value: _f,
              onChanged: (v) => setState(() => _f = v),
            ),
            gap10,
            if (total == 0) const EmptyState(icon: Icons.verified_user_outlined, title: 'Tidak ada yang menunggu', message: 'Semua permintaan sudah diputuskan.'),
            if (_f == 'Semua' || _f == 'Invoice')
              for (final i in inv) ...[_KartuApprovalInvoice(i, alasan[i.id] ?? const []), gap10],
            if (_f == 'Semua' || _f == 'Kas')
              for (final t in kas) ...[_KartuApprovalKas(t), gap10],
            if (_f == 'Semua' || _f == 'Opname')
              for (final p in opname) ...[KartuAccOpname(p), gap10],
          ],
        );
      },
    );
  }
}

class _KartuApprovalInvoice extends StatelessWidget {
  const _KartuApprovalInvoice(this.inv, this.alasan);
  final InvoiceEntity inv;
  final List<String> alasan;

  @override
  Widget build(BuildContext context) {
    final m = marginInvoice(inv);
    final dibuat = inv.createdAt > 0 ? DateTime.fromMillisecondsSinceEpoch(inv.createdAt) : null;
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        onTap: () => persetujuanSheet(context, inv, alasan),
        borderRadius: BorderRadius.circular(20),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: GK.line),
            boxShadow: const [BoxShadow(color: Color(0x0A000000), blurRadius: 12, offset: Offset(0, 3))],
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Stitch 03B: Header pastel amber dengan badge kategori & usia permintaan
              Container(
                color: const Color(0xFFFEF3C7),
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(999)),
                          child: Text(
                            alasan.isEmpty ? 'ACC Invoice' : alasan.first,
                            style: const TextStyle(fontFamily: GK.font, fontSize: 10.5, fontWeight: FontWeight.w800, color: Color(0xFF92400E)),
                          ),
                        ),
                        const Spacer(),
                        if (dibuat != null) Text(lalu(dibuat), style: TextStyle(fontFamily: GK.font, fontSize: 11, fontWeight: FontWeight.w600, color: GK.muted)),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(namaCustomer(inv.customerId), style: TextStyle(fontFamily: GK.font, fontSize: 15, fontWeight: FontWeight.w800, color: GK.ink)),
                              const SizedBox(height: 2),
                              Text(inv.nomorInvoice, style: TextStyle(fontFamily: GK.font, fontSize: 11.5, fontWeight: FontWeight.w600, color: GK.muted)),
                            ],
                          ),
                        ),
                        if (m != null)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(999), border: Border.all(color: const Color(0xFFF59E0B))),
                            child: Text('Margin ${desimal(m)}%', style: TextStyle(fontFamily: GK.font, fontSize: 10.5, fontWeight: FontWeight.w800, color: m < 10 ? GK.redDeep : const Color(0xFF92400E))),
                          ),
                      ],
                    ),
                    if (alasan.length > 1) ...[
                      const SizedBox(height: 6),
                      for (final a in alasan.skip(1)) Text('• $a', style: TextStyle(fontFamily: GK.font, fontSize: 11, color: GK.muted)),
                    ],
                    if ((inv.catatan ?? '').trim().isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text('"${inv.catatan!.trim()}"', style: TextStyle(fontFamily: GK.font, fontSize: 11, fontStyle: FontStyle.italic, color: GK.muted)),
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
                          Text('Nilai Pesanan', style: TextStyle(fontFamily: GK.font, fontSize: 10.5, color: GK.muted)),
                          Text(rp(inv.totalAkhir), style: TextStyle(fontFamily: GK.font, fontSize: 15.5, fontWeight: FontWeight.w800, color: GK.ink, fontFeatures: const [FontFeature.tabularFigures()])),
                        ],
                      ),
                    ),
                    GkButton('Tolak', kind: BtnKind.outline, small: true, onTap: () => _tolak(context, (r, a) => r.rejectInvoice(inv.id, a))),
                    const SizedBox(width: 8),
                    StitchHeaderCtaPill(
                      label: 'Setujui',
                      icon: Icons.check_rounded,
                      color: const Color(0xFF065F46),
                      onTap: () => gk.act(context, (r) => r.approveInvoice(inv.id), done: '${inv.nomorInvoice} disetujui'),
                    ),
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

Future<void> persetujuanSheet(BuildContext context, InvoiceEntity inv, List<String> alasan) {
  final items = gk.db.store.invoiceItems.values.where((it) => it.invoiceId == inv.id).toList();
  final m = marginInvoice(inv);
  final labaKotor = m != null ? (inv.totalAkhir * m / 100) : null;
  final custName = namaCustomer(inv.customerId);
  final custInvoices = gk.db.store.invoices.values.where((i) => i.customerId == inv.customerId && i.statusPesanan == 'Selesai').length;
  final catatan = TextEditingController();

  return showGkSheet<void>(
    context,
    title: m != null ? 'Margin ${desimal(m)}%' : 'Persetujuan pesanan',
    trailing: const OwnerTag(),
    builder: (ctx) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        GkCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Monogram(custName, tone: toneFor(custName), small: true),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(custName, style: tB),
                        Text('${inv.nomorInvoice} · ${inv.marketing ?? 'Staf'}', style: tSmall),
                      ],
                    ),
                  ),
                ],
              ),
              const Divider(height: 20),
              for (final it in items) ...[
                KV(it.namaBarang, '${angka(it.qty)} pcs · ${rp(it.hargaSatuan)} / pcs'),
                if (it.hppFifoPerPcs > 0)
                  KV('Modal FIFO', '${rp(it.hppFifoPerPcs)} / pcs'),
              ],
              KV('Total akhir', rp(inv.totalAkhir)),
              if (labaKotor != null) KV('Laba kotor pesanan', rp(labaKotor)),
            ],
          ),
        ),
        const SizedBox(height: 10),
        GkCard(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: GkTile(
            leading: const IconBox(Icons.history_rounded, soft: Soft.ok),
            title: 'Riwayat customer',
            sub: '$custInvoices pesanan selesai tercatat',
          ),
        ),
        const SizedBox(height: 12),
        GkField(
          label: 'Catatan untuk staf (opsional)',
          controller: catatan,
          white: true,
          lines: 2,
          hint: 'mis. oke sekali ini, pesanan berikutnya naikkan harga',
        ),
        const SizedBox(height: 18),
        Row(
          children: [
            Expanded(
              flex: 10,
              child: GkButton(
                'Tolak',
                kind: BtnKind.outline,
                onTap: () {
                  Navigator.pop(ctx);
                  _tolak(context, (r, a) => r.rejectInvoice(inv.id, a));
                },
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              flex: 13,
              child: GkButton(
                'Setujui ${rp(inv.totalAkhir)}',
                icon: Icons.check_rounded,
                onTap: () async {
                  Navigator.pop(ctx);
                  await gk.act(
                    context,
                    (r) => r.approveInvoice(inv.id),
                    done: '${inv.nomorInvoice} disetujui',
                  );
                },
              ),
            ),
          ],
        ),
      ],
    ),
  );
}

class _KartuApprovalKas extends StatelessWidget {
  const _KartuApprovalKas(this.t);
  final CashflowTransactionEntity t;

  @override
  Widget build(BuildContext context) {
    final masuk = t.tipe == 'MASUK';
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
          Container(
            color: masuk ? const Color(0xFFE6F7EE) : const Color(0xFFFCE8EB),
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(999)),
                      child: Text(
                        masuk ? 'Kas Masuk' : 'Kas Keluar',
                        style: TextStyle(fontFamily: GK.font, fontSize: 10.5, fontWeight: FontWeight.w800, color: masuk ? const Color(0xFF065F46) : GK.redDeep),
                      ),
                    ),
                    const Spacer(),
                    Text(tglDari(normalTanggal(t.tanggal)), style: TextStyle(fontFamily: GK.font, fontSize: 11, fontWeight: FontWeight.w600, color: GK.muted)),
                  ],
                ),
                const SizedBox(height: 8),
                Text(t.kategori, style: TextStyle(fontFamily: GK.font, fontSize: 14.5, fontWeight: FontWeight.w800, color: GK.ink)),
                if (t.keterangan.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(t.keterangan, style: TextStyle(fontFamily: GK.font, fontSize: 11.5, color: GK.muted), maxLines: 2, overflow: TextOverflow.ellipsis),
                ],
                if ((t.buktiPath ?? '').isNotEmpty) ...[
                  const SizedBox(height: 6),
                  InkWell(
                    onTap: () => lihatFotoBukti(context, t.buktiPath!, judul: 'Bukti Kas: ${t.kategori}'),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.receipt_rounded, size: 15, color: GK.sky),
                        const SizedBox(width: 4),
                        Text('Lihat Foto Bukti', style: TextStyle(fontFamily: GK.font, fontSize: 11.5, fontWeight: FontWeight.w700, color: GK.sky)),
                      ],
                    ),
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
                      Text('Nominal Kas', style: TextStyle(fontFamily: GK.font, fontSize: 10.5, color: GK.muted)),
                      Text(rp(t.nominal), style: TextStyle(fontFamily: GK.font, fontSize: 15.5, fontWeight: FontWeight.w800, color: masuk ? const Color(0xFF047857) : GK.redDeep, fontFeatures: const [FontFeature.tabularFigures()])),
                    ],
                  ),
                ),
                GkButton('Tolak', kind: BtnKind.outline, small: true, onTap: () => _tolak(context, (r, a) => r.rejectCashflow(t.id, a))),
                const SizedBox(width: 8),
                StitchHeaderCtaPill(
                  label: 'Setujui',
                  icon: Icons.check_rounded,
                  color: const Color(0xFF065F46),
                  onTap: () => gk.act(context, (r) => r.approveCashflow(t.id), done: 'Disetujui'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

Future<void> _tolak(BuildContext context, Future<void> Function(IndopackRepository r, String? alasan) f) {
  final a = TextEditingController();
  return showGkSheet<void>(
    context,
    title: 'Tolak',
    builder: (context) => Column(children: [
      GkField(label: 'Alasan untuk staf (opsional)', controller: a, white: true, lines: 2, autofocus: true),
      const SizedBox(height: 16),
      GkButton('Tolak', wide: true, onTap: () async {
        final ok = await gk.act(context, (r) async {
          await f(r, a.text.trim().isEmpty ? null : a.text.trim());
          return true;
        }, done: 'Ditolak');
        if (ok == true && context.mounted) Navigator.pop(context);
      }),
    ]),
  );
}

// ───────────────────────── Pengaturan ─────────────────────────

class PengaturanScreen extends StatelessWidget {
  const PengaturanScreen({super.key});

  @override
  Widget build(BuildContext context) => Live(builder: (context) {
        Widget m(IconData i, String t, String? s, String rute, {bool owner = false}) => GkTile(
              leading: IconBox(i, soft: Soft.gray),
              title: t,
              sub: s,
              trailing: owner ? const OwnerTag() : Icon(Icons.chevron_right_rounded, color: GK.hint),
              onTap: () => bukaRute(context, rute),
            );
        final rek = gk.rekening.all.where((r) => r.aktif).toList();
        return GkPage(
          title: 'Pengaturan',
          back: true,
          children: [
            const KartuAkun(),
            if (gk.lihatSemua) ...[
              const StitchSectionHeader('Usaha'),
              StitchCard(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                child: Column(children: [
                  m(Icons.storefront_rounded, 'Profil usaha & invoice', 'Identitas, catatan bawaan, pilihan sablon', 'profil_usaha'),
                  Divider(height: 1, color: GK.line),
                  m(Icons.account_balance_rounded, 'Rekening', '${rek.length} rekening${gk.rekening.utama == null ? '' : ' · ${gk.rekening.utama!.nama} utama'}', 'rekening'),
                  Divider(height: 1, color: GK.line),
                  m(Icons.chat_outlined, 'Template chat', 'Teks WhatsApp ke customer dan supplier', 'template_chat'),
                  Divider(height: 1, color: GK.line),
                  m(Icons.precision_manufacturing_rounded, 'Aturan produksi', 'Jam kerja, kecepatan, alasan telat/reject', 'aturan_produksi'),
                  Divider(height: 1, color: GK.line),
                  m(Icons.sell_outlined, 'Kategori beban', 'Kelompok beban di Laba Rugi', 'kategori_beban'),
                  Divider(height: 1, color: GK.line),
                  m(Icons.event_repeat_rounded, 'Beban rutin', 'Sewa, listrik, internet tiap bulan', 'beban_rutin'),
                  Divider(height: 1, color: GK.line),
                  m(Icons.badge_outlined, 'Karyawan & gaji', 'Gaji tetap, harian, borongan, kasbon, slip', 'gaji'),
                  if (gk.isOwner) ...[
                    Divider(height: 1, color: GK.line),
                    m(Icons.group_rounded, 'Staf & peran', 'Akun yang boleh masuk', 'staf', owner: true),
                  ],
                ]),
              ),
            ],
            const StitchSectionHeader('Aplikasi'),
            StitchCard(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              child: Column(children: [
                m(Icons.history_rounded, 'Log aktivitas', 'Siapa mengubah apa', 'log'),
                Divider(height: 1, color: GK.line),
                m(Icons.cloud_sync_rounded, 'Backup & impor/ekspor', 'Cadangan cloud, pulihkan & Excel', 'backup'),
                if (gk.isOwner) ...[
                  Divider(height: 1, color: GK.line),
                  m(Icons.upload_file_rounded, 'Impor dari Excel Indopack', 'Saldo awal, stok, piutang, hutang', 'impor_indopack', owner: true),
                ],
                Divider(height: 1, color: GK.line),
                m(Icons.tune_rounded, 'Notifikasi & tampilan', 'Notifikasi, tema & legal', 'notif_tema'),
              ]),
            ),
            const SizedBox(height: 14),
            const StitchInfoBanner(text: 'Data tersimpan di HP dan tersinkron ke cloud otomatis.'),
          ],
        );
      });
}

// ───────────────────────── Profil usaha ─────────────────────────

class ProfilUsahaScreen extends StatefulWidget {
  const ProfilUsahaScreen({super.key});

  @override
  State<ProfilUsahaScreen> createState() => _ProfilUsahaScreenState();
}

class _ProfilUsahaScreenState extends State<ProfilUsahaScreen> {
  late final CompanyProfileEntity _p = gk.db.store.companyProfile ?? const CompanyProfileEntity();
  late final _nama = TextEditingController(text: _p.namaPerusahaan);
  late final _tagline = TextEditingController(text: _p.tagline);
  late final _alamat = TextEditingController(text: _p.alamat);
  late final _telp = TextEditingController(text: _p.telepon);
  late final _email = TextEditingController(text: _p.email);
  late final _piutang = TextEditingController(text: '${_p.thresholdPiutangHari}');
  late final _diskon = TextEditingController(text: desimal(_p.thresholdApprovalDiskonPersen));
  late final InvoiceTemplate _tpl = InvoiceTemplate.load(localDb: gk.local, profile: _p, utama: gk.rekening.utama);
  late final _tplJudul = TextEditingController(text: _tpl.invoiceTitle);
  late final _tplJalan = TextEditingController(text: _tpl.street);
  late final _tplKota = TextEditingController(text: _tpl.cityPostal);
  late List<String> _catatan = [...gk.setelan.catatan];
  late List<String> _kataTutup = [...gk.setelan.kataTutup];
  late List<OpsiSablon> _cetak = [...gk.setelan.opsiCetak];
  late List<OpsiSablon> _warna = [...gk.setelan.opsiWarna];
  late bool _pkp = _p.pkp, _ppnTermasuk = _p.ppnTermasuk;
  late final _tarif = TextEditingController(text: desimal(_p.tarifPpn));
  bool _busy = false;

  @override
  Widget build(BuildContext context) {
    if (!gk.lihatSemua) return _hanyaOwner('Profil usaha');
    return GkPage(
      title: 'Profil usaha & invoice',
      back: true,
      bottom: StickyBar(children: [GkButton('Simpan', wide: true, busy: _busy, onTap: _simpan)]),
      children: [
        // Artboard I-Profil: kartu logo. Logo tetap (sama dengan app Kotlin), jadi tanpa tombol ganti.
        GkCard(
          child: Row(children: [
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(color: GK.surface, shape: BoxShape.circle),
              clipBehavior: Clip.antiAlias,
              child: Image.asset('assets/logo_cupprint.png', fit: BoxFit.cover, semanticLabel: 'Logo Indopack Lestari'),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Logo di invoice & PDF', style: tB),
                SizedBox(height: 2),
                Text('Dipakai di login, invoice, surat jalan, dan tagihan lain.', style: tSmall),
              ]),
            ),
          ]),
        ),
        const SectionHeader('Identitas'),
        GkCard(
          child: Column(children: [
            GkField(label: 'Nama usaha', controller: _nama),
            gap10,
            GkField(label: 'Tagline', controller: _tagline),
            gap10,
            GkField(label: 'Alamat', controller: _alamat, lines: 2),
            TombolWilayah(alamat: _alamat),
            gap10,
            Two(GkField(label: 'WhatsApp / telepon', controller: _telp, keyboard: TextInputType.phone), GkField(label: 'Email', controller: _email, keyboard: TextInputType.emailAddress)),
          ]),
        ),
        const SectionHeader('Batas persetujuan Owner'),
        GkCard(
          child: Column(children: [
            Two(
              GkField(label: 'Piutang lewat (hari)', controller: _piutang, keyboard: TextInputType.number),
              GkField(label: 'Diskon di atas', controller: _diskon, suffix: '%', keyboard: TextInputType.number),
            ),
            gap10,
            const KV('Margin di bawah', '10% → selalu ACC Owner'),
            const KV('Qty di bawah MOQ barang', 'selalu ACC Owner'),
            const KV('Produksi tanpa DP', 'izin Owner per customer'),
            const KV('Lewat batas kredit customer', 'ACC Owner (batas diisi di data customer)'),
            const Note('Batas margin & MOQ tetap (keputusan owner); MOQ diatur per barang di Stok.'),
          ]),
        ),
        const SectionHeader('Pajak (PPN)'),
        GkCard(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
          child: Column(children: [
            SwitchRow(title: 'Perusahaan PKP', sub: _pkp ? 'Invoice baru dikenai PPN' : 'Mati: invoice tanpa PPN', value: _pkp, onChanged: (v) => setState(() => _pkp = v)),
            if (_pkp) ...[
              gkDivider,
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: GkField(label: 'Tarif PPN efektif', controller: _tarif, suffix: '%', keyboard: TextInputType.number),
              ),
              SwitchRow(
                title: 'Harga jual sudah termasuk PPN',
                sub: _ppnTermasuk ? 'PPN dipisah dari harga' : 'PPN ditambahkan di atas harga',
                value: _ppnTermasuk,
                onChanged: (v) => setState(() => _ppnTermasuk = v),
              ),
              const Padding(
                padding: EdgeInsets.only(bottom: 10),
                child: Note('Barang umum: 12% × DPP nilai lain 11/12 = 11% efektif. Hanya invoice baru yang kena; invoice lama tidak berubah.'),
              ),
            ],
          ]),
        ),
        const SectionHeader('HP pembukuan'),
        GkCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(
              switch (gk.db.store.companyProfile?.perangkatJurnal ?? '') {
                '' => 'Belum dipilih (otomatis HP Owner pertama yang membuka app)',
                final k => 'Kode $k${k == IndopackRepository.kodePerangkat ? ' · HP ini' : ''}',
              },
              style: tB,
            ),
            const SizedBox(height: 2),
            Text('Hanya HP ini yang membuat jurnal otomatis (seperti satu server Odoo), supaya dua HP Owner tidak mencatat dobel. Pindahkan bila HP Owner ganti.', style: tSmall),
            if ((gk.db.store.companyProfile?.perangkatJurnal ?? '') != IndopackRepository.kodePerangkat) ...[
              gap10,
              GkButton('Jadikan HP ini', kind: BtnKind.outline, small: true, onTap: () async {
                await gk.act(context, (r) async {
                  await r.jadikanHpPembukuan();
                  return true;
                }, done: 'HP ini jadi HP pembukuan');
                if (mounted) setState(() {});
              }),
            ],
          ]),
        ),
        const SectionHeader('Kop invoice PDF'),
        GkCard(
          child: Column(children: [
            GkField(label: 'Judul dokumen', controller: _tplJudul),
            gap10,
            GkField(label: 'Alamat baris 1', controller: _tplJalan),
            gap10,
            GkField(label: 'Alamat baris 2 (kota, kode pos)', controller: _tplKota),
            const Note('Nama usaha dari Identitas, rekening dari Rekening Utama, catatan dari Catatan bawaan.'),
          ]),
        ),
        SectionHeader('Catatan bawaan invoice', action: 'Tambah', onAction: () => _isiTeks(context, 'Catatan baru', (v) => setState(() => _catatan = [..._catatan, v]))),
        GkList(children: [
          for (final (i, c) in _catatan.indexed)
            GkTile(
              title: c,
              trailing: GkIconButton(icon: Icons.close_rounded, label: 'Hapus', onTap: () => setState(() => _catatan = [..._catatan]..removeAt(i))),
            ),
          if (_catatan.isEmpty) const GkTile(title: 'Belum ada catatan'),
        ]),
        SectionHeader('Kata kunci barang tutup', action: 'Tambah', onAction: () => _isiTeks(context, 'Kata kunci baru', (v) => setState(() => _kataTutup = [..._kataTutup, v.trim().toLowerCase()]))),
        GkList(children: [
          for (final (i, k) in _kataTutup.indexed)
            GkTile(
              title: k,
              trailing: GkIconButton(icon: Icons.close_rounded, label: 'Hapus', onTap: () => setState(() => _kataTutup = [..._kataTutup]..removeAt(i))),
            ),
        ]),
        const Note('Impor Excel memberi kategori TUTUP bila kode atau nama barang berisi kata ini.'),
        gap10,
        GkButton('Kategorikan ulang barang', icon: Icons.category_outlined, kind: BtnKind.outline, wide: true, onTap: () async {
          final n = await gk.act(context, (r) => r.kategorikanUlangTutup(_kataTutup));
          if (n != null && context.mounted) toast(context, n == 0 ? 'Tidak ada barang yang perlu dipindah' : '$n barang dipindah ke kategori TUTUP');
        }),
        const SectionHeader('Pilihan cetak'),
        GkCard(
          child: Column(children: [
            for (final (i, o) in _cetak.indexed)
              SwitchRow(title: o.nama, value: o.aktif, onChanged: (v) => setState(() => _cetak = [..._cetak]..[i] = OpsiSablon(o.nama, aktif: v, hex: o.hex))),
          ]),
        ),
        SectionHeader('Warna sablon', action: 'Warna', onAction: () => _isiTeks(context, 'Warna baru', (v) => setState(() => _warna = [..._warna, OpsiSablon(v)]))),
        GkCard(
          child: Wrap(spacing: 6, runSpacing: 6, children: [
            for (final (i, o) in _warna.indexed) ChoiceTag(o.nama, selected: o.aktif, onTap: () => setState(() => _warna = [..._warna]..[i] = OpsiSablon(o.nama, aktif: !o.aktif, hex: o.hex))),
          ]),
        ),
        const SectionHeader('Nomor dokumen'),
        const GkCard(
          child: Column(children: [
            KV('Invoice', 'IN/IPL/{MM}/{YY}/{0000}'),
            KV('Purchase order', 'PO/IPL/{YYMM}/{000}'),
            Note('Nomor diambil berurutan dari server; offline diberi akhiran kode HP.'),
          ]),
        ),
      ],
    );
  }

  Future<void> _isiTeks(BuildContext context, String judul, ValueChanged<String> on) {
    final c = TextEditingController();
    return showGkSheet<void>(
      context,
      title: judul,
      builder: (context) => Column(children: [
        GkField(label: judul, controller: c, white: true, autofocus: true),
        const SizedBox(height: 16),
        GkButton('Tambah', wide: true, onTap: () {
          if (c.text.trim().isNotEmpty) on(c.text.trim());
          Navigator.pop(context);
        }),
      ]),
    );
  }

  Future<void> _simpan() async {
    setState(() => _busy = true);
    final ok = await gk.act(context, (r) async {
      await r.saveCompanyProfile(_p.copyWith(
        namaPerusahaan: _nama.text.trim(),
        tagline: _tagline.text.trim(),
        alamat: _alamat.text.trim(),
        telepon: _telp.text.trim(),
        email: _email.text.trim(),
        thresholdPiutangHari: parseAngka(_piutang.text),
        thresholdApprovalDiskonPersen: double.tryParse(_diskon.text.replaceAll(',', '.')) ?? _p.thresholdApprovalDiskonPersen,
        pkp: _pkp,
        perangkatJurnal: gk.db.store.companyProfile?.perangkatJurnal ?? _p.perangkatJurnal,
        tarifPpn: (double.tryParse(_tarif.text.replaceAll(',', '.')) ?? _p.tarifPpn).clamp(0.0, 100.0),
        ppnTermasuk: _ppnTermasuk,
        updatedAt: DateTime.now().millisecondsSinceEpoch,
      ));
      await gk.setelan.simpanCatatan(_catatan);
      if (_kataTutup.isNotEmpty) await gk.setelan.simpanKataTutup(_kataTutup);
      await InvoiceTemplate.save(
        gk.local,
        InvoiceTemplate(
          companyName: _nama.text.trim(),
          invoiceTitle: _tplJudul.text,
          street: _tplJalan.text,
          cityPostal: _tplKota.text,
          bankName: _tpl.bankName,
          accountHolder: _tpl.accountHolder,
          accountNumber: _tpl.accountNumber,
          notes: _catatan.join('\n'),
        ),
      );
      await gk.setelan.simpanCetak(_cetak);
      await gk.setelan.simpanWarna(_warna);
      return true;
    }, done: 'Profil disimpan');
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok == true) Navigator.pop(context);
  }
}

// ───────────────────────── Rekening ─────────────────────────

class RekeningScreen extends StatelessWidget {
  const RekeningScreen({super.key});

  @override
  Widget build(BuildContext context) {
    if (!gk.lihatSemua) return _hanyaOwner('Rekening');
    return Live(builder: (context) {
      final all = gk.rekening.all;
      return GkPage(
        title: 'Rekening',
        subtitle: 'Satu rekening Utama tampil di invoice',
        back: true,
        bottom: StitchBottomCta(label: 'Tambah rekening', icon: Icons.add_rounded, onTap: () => _form(context, null)),
        children: [
          for (final r in all) ...[
            StitchCard(
              onTap: () => _form(context, r),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  IconBox(r.tunai ? Icons.payments_rounded : Icons.account_balance_rounded, soft: r.aktif ? Soft.sky : Soft.gray, size: 36),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(r.nama, style: tB),
                      if (r.nomorRekening.isNotEmpty || r.atasNama.isNotEmpty || !r.aktif)
                        Text([if (r.nomorRekening.isNotEmpty) r.nomorRekening, if (r.atasNama.isNotEmpty) 'a.n. ${r.atasNama}', if (!r.aktif) 'nonaktif'].join(' · '), style: tSmall),
                    ]),
                  ),
                  if (r.utama) const Pill('Utama', soft: Soft.sky, icon: Icons.star_rounded),
                ]),
                if (!r.utama && r.aktif && !r.tunai) ...[
                  const SizedBox(height: 10),
                  GkButton('Jadikan Utama', kind: BtnKind.tonal, small: true, onTap: () => _simpan(context, [for (final x in all) x.copyWith(utama: x.id == r.id)])),
                ],
              ]),
            ),
            const SizedBox(height: 10),
          ],
          const StitchInfoBanner(text: 'Rekening Utama otomatis jadi tujuan bayar di invoice baru dan pesan WA.'),
        ],
      );
    });
  }

  static Future<void> _simpan(BuildContext context, List<PaymentMethod> l) async {
    await gk.act(context, (_) async {
      await gk.rekening.save(l);
      return true;
    }, done: 'Rekening disimpan');
  }

  static Future<void> _form(BuildContext context, PaymentMethod? lama) {
    final nama = TextEditingController(text: lama?.nama), no = TextEditingController(text: lama?.nomorRekening), an = TextEditingController(text: lama?.atasNama);
    var jenis = lama?.jenis ?? 'BANK';
    var tipe = lama?.tipe ?? 'SEMUA';
    var aktif = lama?.aktif ?? true;
    return showGkSheet<void>(
      context,
      title: lama == null ? 'Rekening baru' : 'Ubah rekening',
      builder: (context) => StatefulBuilder(builder: (context, set) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            GkField(label: 'Nama (mis. BCA Utama, Kas Tunai)', controller: nama, white: true, autofocus: lama == null),
            gap10,
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final (v, l) in const [('BANK', 'Bank'), ('TUNAI', 'Tunai'), ('EWALLET', 'E-wallet'), ('QRIS', 'QRIS')]) ChoiceTag(l, selected: jenis == v, onTap: () => set(() => jenis = v)),
            ]),
            if (jenis != 'TUNAI') ...[
              gap10,
              Two(GkField(label: 'Nomor', controller: no, white: true, keyboard: TextInputType.number), GkField(label: 'Atas nama', controller: an, white: true)),
            ],
            Padding(padding: EdgeInsets.fromLTRB(4, 14, 4, 6), child: Text('Dipakai untuk', style: TextStyle(fontSize: 12, color: GK.muted, fontWeight: FontWeight.w600))),
            Wrap(spacing: 6, children: [for (final (v, l) in const [('SEMUA', 'Masuk & keluar'), ('MASUK', 'Terima saja'), ('KELUAR', 'Bayar saja')]) ChoiceTag(l, selected: tipe == v, onTap: () => set(() => tipe = v))]),
            gap10,
            SwitchRow(title: 'Aktif', value: aktif, onChanged: (v) => set(() => aktif = v)),
            const SizedBox(height: 16),
            GkButton('Simpan', wide: true, onTap: () async {
              if (nama.text.trim().isEmpty) return toast(context, 'Isi nama rekening.');
              final all = gk.rekening.all;
              final baru = (lama ?? PaymentMethod(id: 'PM-${DateTime.now().millisecondsSinceEpoch}', nama: '')).copyWith(
                nama: nama.text.trim(),
                jenis: jenis,
                tipe: tipe,
                nomorRekening: jenis == 'TUNAI' ? '' : no.text.trim(),
                atasNama: jenis == 'TUNAI' ? '' : an.text.trim(),
                aktif: aktif,
                utama: (lama?.utama ?? false) && aktif,
              );
              await _simpan(context, lama == null ? [...all, baru] : [for (final x in all) x.id == lama.id ? baru : x]);
              if (context.mounted) Navigator.pop(context);
            }),
          ])),
    );
  }
}

// ───────────────────────── Aturan produksi ─────────────────────────

class AturanProduksiScreen extends StatefulWidget {
  const AturanProduksiScreen({super.key});

  @override
  State<AturanProduksiScreen> createState() => _AturanProduksiScreenState();
}

class _AturanProduksiScreenState extends State<AturanProduksiScreen> {
  late final CompanyProfileEntity _p = gk.db.store.companyProfile ?? const CompanyProfileEntity();
  late final double _jam = _p.jamKerjaPerHari;
  late double _baru = _p.jamScreenBaru, _ada = _p.jamScreenAda;
  // "09:00-17:00;12:00-13:00": jam kerja + istirahat (owner 2026-10-28).
  late final List<String> _jk = () {
    final b = _p.jamKerjaHarian.split(';');
    final k = b.first.split('-'), i = (b.length > 1 ? b[1] : '').split('-');
    return [k.first, k.length > 1 ? k[1] : '17:00', i.first.isEmpty ? '12:00' : i.first, i.length > 1 ? i[1] : '13:00'];
  }();
  String get _jamKerjaHarian => '${_jk[0]}-${_jk[1]};${_jk[2]}-${_jk[3]}';

  Future<void> _pilihJam(int idx) async {
    final p = _jk[idx].split(':');
    final t = await showTimePicker(context: context, initialTime: TimeOfDay(hour: int.tryParse(p[0]) ?? 9, minute: int.tryParse(p.length > 1 ? p[1] : '0') ?? 0));
    if (t == null) return;
    setState(() => _jk[idx] = '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}');
  }
  late int _cup = _p.pcsPerJamCup, _bowl = _p.pcsPerJamBowl;
  late int _hariKirim = _p.hariKirim;
  late int _efisiensi = _p.efisiensiPersen;
  late List<String> _telat = daftarAlasan(_p.alasanTelat, ALASAN_TELAT_BAWAAN);
  late List<String> _reject = daftarAlasan(_p.alasanReject, ALASAN_REJECT_BAWAAN);
  bool _busy = false;

  @override
  Widget build(BuildContext context) {
    if (!gk.lihatSemua) return _hanyaOwner('Kapasitas & Lead Time');
    final mesins = Mesin.baca(gk.db.store.companyProfile?.daftarMesin);
    final aktifMesins = mesins.where((m) => m.aktif).toList();
    final jkInfo = JadwalAturan.bacaJamKerja(_jamKerjaHarian);
    final jamHari = (jkInfo?.kapasitas ?? _jam) > 0 ? (jkInfo?.kapasitas ?? _jam) : 7.0;
    final perJamTotal = aktifMesins.isEmpty ? _cup : aktifMesins.fold(0, (a, m) => a + m.pcsPerJam);
    final kapasitasHarian = (perJamTotal * jamHari * (_efisiensi / 100)).round();

    Widget daftar(String judul, List<String> l, ValueChanged<List<String>> on) => Column(children: [
          SectionHeader(judul, action: 'Alasan', onAction: () => _tambah(context, (v) => on([...l, v]))),
          GkList(children: [
            for (final (i, a) in l.indexed) GkTile(title: a, trailing: GkIconButton(icon: Icons.close_rounded, label: 'Hapus', onTap: () => on([...l]..removeAt(i)))),
          ]),
        ]);

    return Scaffold(
      backgroundColor: GK.ground,
      body: SafeArea(
        child: Column(
          children: [
            StitchSubPageHeader(
              title: 'Kapasitas Mesin & Lead Time',
              subtitle: '${mesins.isEmpty ? 'Default 1' : mesins.length} Mesin Rotary & Aturan Janji Kirim',
              cta: StitchHeaderCtaPill(
                label: '+ Mesin',
                onTap: () => _ubahMesin(),
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
                children: [
                  Container(
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [Color(0xFF111827), Color(0xFF1E293B)],
                      ),
                      borderRadius: BorderRadius.circular(22),
                      boxShadow: const [BoxShadow(color: Color(0x28111827), blurRadius: 16, offset: Offset(0, 8))],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(
                                color: StitchTokens.success.withValues(alpha: 0.2),
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(color: StitchTokens.success.withValues(alpha: 0.4)),
                              ),
                              child: Text(
                                '• ${mesins.isEmpty ? 1 : mesins.length} Mesin Terdaftar',
                                style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: StitchTokens.successLight),
                              ),
                            ),
                            Text(
                              'Efisiensi $_efisiensi% · Owner',
                              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Color(0xFFCBD5E1)),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Text(
                          '${angka(kapasitasHarian)} pcs/hari',
                          style: const TextStyle(fontSize: 25, fontWeight: FontWeight.w800, color: Colors.white),
                        ),
                        const SizedBox(height: 14),
                        Container(height: 1, color: Colors.white.withValues(alpha: 0.12)),
                        const SizedBox(height: 12),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'Screening Baru: ${desimal(_baru)} Jam',
                              style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: Color(0xFFE2E8F0)),
                            ),
                            Text(
                              'Buffer Kirim: $_hariKirim Hari',
                              style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: Color(0xFFE2E8F0)),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  if (mesins.isEmpty)
                    _StitchMesinKapasitasCard(
                      nama: 'Mesin Standar Pabrik',
                      pcsPerJam: _cup,
                      warna: 1,
                      aktif: true,
                      onTap: () => _ubahMesin(),
                    )
                  else
                    for (final m in mesins) ...[
                      _StitchMesinKapasitasCard(
                        nama: m.nama,
                        pcsPerJam: m.pcsPerJam,
                        warna: m.warna,
                        aktif: m.aktif,
                        onTap: () => _ubahMesin(m),
                      ),
                      const SizedBox(height: 10),
                    ],
                  const Note('Dengan 2 mesin atau lebih, tugas dibagi otomatis ke mesin yang paling cepat selesai. Pesanan 2 warna di mesin 1 warna dicetak 2 kali.'),
                  const SectionHeader('Jam kerja & Libur'),
                  GkCard(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      for (final (i, label) in const [(0, 'Mulai kerja'), (1, 'Selesai kerja'), (2, 'Istirahat mulai'), (3, 'Istirahat selesai')])
                        GkTile(title: label, trailing: Text(_jk[i], style: tB), onTap: () => _pilihJam(i)),
                      gap10,
                      Note(switch (jkInfo) {
                        final jk? when jk.kapasitas > 0 => '${desimal(jk.kapasitas)} jam kerja per hari = ${jk.kapasitas.floor()} slot 1 jam. Lembur, buka, atau libur per tanggal diatur dari Produksi → Atur jam.',
                        _ => 'Jam kerja tidak valid: selesai harus setelah mulai, istirahat di dalam jam kerja.',
                      }),
                      gap10,
                      GkButton('Ambil libur nasional', kind: BtnKind.outline, icon: Icons.event_busy_rounded, wide: true, onTap: _ambilLibur),
                    ]),
                  ),
                  const SectionHeader('Screening & Pengiriman'),
                  GkCard(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      GkCounter(label: 'Logo baru (bikin screen)', value: _baru.round(), min: 0, max: 12, onChanged: (v) => setState(() => _baru = v.toDouble()), format: (v) => '$v jam'),
                      gap10,
                      GkCounter(label: 'Screen sudah ada', value: _ada.round(), min: 0, max: 12, onChanged: (v) => setState(() => _ada = v.toDouble()), format: (v) => '$v jam'),
                      gap10,
                      GkCounter(label: 'Hari kirim ekspedisi', value: _hariKirim, min: 0, max: 14, onChanged: (v) => setState(() => _hariKirim = v), format: (v) => '$v hari kerja'),
                    ]),
                  ),
                  const SectionHeader('Kecepatan cetak'),
                  GkCard(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      GkCounter(label: 'Cup (PP Inject, PET)', value: _cup, min: 50, step: 50, onChanged: (v) => setState(() => _cup = v), format: (v) => '${angka(v)} / jam'),
                      gap10,
                      GkCounter(label: 'Paper bowl', value: _bowl, min: 50, step: 50, onChanged: (v) => setState(() => _bowl = v), format: (v) => '${angka(v)} / jam'),
                      gap10,
                      GkCounter(label: 'Efisiensi cetak (jeda, ganti tinta, dll.)', value: _efisiensi, min: 30, max: 150, step: 5, onChanged: (v) => setState(() => _efisiensi = v), format: (v) => '$v%'),
                      gap10,
                      Note('Jam tugas = screening + qty × jumlah warna ÷ kecepatan. Contoh: logo baru 1 warna, cup 5.000 → ${desimal(_baru)} + ${desimal(5000 / _cup)} = ${desimal(_baru + 5000 / _cup)} jam.'),
                      ...() {
                        final k = gk.repo.kecepatanAktual(gk.repo.aturanJadwal(_p));
                        Widget saran(String jenis, int? v, int n, ValueChanged<int> pakai) => v == null
                            ? const SizedBox.shrink()
                            : Padding(
                                padding: const EdgeInsets.only(top: 10),
                                child: Row(children: [
                                  Expanded(child: Text('$jenis aktual ±${angka(v)} / jam (dari $n tugas terakhir)', style: tSmall)),
                                  GkButton('Pakai', kind: BtnKind.tonal, small: true, onTap: () => setState(() => pakai(((v / 50).round() * 50).clamp(50, 1 << 20).toInt()))),
                                ]),
                              );
                        return [
                          saran('Cup', k.cup, k.nCup, (v) => _cup = v),
                          saran('Bowl', k.bowl, k.nBowl, (v) => _bowl = v),
                          if (k.cup == null && k.bowl == null)
                            Padding(padding: EdgeInsets.only(top: 10), child: Text('Kecepatan aktual muncul setelah operator menekan Mulai dan Selesai di tugas.', style: tSmall)),
                        ];
                      }(),
                    ]),
                  ),
                  daftar('Alasan telat', _telat, (l) => setState(() => _telat = l)),
                  daftar('Alasan reject', _reject, (l) => setState(() => _reject = l)),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
              decoration: const BoxDecoration(
                color: StitchTokens.surface,
                border: Border(top: BorderSide(color: StitchTokens.border)),
                boxShadow: [BoxShadow(color: Color(0x1418181B), blurRadius: 16, offset: Offset(0, -4))],
              ),
              child: SafeArea(
                top: false,
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: GK.red,
                    foregroundColor: Colors.white,
                    minimumSize: const Size(double.infinity, 46),
                    shape: const StadiumBorder(),
                    textStyle: TextStyle(fontFamily: GK.font, fontSize: 13.5, fontWeight: FontWeight.w700),
                  ),
                  onPressed: _busy ? null : _simpan,
                  child: const Text('Simpan Kapasitas & Lead Time'),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _tambah(BuildContext context, ValueChanged<String> on) {
    final c = TextEditingController();
    return showGkSheet<void>(
      context,
      title: 'Alasan baru',
      builder: (context) => Column(children: [
        GkField(label: 'Alasan', controller: c, white: true, autofocus: true),
        const SizedBox(height: 16),
        GkButton('Tambah', wide: true, onTap: () {
          if (c.text.trim().isNotEmpty) on(c.text.trim());
          Navigator.pop(context);
        }),
      ]),
    );
  }

  Future<void> _ubahMesin([Mesin? lama]) async {
    final nama = TextEditingController(text: lama?.nama ?? 'Mesin ${Mesin.baca(gk.db.store.companyProfile?.daftarMesin).length + 1}');
    var warna = lama?.warna ?? 1, pcs = lama?.pcsPerJam ?? _cup;
    var aktif = lama?.aktif ?? true;
    final ok = await showGkSheet<bool>(
      context,
      title: lama == null ? 'Mesin baru' : 'Ubah mesin',
      builder: (ctx) => StatefulBuilder(builder: (ctx, set) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            GkField(label: 'Nama mesin', controller: nama, white: true),
            gap10,
            Text('Warna sekali jalan', style: TextStyle(fontSize: 12, color: GK.muted, fontWeight: FontWeight.w600)),
            const SizedBox(height: 6),
            Wrap(spacing: 6, children: [for (final w in [1, 2, 3, 4]) ChoiceTag('$w warna', selected: warna == w, onTap: () => set(() => warna = w))]),
            gap10,
            GkCounter(label: 'Cup per jam', value: pcs, min: 50, step: 50, white: true, format: (v) => '${angka(v)} / jam', onChanged: (v) => set(() => pcs = v)),
            SwitchRow(title: 'Aktif', value: aktif, onChanged: (v) => set(() => aktif = v)),
            const SizedBox(height: 16),
            GkButton('Simpan', wide: true, onTap: () => Navigator.pop(ctx, true)),
          ])),
    );
    if (ok != true || !mounted) return;
    final daftar = Mesin.baca(gk.db.store.companyProfile?.daftarMesin);
    final m = Mesin(lama?.id ?? 'M${DateTime.now().millisecondsSinceEpoch}', nama.text.trim().isEmpty ? 'Mesin' : nama.text.trim(), warna: warna, pcsPerJam: pcs, aktif: aktif);
    await gk.act(context, (r) => r.simpanMesin([for (final x in daftar) x.id == m.id ? m : x, if (lama == null) m]), done: 'Mesin disimpan');
    if (mounted) setState(() {});
  }

  /// Libur nasional + cuti bersama tahun ini & depan dari kalender Google Indonesia → 0 jam kerja di jadwal.
  Future<void> _ambilLibur() async {
    final n = await gk.act<int>(context, (r) async {
      final res = await http
          .get(Uri.parse('https://calendar.google.com/calendar/ical/id.indonesian%23holiday%40group.v.calendar.google.com/public/basic.ics'))
          .timeout(const Duration(seconds: 15));
      if (res.statusCode != 200) throw StateError('Kalender libur tidak bisa diambil (${res.statusCode}). Coba lagi saat ada internet.');
      final th = DateTime.now().year;
      final libur = JadwalProduksi.bacaLiburIcs(utf8.decode(res.bodyBytes)).where((x) => x.$1.year == th || x.$1.year == th + 1).toList();
      return r.terapkanLiburNasional(libur);
    });
    if (n != null && mounted) toast(context, n == 0 ? 'Libur nasional sudah ada di jadwal' : '$n hari libur nasional & cuti bersama masuk jadwal');
  }

  Future<void> _simpan() async {
    setState(() => _busy = true);
    final ok = await gk.act(context, (r) async {
      await r.simpanAturanProduksi(
        jamKerjaPerHari: _jam,
        jamKerjaHarian: _jamKerjaHarian,
        jamScreenBaru: _baru,
        jamScreenAda: _ada,
        pcsPerJamCup: _cup,
        pcsPerJamBowl: _bowl,
        hariKirim: _hariKirim,
        efisiensiPersen: _efisiensi,
        alasanTelat: _telat,
        alasanReject: _reject,
      );
      return true;
    }, done: 'Aturan disimpan');
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok == true) Navigator.pop(context);
  }
}

class _StitchMesinKapasitasCard extends StatelessWidget {
  const _StitchMesinKapasitasCard({
    required this.nama,
    required this.pcsPerJam,
    required this.warna,
    required this.aktif,
    required this.onTap,
  });

  final String nama;
  final int pcsPerJam;
  final int warna;
  final bool aktif;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: GK.surface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: GK.line),
          boxShadow: const [BoxShadow(color: Color(0x0A18181B), blurRadius: 10, offset: Offset(0, 3))],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    nama,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontFamily: GK.font, fontSize: 14.5, fontWeight: FontWeight.w700, color: GK.ink),
                  ),
                ),
                const SizedBox(width: 8),
                Pill(aktif ? 'Aktif' : 'Maintenance', soft: aktif ? Soft.ok : Soft.amber),
              ],
            ),
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: StitchTokens.infoContainer,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                '${angka(pcsPerJam)} pcs/jam · $warna Warna',
                style: TextStyle(fontFamily: GK.font, fontSize: 11, fontWeight: FontWeight.w700, color: StitchTokens.info),
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                for (var i = 0; i < 6; i++) ...[
                  if (i > 0) const SizedBox(width: 6),
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: aktif && i < 5 ? GK.red : (aktif ? StitchTokens.surfaceSubtle : StitchTokens.surfaceSubtle),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: aktif && i < 5 ? GK.red : GK.line),
                      ),
                      child: Text(
                        const ['Sen', 'Sel', 'Rab', 'Kam', 'Jum', 'Sab'][i],
                        style: TextStyle(
                          fontFamily: GK.font,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          color: aktif && i < 5 ? Colors.white : GK.muted,
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// ───────────────────────── Staf ─────────────────────────

class StafScreen extends StatefulWidget {
  const StafScreen({super.key});

  @override
  State<StafScreen> createState() => _StafScreenState();
}

class _StafScreenState extends State<StafScreen> {
  Future<List<(String, UserRole)>> _muat() async {
    await FirebaseAuthManager.muatStaf();
    try {
      final q = await FirebaseFirestore.instance.collection('users').get();
      final ada = {for (final d in q.docs) d.id: UserRole.fromString(d.data()['role'] as String?)};
      for (final e in FirebaseAuthManager.stafTambahan.entries) {
        ada.putIfAbsent(e.key, () => UserRole.fromString(e.value == 'OPERATOR' ? 'OPERATOR' : 'SUPER_ADMIN'));
      }
      return [for (final e in ada.entries) (e.key, e.value)]..sort((a, b) => a.$1.compareTo(b.$1));
    } catch (_) {
      return [for (final e in FirebaseAuthManager.stafTambahan.entries) (e.key, e.value == 'OPERATOR' ? UserRole.OPERATOR : UserRole.SUPER_ADMIN)];
    }
  }

  Future<void> _tambah() async {
    final email = TextEditingController();
    final nama = TextEditingController();
    final tarif = TextEditingController(text: '50');
    var peran = 'OPERATOR';
    final ok = await showGkSheet<bool>(
      context,
      title: 'Tambah staf',
      builder: (ctx) => StatefulBuilder(builder: (ctx, set) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            GkField(label: 'Email staf', controller: email, keyboard: TextInputType.emailAddress, white: true, autofocus: true),
            gap10,
            SegmentedTabs<String>(items: const [('OPERATOR', 'Operator'), ('ADMIN', 'Admin')], value: peran, onChanged: (v) => set(() => peran = v)),
            if (peran == 'OPERATOR') ...[
              gap10,
              Two(
                GkField(label: 'Nama operator', controller: nama, white: true),
                GkField(label: 'Upah per pcs', controller: tarif, white: true, prefix: 'Rp ', keyboard: TextInputType.number),
              ),
              Text('Sekaligus didaftarkan di menu Gaji (borongan per pcs lolos QC).', style: tSmall),
            ],
            gap10,
            Text('Akun login dibuat otomatis dan staf menerima email untuk mengatur password sendiri. Operator hanya melihat jadwal & tugas, tanpa harga dan uang.', style: tSmall),
            const SizedBox(height: 16),
            GkButton('Tambah & kirim email', icon: Icons.person_add_alt_1_rounded, wide: true, onTap: () {
              final e = email.text.trim().toLowerCase();
              if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(e)) {
                toast(ctx, 'Email tidak valid');
                return;
              }
              Navigator.pop(ctx, true);
            }),
          ])),
    );
    if (ok != true || !mounted) return;
    final e = email.text.trim().toLowerCase();
    final baru = await gk.act<bool>(context, (r) async {
      await FirebaseAuthManager.simpanStaf({...FirebaseAuthManager.stafTambahan, e: peran});
      if (peran == 'OPERATOR' && nama.text.trim().isNotEmpty && r.karyawanUntukEmail(e) == null) {
        await r.simpanKaryawan(KaryawanEntity(
          id: 'KRY-${DateTime.now().millisecondsSinceEpoch}',
          nama: nama.text.trim(),
          skema: 'BORONGAN',
          tarifPcs: parseAngka(tarif.text).toDouble(),
          email: e,
          createdAt: DateTime.now().millisecondsSinceEpoch,
        ));
      }
      return FirebaseAuthManager.buatAkunStaf(e);
    });
    if (baru != null && mounted) {
      toast(context, baru ? 'Akun $e dibuat. Email atur password sudah dikirim.' : '$e sudah punya akun. Email atur password dikirim ulang.');
      setState(() {});
    }
  }

  Future<void> _hapus(String email) async {
    final ya = await confirmDialog(context, title: 'Cabut akses $email?', message: 'Staf ini tidak bisa lagi membuka data Indopack.', yes: 'Cabut', danger: true);
    if (!ya || !mounted) return;
    final ok = await gk.act<bool>(context, (r) async {
      await FirebaseAuthManager.simpanStaf({...FirebaseAuthManager.stafTambahan}..remove(email));
      return true;
    }, done: 'Akses $email dicabut');
    if (ok == true && mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    if (!gk.isOwner) return _hanyaOwner('Staf & peran');
    final ya = Icon(Icons.check_circle_rounded, color: GK.ok, size: 18), tidak = Icon(Icons.remove_rounded, color: GK.hint, size: 18);
    final lihat = Icon(Icons.visibility_outlined, color: GK.muted, size: 18);
    final hak = [
      ('Invoice & bayar', ya, ya, tidak),
      ('Lihat margin invoice', ya, ya, tidak),
      ('Laporan keuangan', ya, tidak, tidak),
      ('Jadwal produksi', ya, ya, lihat),
      ('Mulai / selesai tugas', ya, ya, ya),
      ('Persetujuan, kunci periode', ya, tidak, tidak),
      ('Pengaturan usaha', ya, tidak, tidak),
    ];
    return LiveFuture<List<(String, UserRole)>>(
      load: _muat,
      builder: (context, users) {
        final displayUsers = users.isNotEmpty
            ? users
            : [if (gk.email.isNotEmpty) (gk.email, UserRole.SUPER_ADMIN)];
        List<String> chipsFor(UserRole role, bool isOwnerEmail) {
          if (isOwnerEmail) {
            return const ['Zona A–C', 'Akses Penuh', 'Kunci Periode & PIN'];
          }
          if (role == UserRole.OPERATOR) {
            return const ['Zona A · 3 Tab', 'Bebas Nominal Rp', 'Blind QC'];
          }
          return const ['Zona B', 'Penjualan & Kas', 'Asisten AI'];
        }

        return GkPage(
          title: 'Manajemen Staf & Hak Akses',
          subtitle: '${displayUsers.length} Akun RBAC · Proteksi Owner',
          back: true,
          actions: [
            StitchHeaderCtaPill(
              label: '+ Staf Baru',
              onTap: _tambah,
            ),
          ],
          children: [
            const StitchInfoBanner(
              icon: Icons.verified_user_outlined,
              bgColor: StitchTokens.infoContainer,
              borderColor: Color(0xFFBFDBFE),
              textColor: Color(0xFF1E40AF),
              text: 'Akun dengan peran Owner tidak dapat dinonaktifkan oleh Owner lain untuk mencegah terkuncinya sistem.',
            ),
            const SizedBox(height: 12),
            if (users.isEmpty)
              const Padding(
                padding: EdgeInsets.only(bottom: 10),
                child: StitchInfoBanner(text: 'Mode lokal / offline: daftar akun staf lain dimuat saat tersambung ke cloud.'),
              ),
            for (final (email, role) in displayUsers) ...[
              StitchCard(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Monogram(email, tone: FirebaseAuthManager.isOwner(email) ? Tone.red : toneFor(email), small: true),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(email, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontFamily: GK.font, fontSize: 13.5, fontWeight: FontWeight.w800, color: GK.ink)),
                              Text(
                                email == gk.email ? 'Owner / Akun Aktif Ini' : (FirebaseAuthManager.stafTambahan.containsKey(email) ? 'Ditambah dari app' : role.displayName),
                                style: tSmall,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 6),
                        Pill(
                          FirebaseAuthManager.isOwner(email) ? 'Owner' : role.displayName,
                          soft: FirebaseAuthManager.isOwner(email) ? Soft.red : Soft.sky,
                        ),
                        if (!FirebaseAuthManager.isOwner(email) && FirebaseAuthManager.stafTambahan.containsKey(email)) ...[
                          const SizedBox(width: 4),
                          GkIconButton(icon: Icons.person_remove_outlined, label: 'Cabut akses', onTap: () => _hapus(email)),
                        ],
                      ],
                    ),
                    const SizedBox(height: 10),
                    Divider(height: 1, color: GK.line),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final c in chipsFor(role, FirebaseAuthManager.isOwner(email)))
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                            decoration: BoxDecoration(
                              color: GK.segBg,
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(color: GK.line),
                            ),
                            child: Text(c, style: TextStyle(fontFamily: GK.font, fontSize: 11, fontWeight: FontWeight.w600, color: GK.ink)),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
            ],
            StitchCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Backup & Pemulihan Data VPS', style: TextStyle(fontFamily: GK.font, fontSize: 14, fontWeight: FontWeight.w800, color: GK.ink)),
                  const SizedBox(height: 3),
                  Text('Cadangan otomatis harian & pemulihan Owner', style: tSmall),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: GkButton('Kelola Backup', kind: BtnKind.outline, small: true, onTap: () => bukaRute(context, 'backup')),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: GkButton('Restore (Owner)', kind: BtnKind.tonal, small: true, onTap: () => bukaRute(context, 'backup')),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const StitchSectionHeader('Hak tiap peran'),
            StitchCard(
              child: Column(children: [
                Row(children: [
                  Expanded(child: Text('Fitur', style: tSmall)),
                  SizedBox(width: 56, child: Text('Owner', style: tSmall, textAlign: TextAlign.center)),
                  SizedBox(width: 56, child: Text('Admin', style: tSmall, textAlign: TextAlign.center)),
                  SizedBox(width: 64, child: Text('Operator', style: tSmall, textAlign: TextAlign.center)),
                ]),
                const Divider(),
                for (final (f, o, a, op) in hak)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 5),
                    child: Row(children: [
                      Expanded(child: Text(f, style: TextStyle(fontFamily: GK.font, fontSize: 13))),
                      SizedBox(width: 56, child: Center(child: o)),
                      SizedBox(width: 56, child: Center(child: a)),
                      SizedBox(width: 64, child: Center(child: op)),
                    ]),
                  ),
              ]),
            ),
            const SizedBox(height: 10),
            const StitchInfoBanner(text: 'Staf yang ditambah langsung bisa login setelah atur password via email. Untuk gaji borongan, daftarkan juga di menu Gaji.'),
          ],
        );
      },
    );
  }
}

// ───────────────────────── Log aktivitas ─────────────────────────

class LogScreen extends StatefulWidget {
  const LogScreen({super.key});

  @override
  State<LogScreen> createState() => _LogScreenState();
}

class _LogScreenState extends State<LogScreen> {
  String _f = 'Semua';
  String _orang = 'Semua';
  String _q = '';

  @override
  Widget build(BuildContext context) => Live(builder: (context) {
        final semua = gk.db.activityLogs.toList()..sort((a, b) => b.timestamp.compareTo(a.timestamp));
        final tipe = ['Semua', ...{for (final l in semua) l.tipe}];
        final orang = ['Semua', ...{for (final l in semua) pelakuPendek(l.pelaku)}];
        final q = _q.toLowerCase();
        final list = semua
            .where((l) => _f == 'Semua' || l.tipe == _f)
            .where((l) => _orang == 'Semua' || pelakuPendek(l.pelaku) == _orang)
            .where((l) => q.isEmpty || '${l.judul} ${l.deskripsi} ${l.perubahan ?? ''}'.toLowerCase().contains(q))
            .take(200)
            .toList();
        final perHari = <String, List<ActivityLogEntity>>{};
        for (final l in list) {
          perHari.putIfAbsent(isoTgl(DateTime.fromMillisecondsSinceEpoch(l.timestamp)), () => []).add(l);
        }
        final hari = isoTgl(DateTime.now());
        return GkPage(
          title: 'Log aktivitas',
          subtitle: 'Siapa mengubah apa',
          back: true,
          children: [
            GkSearch(hint: 'Cari nomor, barang, customer, perubahan', onChanged: (v) => setState(() => _q = v)),
            gap10,
            if (orang.length > 2) ...[
              FilterChips<String>(items: [for (final o in orang) (o, o == 'Semua' ? 'Semua orang' : o, null)], value: _orang, onChanged: (v) => setState(() => _orang = v)),
              gap10,
            ],
            FilterChips<String>(items: [for (final t in tipe) (t, t, null)], value: _f, onChanged: (v) => setState(() => _f = v)),
            if (list.isEmpty) const EmptyState(icon: Icons.history_rounded, title: 'Belum ada log', message: 'Perubahan data tercatat di sini.'),
            for (final e in perHari.entries) ...[
              SectionHeader(e.key == hari ? 'Hari ini' : tglDari(e.key)),
              RiwayatList(e.value, onTap: (l) {
                final ref = l.referensiId;
                if (ref == null) return;
                if (gk.db.store.invoices.containsKey(ref)) bukaRute(context, 'order:$ref');
                if (gk.db.store.products.containsKey(ref)) bukaRute(context, 'produk:$ref');
                if (gk.db.store.customers.containsKey(ref)) bukaRute(context, 'customer:$ref');
              }),
            ],
          ],
        );
      });
}

