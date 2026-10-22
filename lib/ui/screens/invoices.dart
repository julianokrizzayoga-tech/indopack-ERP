// Invoices (artboard C-Invoices) + sheet filter (C-FilterInvoice).
import 'package:flutter/material.dart';

import '../../core/akuntansi.dart' show normalTanggal;
import '../../core/entities.dart';
import '../app.dart';
import '../data.dart';
import '../format.dart';
import '../kit.dart';
import '../nav.dart';
import '../widgets.dart';
import 'order_sheets.dart';

enum _Periode { semua, hari, minggu, bulan, bulanLalu }

class _Filter {
  Tahap? tahap;
  _Periode periode = _Periode.bulan;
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
        _Periode.semua => 'Semua tanggal',
        _Periode.hari => 'Hari ini',
        _Periode.minggu => '7 hari',
        _Periode.bulan => 'Bulan ini',
        _Periode.bulanLalu => 'Bulan lalu',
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

  List<InvoiceEntity> _saring(List<InvoiceEntity> semua, {bool pakaiTahap = true}) {
    final r = _f.rentang;
    final q = _f.cari.trim().toLowerCase();
    return semua.where((i) {
      final t = tahapInvoice(i);
      if (pakaiTahap && _f.tahap != null && t != _f.tahap) return false;
      if (r != null) {
        final d = normalTanggal(i.tanggal);
        if (d.compareTo(r.$1) < 0 || d.compareTo(r.$2) > 0) return false;
      }
      if (_f.belumLunas && (i.remainingAmount <= 0.5 || t == Tahap.batal || t == Tahap.draft)) return false;
      if (_f.perluOwner && t != Tahap.approval) return false;
      if (q.isNotEmpty) {
        final teks = '${i.nomorInvoice} ${namaCustomer(i.customerId)} ${itemsOf(i.id).map((x) => x.namaBarang).join(' ')}'.toLowerCase();
        if (!teks.contains(q)) return false;
      }
      return true;
    }).toList();
  }

  @override
  Widget build(BuildContext context) => Live(builder: (context) {
        final semua = invoicesTerbaru();
        final dasar = _saring(semua, pakaiTahap: false);
        final list = _saring(semua);
        int n(Tahap t) => dasar.where((i) => tahapInvoice(i) == t).length;
        final belum = list
            .where((i) => i.remainingAmount > 0.5 && tahapInvoice(i).done >= 2 && tahapInvoice(i) != Tahap.batal)
            .fold(0.0, (a, i) => a + i.remainingAmount);
        return GkPage(
          title: 'Invoices',
          subtitle: '${_f.label} · ${dasar.length} pesanan',
          under: SyncBadge(gk.syncState, gk.syncText),
          actions: [
            GkIconButton(icon: Icons.tune_rounded, label: 'Filter tanggal & ekspor', onTap: _bukaFilter),
            GkIconButton(icon: Icons.local_shipping_outlined, label: 'Surat jalan', onTap: () => bukaRute(context, 'surat_jalan')),
          ],
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 120),
          children: [
            if (!gk.online) ...[
              const GkBanner(icon: Icons.cloud_off_rounded, text: 'Tidak ada internet. Tetap bisa buat invoice & catat bayar; dikirim otomatis saat online.'),
              gap14,
            ],
            GkSearch(hint: 'Cari nomor, customer, produk', onChanged: (v) => setState(() => _f.cari = v)),
            const SizedBox(height: 12),
            FilterChips<Tahap?>(
              items: [
                (null, 'Semua', dasar.length),
                for (final t in [Tahap.draft, Tahap.approval, Tahap.menungguDp, Tahap.diproses, Tahap.siapKirim, Tahap.dikirim, Tahap.lunas, Tahap.batal])
                  if (n(t) > 0 || t == _f.tahap) (t, t.label, n(t)),
              ],
              value: _f.tahap,
              onChanged: (t) => setState(() => _f.tahap = t),
            ),
            const SizedBox(height: 12),
            Wrap(spacing: 8, runSpacing: 6, children: [
              Pill(_f.label, soft: Soft.gray, icon: Icons.calendar_month_rounded),
              if (belum > 0) Pill('Belum lunas ${rpRingkas(belum)}', soft: Soft.gray),
            ]),
            const SizedBox(height: 14),
            if (list.isEmpty)
              EmptyState(
                icon: Icons.receipt_long_rounded,
                title: semua.isEmpty ? 'Belum ada pesanan' : 'Tidak ada yang cocok',
                message: semua.isEmpty
                    ? 'Invoice pertama akan muncul di sini, lengkap dengan status DP dan jadwal produksinya.'
                    : 'Coba ganti filter status atau tanggal.',
                action: semua.isEmpty ? GkButton('Buat invoice', icon: Icons.add_rounded, onTap: () => bukaRute(context, 'invoice_baru')) : null,
              )
            else
              for (final inv in list) ...[KartuInvoice(inv), const SizedBox(height: 12)],
          ],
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
          const Text('Tanggal invoice', style: TextStyle(fontSize: 12, color: GK.muted, fontWeight: FontWeight.w600)),
          const SizedBox(height: 6),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final p in _Periode.values)
              ChoiceTag((_Filter()..periode = p).label, selected: _f.periode == p, onTap: () => ubah(() => _f.periode = p)),
          ]),
          const SizedBox(height: 16),
          const Text('Lainnya', style: TextStyle(fontSize: 12, color: GK.muted, fontWeight: FontWeight.w600)),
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

