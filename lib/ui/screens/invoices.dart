// Invoices (Stitch 06_daftar_invoice_penjualan_penjualan_invoice) + sheet filter.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/akuntansi.dart' show normalTanggal;
import '../../core/entities.dart';
import '../app.dart';
import '../data.dart';
import '../format.dart';
import '../kit.dart';
import '../nav.dart';
import '../widgets.dart';
import 'order_detail.dart' show opsiPdfOrder;
import 'order_sheets.dart';

enum _Periode { semua, hari, minggu, bulan, bulanLalu }

enum _StatusBayar { semua, menungguDp, sudahDp, lunas, jatuhTempo, bebasDp }

class _Filter {
  Tahap? tahap;
  _Periode periode = _Periode.bulan;
  _StatusBayar statusBayar = _StatusBayar.semua;
  bool selesaiTab = false;
  bool belumLunas = false, perluOwner = false;
  String cari = '';

  (String, String)? get rentang {
    final now = DateTime.now();
    final t = DateTime(now.year, now.month, now.day);
    return switch (periode) {
      _Periode.semua => null,
      _Periode.hari => (isoTgl(t), isoTgl(t)),
      _Periode.minggu => (isoTgl(t.subtract(const Duration(days: 6))), isoTgl(t)),
      _Periode.bulan => (isoTgl(DateTime(t.year, t.month)), isoTgl(t)),
      _Periode.bulanLalu => (isoTgl(DateTime(t.year, t.month - 1)), isoTgl(DateTime(t.year, t.month, 0))),
    };
  }

  String get label => switch (periode) {
        _Periode.semua => 'Semua',
        _Periode.hari => 'Hari Ini',
        _Periode.minggu => '7 Hari',
        _Periode.bulan => 'Bulan Ini',
        _Periode.bulanLalu => 'Bulan Lalu',
      };

  String get statusLabel => switch (statusBayar) {
        _StatusBayar.semua => 'Semua',
        _StatusBayar.menungguDp => 'Menunggu DP',
        _StatusBayar.sudahDp => 'Sudah DP',
        _StatusBayar.lunas => 'Lunas 100%',
        _StatusBayar.jatuhTempo => 'Jatuh Tempo',
        _StatusBayar.bebasDp => 'Bebas DP',
      };
}

/// Margin kotor invoice dari modal per baris (null bila modal belum ada).
double? marginInvoice(InvoiceEntity inv) {
  double jual = 0, modal = 0;
  for (final it in itemsOf(inv.id)) {
    final m = it.modalAktualPerPcs() > 0 ? it.modalAktualPerPcs() : (gk.db.store.products[it.kodeBarang]?.hargaBeli ?? 0);
    if (m <= 0) return null;
    jual += it.hargaSatuan * it.qty;
    modal += m * it.qty;
  }
  return jual > 0 ? (jual - modal) / jual * 100 : null;
}

class InvoicesScreen extends StatefulWidget {
  const InvoicesScreen({super.key});

  @override
  State<InvoicesScreen> createState() => _InvoicesScreenState();
}

class _InvoicesScreenState extends State<InvoicesScreen> {
  final _f = _Filter();
  final Map<String, bool> _expanded = {};

  List<InvoiceEntity> _saring(List<InvoiceEntity> semua, {bool pakaiTahap = true, bool pakaiTab = true}) {
    final r = _f.rentang;
    final q = _f.cari.trim().toLowerCase();
    final now = DateTime.now();
    return semua.where((i) {
      final t = tahapInvoice(i);
      if (pakaiTab) {
        final isSelesai = t == Tahap.lunas || t == Tahap.batal || t == Tahap.ditolak;
        if (_f.selesaiTab != isSelesai) return false;
      }
      if (pakaiTahap && _f.tahap != null && t != _f.tahap) return false;
      if (r != null) {
        final d = normalTanggal(i.tanggal);
        if (d.compareTo(r.$1) < 0 || d.compareTo(r.$2) > 0) return false;
      }
      if (_f.belumLunas && (i.remainingAmount <= 0.5 || t == Tahap.batal || t == Tahap.draft)) return false;
      if (_f.perluOwner && t != Tahap.approval) return false;
      final bayar = terbayar(i);
      final deadline = parseTgl(normalTanggal(i.deadlineTanggal ?? ''));
      final okStatus = switch (_f.statusBayar) {
        _StatusBayar.semua => true,
        _StatusBayar.menungguDp => t == Tahap.menungguDp || (bayar <= 0 && !i.produksiTanpaDp && i.remainingAmount > 0.5),
        _StatusBayar.sudahDp => bayar > 0 && i.remainingAmount > 0.5,
        _StatusBayar.lunas => i.remainingAmount <= 0.5 || t == Tahap.lunas,
        _StatusBayar.jatuhTempo => i.remainingAmount > 0.5 && deadline != null && deadline.isBefore(now),
        _StatusBayar.bebasDp => i.produksiTanpaDp,
      };
      if (!okStatus) return false;
      if (q.isNotEmpty) {
        final teks = '${i.nomorInvoice} ${namaCustomer(i.customerId)} ${itemsOf(i.id).map((x) => x.namaBarang).join(' ')}'.toLowerCase();
        if (!teks.contains(q)) return false;
      }
      return true;
    }).toList();
  }

  void _pilihTahap(List<InvoiceEntity> dasar) {
    final opsi = <(Tahap?, String)>[
      (null, 'Semua Tahap (${dasar.length})'),
      for (final t in [Tahap.draft, Tahap.approval, Tahap.menungguDp, Tahap.diproses, Tahap.siapKirim, Tahap.dikirim, Tahap.lunas, Tahap.batal])
        (t, '${t.label} (${dasar.where((i) => tahapInvoice(i) == t).length})'),
    ];
    showGkSheet<void>(
      context,
      title: 'Pilih Tahap Produksi',
      builder: (ctx) => Column(
        children: [
          for (final item in opsi) ...[
            ListTile(
              dense: true,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              tileColor: _f.tahap == item.$1 ? GK.redSoft : null,
              title: Text(
                item.$2,
                style: TextStyle(
                  fontFamily: GK.font,
                  fontSize: 13,
                  fontWeight: _f.tahap == item.$1 ? FontWeight.w700 : FontWeight.w500,
                  color: _f.tahap == item.$1 ? GK.red : GK.ink,
                ),
              ),
              trailing: _f.tahap == item.$1 ? Icon(Icons.check_rounded, size: 18, color: GK.red) : null,
              onTap: () {
                setState(() => _f.tahap = item.$1);
                Navigator.pop(ctx);
              },
            ),
          ],
        ],
      ),
    );
  }