/// Kartu satu invoice di daftar.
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
    final keterangan = switch (t) {
      Tahap.menungguDp => 'DP ${rp(inv.downPayment > 0 ? inv.downPayment : inv.totalAkhir / 2)}${deadline != null ? ' · deadline ${tglPendek(deadline)}' : ''}',
      Tahap.approval => 'Menunggu persetujuan Owner',
      Tahap.draft => 'Belum dikonfirmasi',
      Tahap.lunas => 'Lunas',
      Tahap.batal => 'Dibatalkan',
      _ => inv.remainingAmount > 0.5 ? 'Sisa ${rp(inv.remainingAmount)}${bayar > 0 ? ' · sudah bayar ${rpRingkas(bayar)}' : ''}' : 'Lunas',
    };
    final ikon = switch (t) {
      Tahap.menungguDp => Icons.hourglass_top_rounded,
      Tahap.diproses => Icons.precision_manufacturing_rounded,
      Tahap.draft => Icons.edit_note_rounded,
      Tahap.approval => Icons.verified_user_rounded,
      Tahap.siapKirim || Tahap.dikirim => Icons.local_shipping_rounded,
      Tahap.lunas => Icons.check_circle_rounded,
      _ => null,
    };
    return Opacity(
      opacity: t == Tahap.lunas || t == Tahap.batal ? 0.8 : 1,
      child: GkCard(
        leaf: true,
        onTap: () => bukaRute(context, 'order:${inv.id}'),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [Expanded(child: DocNumber(inv.nomorInvoice)), Pill(t.label, soft: t.soft, icon: ikon)]),
          const SizedBox(height: 6),
          Text(nama, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
          Text(ringkasBarang(inv.id, angka), style: tMuted),
          if (t != Tahap.batal && t != Tahap.draft && t != Tahap.lunas) ...[
            const SizedBox(height: 12),
            StageTrack(labels: tahapLabels, done: t.done, mini: true),
          ],
          const SizedBox(height: 10),
          Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(rp(inv.totalAkhir), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                Text(keterangan, style: const TextStyle(fontSize: 11, color: GK.muted)),
              ]),
            ),
            if (m != null && t != Tahap.batal) MarginBadge(m),
          ]),
        ]),
      ),
    );
  }
}