  void _pilihStatusBayar() {
    final opsi = [
      (_StatusBayar.semua, 'Semua Status'),
      (_StatusBayar.menungguDp, 'Menunggu DP'),
      (_StatusBayar.sudahDp, 'Sudah DP (Cicilan)'),
      (_StatusBayar.lunas, 'Lunas 100%'),
      (_StatusBayar.jatuhTempo, 'Lewat Jatuh Tempo'),
      (_StatusBayar.bebasDp, 'Bebas DP'),
    ];
    showGkSheet<void>(
      context,
      title: 'Pilih Status Pembayaran',
      builder: (ctx) => Column(
        children: [
          for (final item in opsi) ...[
            ListTile(
              dense: true,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              tileColor: _f.statusBayar == item.$1 ? GK.redSoft : null,
              title: Text(
                item.$2,
                style: TextStyle(
                  fontFamily: GK.font,
                  fontSize: 13,
                  fontWeight: _f.statusBayar == item.$1 ? FontWeight.w700 : FontWeight.w500,
                  color: _f.statusBayar == item.$1 ? GK.red : GK.ink,
                ),
              ),
              trailing: _f.statusBayar == item.$1 ? Icon(Icons.check_rounded, size: 18, color: GK.red) : null,
              onTap: () {
                setState(() => _f.statusBayar = item.$1);
                Navigator.pop(ctx);
              },
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Live(builder: (context) {
        final semua = invoicesTerbaru();
        final dasar = _saring(semua, pakaiTahap: false, pakaiTab: false);
        final list = _saring(semua);
        final omzetFilter = list
            .where((i) => tahapInvoice(i) != Tahap.batal && tahapInvoice(i) != Tahap.ditolak)
            .fold(0.0, (a, i) => a + i.totalAkhir);
        final belumList = list.where((i) => i.remainingAmount > 0.5 && tahapInvoice(i).done >= 2 && tahapInvoice(i) != Tahap.batal).toList();
        final belum = belumList.fold(0.0, (a, i) => a + i.remainingAmount);
        final inShell = context.findAncestorWidgetOfExactType<Scaffold>() != null;
        final bottomInset = MediaQuery.paddingOf(context).bottom;
        final ctaBottom = (inShell ? 108.0 : 16.0) + bottomInset;

        return Scaffold(
          backgroundColor: GK.ground,
          body: SafeArea(
            bottom: false,
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 768),
                child: Stack(
                  children: [
                    Column(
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
                              Expanded(
                                child: InkWell(
                                  onTap: _bukaFilter,
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        'Penjualan & Invoice',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(fontFamily: GK.font, fontSize: 16, fontWeight: FontWeight.w700, color: GK.ink),
                                      ),
                                      Text(
                                        '${dasar.length} Pesanan Terdaftar · ${_f.label}',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(fontSize: 12, color: GK.muted),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              _HeaderCircleBtn(
                                icon: Icons.group_outlined,
                                tooltip: 'Data Customer',
                                onTap: () => bukaRute(context, 'customers'),
                              ),
                              const SizedBox(width: 8),
                              _HeaderCircleBtn(
                                icon: Icons.description_outlined,
                                tooltip: 'Penawaran Harga',
                                onTap: () => bukaRute(context, 'prospek'),
                              ),
                            ],
                          ),
                        ),
                        Expanded(
                          child: ListView(
                            padding: EdgeInsets.fromLTRB(16, 12, 16, ctaBottom + 76),
                            children: [
                              if (!gk.online) ...[
                                const GkBanner(
                                  icon: Icons.cloud_off_rounded,
                                  text: 'Tidak ada internet. Tetap bisa buat invoice & catat bayar; dikirim otomatis saat online.',
                                ),
                                const SizedBox(height: 12),
                              ],
                              GkSearch(
                                hint: 'Cari No. Invoice, Customer, atau SKU...',
                                onChanged: (v) => setState(() => _f.cari = v),
                              ),
                              const SizedBox(height: 10),
                              Container(
                                height: 44,
                                padding: const EdgeInsets.all(4),
                                decoration: BoxDecoration(
                                  color: GK.grid,
                                  borderRadius: BorderRadius.circular(16),
                                ),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: _SegmentTab(
                                        label: 'Aktif',
                                        active: !_f.selesaiTab,
                                        onTap: () => setState(() => _f.selesaiTab = false),
                                      ),
                                    ),
                                    Expanded(
                                      child: _SegmentTab(
                                        label: 'Selesai',
                                        active: _f.selesaiTab,
                                        onTap: () => setState(() => _f.selesaiTab = true),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 10),
                              Row(
                                children: [
                                  Expanded(
                                    child: _DropdownPill(
                                      label: 'Tahap: ${_f.tahap?.label ?? 'Semua'}',
                                      onTap: () => _pilihTahap(dasar),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: _DropdownPill(
                                      label: 'Status: ${_f.statusLabel}',
                                      onTap: _pilihStatusBayar,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              IntrinsicHeight(
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.stretch,
                                  children: [
                                    Expanded(
                                      child: Container(
                                        padding: const EdgeInsets.all(12),
                                        decoration: BoxDecoration(
                                          color: GK.surface,
                                          borderRadius: BorderRadius.circular(16),
                                          border: Border.all(color: GK.line),
                                          boxShadow: const [BoxShadow(color: Color(0x0A18181B), offset: Offset(0, 4), blurRadius: 12)],
                                        ),
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                          children: [
                                            Row(
                                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                              children: [
                                                Text('Omzet Filter', style: TextStyle(fontSize: 11, color: GK.muted)),
                                                Pill('${list.length} INV', soft: Soft.ok),
                                              ],
                                            ),
                                            const SizedBox(height: 6),
                                            FittedBox(
                                              fit: BoxFit.scaleDown,
                                              alignment: Alignment.centerLeft,
                                              child: Text(
                                                rp(omzetFilter),
                                                style: TextStyle(fontFamily: GK.font, fontSize: 16, fontWeight: FontWeight.w700, color: GK.ink),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Container(
                                        padding: const EdgeInsets.all(12),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFFFDF2F4),
                                          borderRadius: BorderRadius.circular(16),
                                          border: Border.all(color: GK.red.withValues(alpha: 0.25)),
                                          boxShadow: const [BoxShadow(color: Color(0x0A9B0B24), offset: Offset(0, 4), blurRadius: 12)],
                                        ),
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                          children: [
                                            Row(
                                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                              children: [
                                                Text('Sisa Piutang', style: TextStyle(fontSize: 11, color: GK.red)),
                                                Pill('${belumList.length} Belum', soft: Soft.amber),
                                              ],
                                            ),
                                            const SizedBox(height: 6),
                                            FittedBox(
                                              fit: BoxFit.scaleDown,
                                              alignment: Alignment.centerLeft,
                                              child: Text(
                                                rp(belum),
                                                style: TextStyle(fontFamily: GK.font, fontSize: 16, fontWeight: FontWeight.w700, color: GK.red),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 16),
                              if (list.isEmpty)
                                EmptyState(
                                  icon: Icons.receipt_long_rounded,
                                  title: semua.isEmpty ? 'Belum ada pesanan' : 'Tidak ada yang cocok',
                                  message: semua.isEmpty
                                      ? 'Invoice pertama akan muncul di sini, lengkap dengan status DP dan jadwal produksinya.'
                                      : 'Coba ganti filter status atau tanggal.',
                                  action: semua.isEmpty
                                      ? GkButton('Buat invoice', icon: Icons.add_rounded, onTap: () => bukaRute(context, 'invoice_baru'))
                                      : null,
                                )
                              else
                                _StitchInvoiceListCard(
                                  list: list,
                                  tabLabel: _f.selesaiTab ? 'Selesai' : 'Aktif',
                                  isOpen: (id, idx) => _expanded[id] ?? (idx == 0),
                                  onToggle: (id, cur) => setState(() => _expanded[id] = !cur),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    Positioned(
                      left: 16,
                      right: 16,
                      bottom: ctaBottom,
                      child: SizedBox(
                        height: 48,
                        child: FilledButton.icon(
                          style: FilledButton.styleFrom(
                            backgroundColor: GK.red,
                            foregroundColor: Colors.white,
                            elevation: 6,
                            shadowColor: const Color(0x479B0B24),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                            textStyle: TextStyle(fontFamily: GK.font, fontSize: 14, fontWeight: FontWeight.w700),
                          ),
                          onPressed: () => bukaRute(context, 'invoice_baru'),
                          icon: const Icon(Icons.add_rounded, size: 20),
                          label: const Text('Buat Invoice Baru'),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      });

  void _bukaFilter() {
    showGkSheet<void>(
      context,
      title: 'Filter & ekspor',
      trailing: GkButton('Reset', kind: BtnKind.text, onTap: () {
        setState(() {
          _f.tahap = null;
          _f.periode = _Periode.bulan;
          _f.selesaiTab = false;
          _f.belumLunas = false;
          _f.perluOwner = false;
        });
        Navigator.pop(context);
      }),
      builder: (context) => StatefulBuilder(builder: (context, set) {
        void ubah(VoidCallback f) {
          set(f);
          setState(() {});
        }

        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Tanggal invoice', style: TextStyle(fontSize: 12, color: GK.muted, fontWeight: FontWeight.w600)),
          const SizedBox(height: 6),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final p in _Periode.values)
              ChoiceTag((_Filter()..periode = p).label, selected: _f.periode == p, onTap: () => ubah(() => _f.periode = p)),
          ]),
          const SizedBox(height: 16),
          Text('Lainnya', style: TextStyle(fontSize: 12, color: GK.muted, fontWeight: FontWeight.w600)),
          const SizedBox(height: 6),
          GkCard(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
            child: Column(children: [
              SwitchRow(title: 'Hanya yang belum lunas', value: _f.belumLunas, onChanged: (v) => ubah(() => _f.belumLunas = v)),
              gkDivider,
              SwitchRow(title: 'Perlu persetujuan Owner', value: _f.perluOwner, onChanged: (v) => ubah(() => _f.perluOwner = v)),
            ]),
          ),
          const SizedBox(height: 16),
          Row(children: [
            Expanded(
              child: GkButton('Ekspor Excel',
                  kind: BtnKind.outline,
                  icon: Icons.download_rounded,
                  onTap: () => toast(context, 'Ekspor Excel sedang dipindahkan dari app Kotlin.')),
            ),
            const SizedBox(width: 12),
            Expanded(child: GkButton('Tampilkan', onTap: () => Navigator.pop(context))),
          ]),
        ]);
      }),
    );
  }
}

class _HeaderCircleBtn extends StatelessWidget {
  const _HeaderCircleBtn({required this.icon, required this.tooltip, required this.onTap});
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: GK.surface,
        shape: CircleBorder(side: BorderSide(color: GK.line)),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox(
            width: 40,
            height: 40,
            child: Icon(icon, size: 20, color: GK.ink),
          ),
        ),
      ),
    );
  }
}

class _SegmentTab extends StatelessWidget {
  const _SegmentTab({required this.label, required this.active, required this.onTap});
  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: active ? GK.red : Colors.transparent,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Center(
          child: Text(
            label,
            style: TextStyle(
              fontFamily: GK.font,
              fontSize: 13,
              fontWeight: active ? FontWeight.w700 : FontWeight.w500,
              color: active ? Colors.white : GK.muted,
            ),
          ),
        ),
      ),
    );
  }
}

class _DropdownPill extends StatelessWidget {
  const _DropdownPill({required this.label, required this.onTap});
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: GK.surface,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Container(
          height: 44,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: GK.line),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: GK.ink),
                ),
              ),
              Icon(Icons.expand_more_rounded, size: 18, color: GK.muted),
            ],
          ),
        ),
      ),
    );
  }
}

/// Dari tombol +: pilih pesanan yang masih punya tagihan, lalu buka Catat bayar.
class PilihInvoiceBayar extends StatefulWidget {
  const PilihInvoiceBayar({super.key});

  @override
  State<PilihInvoiceBayar> createState() => _PilihInvoiceBayarState();
}

class _PilihInvoiceBayarState extends State<PilihInvoiceBayar> {
  String _q = '';

  @override
  Widget build(BuildContext context) => Live(builder: (context) {
        final list = invoicesTerbaru().where((i) {
          final t = tahapInvoice(i);
          if (i.remainingAmount <= 0.5 || t == Tahap.batal || t == Tahap.draft || t == Tahap.ditolak) return false;
          return _q.isEmpty || '${i.nomorInvoice} ${namaCustomer(i.customerId)}'.toLowerCase().contains(_q.toLowerCase());
        }).toList();
        return GkPage(
          title: 'Catat bayar',
          subtitle: 'Pilih pesanan yang dibayar',
          back: true,
          children: [
            GkSearch(hint: 'Cari nomor atau customer', onChanged: (v) => setState(() => _q = v)),
            gap14,
            if (list.isEmpty)
              const EmptyState(icon: Icons.task_alt_rounded, title: 'Tidak ada tagihan', message: 'Semua pesanan yang dikonfirmasi sudah lunas.')
            else
              GkList(children: [
                for (final inv in list)
                  GkTile(
                    leading: Monogram(namaCustomer(inv.customerId), tone: toneFor(namaCustomer(inv.customerId)), small: true),
                    title: namaCustomer(inv.customerId),
                    subWidget: DocNumber(inv.nomorInvoice),
                    trailing: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                      Text(rp(inv.remainingAmount), style: tB),
                      Pill(tahapInvoice(inv).label, soft: tahapInvoice(inv).soft),
                    ]),
                    onTap: () async {
                      final d = await gk.repo.getInvoiceWithDetails(inv.id);
                      if (d != null && context.mounted) await catatBayarSheet(context, d);
                    },
                  ),
              ]),
          ],
        );
      });
}

/// Kartu satu invoice di daftar (Split Bento Ticket gaya Stitch 06).
class KartuInvoice extends StatelessWidget {
  const KartuInvoice(this.inv, {super.key});
  final InvoiceEntity inv;

  @override
  Widget build(BuildContext context) {
    final t = tahapInvoice(inv);
    final nama = namaCustomer(inv.customerId);
    final m = gk.isOperator ? null : marginInvoice(inv);
    final deadline = parseTgl(normalTanggal(inv.deadlineTanggal ?? ''));
    final bayar = terbayar(inv);
    final (topFrom, topTo, motifColor) = switch (t.soft) {
      Soft.ok => (const Color(0xFFECFDF3), const Color(0xFFD1FAE5), GK.ok),
      Soft.amber => (const Color(0xFFFFFBEB), const Color(0xFFFEF3C7), GK.amberMid),
      Soft.sky => (const Color(0xFFEFF6FF), const Color(0xFFDBEAFE), GK.blue),
      Soft.red => (const Color(0xFFFEF2F2), const Color(0xFFFEE2E2), GK.red),
      _ => (GK.segBg, GK.grid, GK.muted),
    };
    final items = itemsOf(inv.id);
    final warnaTinta = <Color>[];
    for (final it in items) {
      for (final w in [it.warnaSablon, it.warnaSablon2]) {
        final s = (w ?? '').trim().toLowerCase();
        if (s.isEmpty || s == '-') continue;
        final c = s.contains('merah') || s.contains('red') || s.contains('crimson')
            ? GK.red
            : s.contains('hijau') || s.contains('green')
                ? GK.ok
                : s.contains('biru') || s.contains('blue')
                    ? GK.blue
                    : s.contains('kuning') || s.contains('emas') || s.contains('gold') || s.contains('amber')
                        ? GK.amberMid
                        : GK.ink;
        if (!warnaTinta.contains(c)) warnaTinta.add(c);
        if (warnaTinta.length >= 2) break;
      }
      if (warnaTinta.length >= 2) break;
    }
    final inisial = nama.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).take(2).map((w) => w[0].toUpperCase()).join();
    final keteranganFooter = switch (t) {
      Tahap.menungguDp => 'DP ${rp(inv.downPayment > 0 ? inv.downPayment : inv.totalAkhir / 2)}${deadline != null ? ' · Tempo ${tglPendek(deadline)}' : ''}',
      Tahap.approval => 'Menunggu persetujuan Owner',
      Tahap.draft => 'Belum dikonfirmasi',
      Tahap.lunas => 'Total ${rp(inv.totalAkhir)}${deadline != null ? ' · Tempo ${tglPendek(deadline)}' : ' · Lunas'}',
      Tahap.batal => 'Dibatalkan',
      _ => 'Total ${rp(inv.totalAkhir)}${deadline != null ? ' · Tempo ${tglPendek(deadline)}' : ''}',
    };
    final nominalUtama = switch (t) {
      Tahap.lunas => 'Lunas ${rp(inv.totalAkhir)}',
      Tahap.batal => rp(inv.totalAkhir),
      _ => inv.remainingAmount > 0.5 ? 'Sisa ${rp(inv.remainingAmount)}' : rp(inv.totalAkhir),
    };
    final badgeBayar = switch (t) {
      Tahap.lunas => 'Lunas 100%',
      Tahap.batal => 'Dibatalkan',
      Tahap.draft => 'Draft',
      Tahap.approval => 'Perlu ACC',
      _ => bayar > 0
          ? 'DP ${(bayar / (inv.totalAkhir > 0 ? inv.totalAkhir : 1) * 100).round()}%'
          : (inv.produksiTanpaDp ? 'Tanpa DP' : 'Belum DP'),
    };

    return Opacity(
      opacity: t == Tahap.batal ? 0.85 : 1,
      child: Material(
        color: GK.surface,
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: () => bukaRute(context, 'order:${inv.id}'),
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: GK.line),
              boxShadow: const [BoxShadow(color: Color(0x0D0F172A), offset: Offset(0, 6), blurRadius: 16)],
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [topFrom, topTo]),
                  ),
                  child: Stack(
                    children: [
                      Positioned.fill(
                        child: CustomPaint(painter: _InvoiceBubbleWavePainter(motifColor.withValues(alpha: 0.14))),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                SizedBox(
                                  width: 44,
                                  height: 44,
                                  child: Stack(
                                    clipBehavior: Clip.none,
                                    children: [
                                      Container(
                                        width: 40,
                                        height: 40,
                                        decoration: BoxDecoration(
                                          color: GK.surface,
                                          borderRadius: BorderRadius.circular(12),
                                          border: Border.all(color: t.soft.fg.withValues(alpha: 0.2)),
                                          boxShadow: const [BoxShadow(color: Color(0x0D0F172A), blurRadius: 4, offset: Offset(0, 2))],
                                        ),
                                        alignment: Alignment.center,
                                        child: Text(
                                          inisial.isEmpty ? 'IP' : inisial,
                                          style: TextStyle(fontFamily: GK.font, fontSize: 13, fontWeight: FontWeight.w700, color: t.soft.fg),
                                        ),
                                      ),
                                      Positioned(
                                        bottom: 0,
                                        right: 0,
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            if (warnaTinta.isEmpty)
                                              Container(
                                                width: 11,
                                                height: 11,
                                                decoration: BoxDecoration(
                                                  color: GK.grid,
                                                  shape: BoxShape.circle,
                                                  border: Border.all(color: GK.surface, width: 1.5),
                                                ),
                                              )
                                            else
                                              for (var idx = 0; idx < warnaTinta.length; idx++)
                                                Transform.translate(
                                                  offset: Offset(idx * -3.0, 0),
                                                  child: Container(
                                                    width: 11,
                                                    height: 11,
                                                    decoration: BoxDecoration(
                                                      color: warnaTinta[idx],
                                                      shape: BoxShape.circle,
                                                      border: Border.all(color: GK.surface, width: 1.5),
                                                    ),
                                                  ),
                                                ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Flexible(
                                            child: Text(
                                              inv.nomorInvoice,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: GK.muted),
                                            ),
                                          ),
                                          const SizedBox(width: 4),
                                          GestureDetector(
                                            onTap: () {
                                              Clipboard.setData(ClipboardData(text: inv.nomorInvoice));
                                              toast(context, '${inv.nomorInvoice} disalin');
                                            },
                                            child: Icon(Icons.copy_rounded, size: 13, color: GK.muted),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        nama,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(fontFamily: GK.font, fontSize: 14, fontWeight: FontWeight.w700, color: GK.ink),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        ringkasBarang(inv.id, angka),
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(fontSize: 12, color: GK.muted),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: GK.surface,
                                    borderRadius: BorderRadius.circular(999),
                                    border: Border.all(color: t.soft.fg.withValues(alpha: 0.2)),
                                    boxShadow: const [BoxShadow(color: Color(0x0A0F172A), blurRadius: 3, offset: Offset(0, 1))],
                                  ),
                                  child: Text(
                                    t.label,
                                    style: TextStyle(fontFamily: GK.font, fontSize: 11, fontWeight: FontWeight.w700, color: t.soft.fg),
                                  ),
                                ),
                              ],
                            ),
                            if (t != Tahap.batal && t != Tahap.draft) ...[
                              const SizedBox(height: 12),
                              _Stitch6NodeStepper(done: t.done, total: 6),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                SizedBox(
                  height: 14,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      Column(
                        children: [
                          Expanded(child: Container(color: topTo)),
                          Expanded(child: Container(color: GK.segBg)),
                        ],
                      ),
                      Positioned.fill(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          child: CustomPaint(painter: _DashedLinePainter(GK.line)),
                        ),
                      ),
                      Positioned(
                        left: -7,
                        child: Container(
                          width: 14,
                          height: 14,
                          decoration: BoxDecoration(
                            color: GK.ground,
                            shape: BoxShape.circle,
                            border: Border.all(color: GK.line),
                          ),
                        ),
                      ),
                      Positioned(
                        right: -7,
                        child: Container(
                          width: 14,
                          height: 14,
                          decoration: BoxDecoration(
                            color: GK.ground,
                            shape: BoxShape.circle,
                            border: Border.all(color: GK.line),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  color: GK.segBg,
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              nominalUtama,
                              style: TextStyle(
                                fontFamily: GK.font,
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: t == Tahap.lunas ? GK.okDeep : GK.red,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              keteranganFooter,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 11, color: GK.muted),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      if (m != null && t != Tahap.batal) ...[
                        MarginBadge(m),
                        const SizedBox(width: 6),
                      ],
                      Pill(badgeBayar, soft: t == Tahap.lunas ? Soft.ok : (t == Tahap.approval ? Soft.amber : Soft.red)),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Stitch6NodeStepper extends StatelessWidget {
  const _Stitch6NodeStepper({required this.done, this.total = 6});
  final int done;
  final int total;

  @override
  Widget build(BuildContext context) {
    final activeIdx = done.clamp(0, total);
    return Row(
      children: [
        for (var i = 0; i < total; i++) ...[
          if (i < activeIdx)
            Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(color: GK.ok, shape: BoxShape.circle),
            )
          else if (i == activeIdx && activeIdx < total)
            Container(
              width: 12,
              height: 12,
              decoration: BoxDecoration(
                color: GK.surface,
                shape: BoxShape.circle,
                border: Border.all(color: GK.red, width: 2),
              ),
            )
          else
            Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(
                color: GK.surface,
                shape: BoxShape.circle,
                border: Border.all(color: GK.line, width: 2),
              ),
            ),
          if (i < total - 1)
            Expanded(
              child: Container(
                height: 2,
                color: i < activeIdx ? GK.ok : GK.surface.withValues(alpha: 0.8),
              ),
            ),
        ],
      ],
    );
  }
}

class _InvoiceBubbleWavePainter extends CustomPainter {
  const _InvoiceBubbleWavePainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color;
    canvas.drawCircle(Offset(size.width * 0.89, size.height * 0.14), 50, paint);
    canvas.drawCircle(Offset(size.width * 0.75, size.height * 0.36), 28, paint);
    final path = Path()
      ..moveTo(0, size.height * 0.75)
      ..quadraticBezierTo(size.width * 0.26, size.height * 0.48, size.width * 0.54, size.height * 0.72)
      ..quadraticBezierTo(size.width * 0.78, size.height * 0.90, size.width, size.height * 0.56)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(_InvoiceBubbleWavePainter old) => old.color != color;
}

class _DashedLinePainter extends CustomPainter {
  const _DashedLinePainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1;
    final y = size.height / 2;
    for (double x = 0; x < size.width; x += 8) {
      canvas.drawLine(Offset(x, y), Offset((x + 4).clamp(0, size.width), y), paint);
    }
  }

  @override
  bool shouldRepaint(_DashedLinePainter old) => old.color != color;
}

class _StitchInvoiceListCard extends StatelessWidget {
  const _StitchInvoiceListCard({
    required this.list,
    required this.tabLabel,
    required this.isOpen,
    required this.onToggle,
  });

  final List<InvoiceEntity> list;
  final String tabLabel;
  final bool Function(String id, int index) isOpen;
  final void Function(String id, bool current) onToggle;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: GK.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: GK.line),
        boxShadow: const [BoxShadow(color: Color(0x0A18181B), offset: Offset(0, 6), blurRadius: 16)],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Daftar Invoice $tabLabel (${list.length})',
                    style: TextStyle(fontFamily: GK.font, fontSize: 13.5, fontWeight: FontWeight.w700, color: GK.ink),
                  ),
                ),
                Text(
                  'Ketuk baris untuk aksi cepat',
                  style: TextStyle(fontSize: 11, color: GK.muted),
                ),
              ],
            ),
          ),
          Divider(height: 1, color: GK.line),
          for (var i = 0; i < list.length; i++) ...[
            if (i > 0) Divider(height: 1, color: GK.line),
            _StitchInvoiceRow(
              inv: list[i],
              expanded: isOpen(list[i].id, i),
              onToggle: () => onToggle(list[i].id, isOpen(list[i].id, i)),
            ),
          ],
        ],
      ),
    );
  }
}

class _StitchInvoiceRow extends StatelessWidget {
  const _StitchInvoiceRow({
    required this.inv,
    required this.expanded,
    required this.onToggle,
  });

  final InvoiceEntity inv;
  final bool expanded;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final t = tahapInvoice(inv);
    final nama = namaCustomer(inv.customerId);
    final items = itemsOf(inv.id);
    final totalPcs = items.fold<int>(0, (s, it) => s + it.qty);
    final inisial = nama.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).take(2).map((w) => w[0].toUpperCase()).join();
    final bayar = terbayar(inv);
    final deadline = parseTgl(normalTanggal(inv.deadlineTanggal ?? ''));
    final dpInfo = bayar > 0
        ? 'DP ${(bayar / (inv.totalAkhir > 0 ? inv.totalAkhir : 1) * 100).round()}%'
        : (inv.produksiTanpaDp ? 'Tanpa DP' : 'Belum DP');

    final (amountText, amountColor) = switch (t) {
      Tahap.lunas => (rp(inv.totalAkhir), GK.okDeep),
      Tahap.batal => (rp(inv.totalAkhir), GK.muted),
      _ when inv.remainingAmount > 0.5 && bayar > 0 => ('Sisa ${rp(inv.remainingAmount)}', GK.red),
      _ => (rp(inv.totalAkhir), GK.ink),
    };

    final warnaTinta = <Color>[];
    for (final it in items) {
      for (final w in [it.warnaSablon, it.warnaSablon2]) {
        final s = (w ?? '').trim().toLowerCase();
        if (s.isEmpty || s == '-') continue;
        final c = s.contains('merah') || s.contains('red') || s.contains('crimson')
            ? GK.red
            : s.contains('hijau') || s.contains('green')
                ? GK.ok
                : s.contains('biru') || s.contains('blue')
                    ? GK.blue
                    : s.contains('kuning') || s.contains('emas') || s.contains('gold') || s.contains('amber')
                        ? GK.amberMid
                        : GK.ink;
        if (!warnaTinta.contains(c)) warnaTinta.add(c);
        if (warnaTinta.length >= 2) break;
      }
      if (warnaTinta.length >= 2) break;
    }

    return InkWell(
      onTap: onToggle,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${inv.nomorInvoice} · ${angka(totalPcs)} pcs',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      fontFeatures: const [FontFeature.tabularFigures()],
                      color: GK.muted,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Icon(
                  expanded ? Icons.keyboard_arrow_up_rounded : Icons.keyboard_arrow_down_rounded,
                  size: 18,
                  color: GK.muted,
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 44,
                  height: 44,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: t.soft.bg,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: t.soft.fg.withValues(alpha: 0.25)),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          inisial.isEmpty ? 'IP' : inisial,
                          style: TextStyle(fontFamily: GK.font, fontSize: 13, fontWeight: FontWeight.w700, color: t.soft.fg),
                        ),
                      ),
                      if (warnaTinta.isNotEmpty)
                        Positioned(
                          bottom: 0,
                          right: 0,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              for (var idx = 0; idx < warnaTinta.length; idx++)
                                Transform.translate(
                                  offset: Offset(idx * -3.0, 0),
                                  child: Container(
                                    width: 11,
                                    height: 11,
                                    decoration: BoxDecoration(
                                      color: warnaTinta[idx],
                                      shape: BoxShape.circle,
                                      border: Border.all(color: GK.surface, width: 1.5),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: GestureDetector(
                    onTap: () => bukaRute(context, 'order:${inv.id}'),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          nama,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontFamily: GK.font, fontSize: 14, fontWeight: FontWeight.w700, color: GK.ink, height: 1.2),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          ringkasBarang(inv.id, angka),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 11.5, color: GK.muted, height: 1.3),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      amountText,
                      style: TextStyle(
                        fontFamily: GK.font,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        fontFeatures: const [FontFeature.tabularFigures()],
                        color: amountColor,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Pill(t.label, soft: t.soft),
                  ],
                ),
              ],
            ),
            if (expanded) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: GK.segBg,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: GK.line),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Flexible(
                          child: Text(
                            'Total ${rp(inv.totalAkhir)} · $dpInfo',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: GK.muted),
                          ),
                        ),
                        if (deadline != null)
                          Text(
                            'Tempo ${tglPendek(deadline)}',
                            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: GK.ink),
                          ),
                      ],
                    ),
                    if (t != Tahap.batal && t != Tahap.draft) ...[
                      const SizedBox(height: 10),
                      _Stitch6NodeStepper(done: t.done, total: 6),
                    ],
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: _QuickActionChip(
                            icon: Icons.chat_outlined,
                            label: 'Kirim WA',
                            bg: GK.okSoft,
                            fg: GK.okDeep,
                            border: GK.ok.withValues(alpha: 0.25),
                            onTap: () async {
                              final d = await gk.repo.getInvoiceWithDetails(inv.id);
                              if (d != null && context.mounted) await kirimWaSheet(context, d);
                            },
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: _QuickActionChip(
                            icon: Icons.picture_as_pdf_outlined,
                            label: 'PDF',
                            bg: GK.surface,
                            fg: GK.ink,
                            border: GK.line,
                            onTap: () async {
                              final d = await gk.repo.getInvoiceWithDetails(inv.id);
                              if (d != null && context.mounted) opsiPdfOrder(context, d, gk.repo);
                            },
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: _QuickActionChip(
                            icon: inv.remainingAmount > 0.5 && !gk.isOperator ? Icons.payments_outlined : Icons.open_in_new_rounded,
                            label: inv.remainingAmount > 0.5 && !gk.isOperator ? 'Catat Bayar' : 'Detail',
                            bg: GK.red,
                            fg: Colors.white,
                            border: GK.red,
                            onTap: () async {
                              if (inv.remainingAmount > 0.5 && !gk.isOperator) {
                                final d = await gk.repo.getInvoiceWithDetails(inv.id);
                                if (d != null && context.mounted) await catatBayarSheet(context, d);
                              } else {
                                bukaRute(context, 'order:${inv.id}');
                              }
                            },
                          ),
                        ),
                      ],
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

class _QuickActionChip extends StatelessWidget {
  const _QuickActionChip({
    required this.icon,
    required this.label,
    required this.bg,
    required this.fg,
    required this.border,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final Color bg;
  final Color fg;
  final Color border;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: onTap,
        child: Container(
          height: 32,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: border),
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 14, color: fg),
                const SizedBox(width: 4),
                Text(
                  label,
                  style: TextStyle(fontFamily: GK.font, fontSize: 11, fontWeight: FontWeight.w700, color: fg),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
