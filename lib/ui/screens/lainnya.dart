// Lainnya (Stitch 16_hub_lainnya_owner_admin_pusat_modul_pengaturan): hub modul Bento 2-kolom + akun. AkunScreen untuk operator.
import 'package:flutter/material.dart';

import '../../core/akuntansi.dart' show normalTanggal;
import '../../core/tindak_lanjut.dart';
import '../app.dart';
import '../format.dart';
import '../kit.dart';
import '../nav.dart';
import '../widgets.dart';
import '../widgets/stitch_exact_components.dart';
import 'galat_sinkron.dart';

class LainnyaScreen extends StatelessWidget {
  const LainnyaScreen({super.key});

  @override
  Widget build(BuildContext context) => Live(builder: (context) {
        final s = gk.db.store;
        final today = isoTgl(DateTime.now());
        final prospek = s.prospeks.values
            .where((p) => p.tahap != 'Deal' && p.tahap != 'Batal' && p.followUp != null && p.followUp!.compareTo(today) <= 0)
            .length;
        final siapKirim = s.invoices.values.where((i) => gk.repo.siapDikirim(i) || gk.repo.siapSebagian(i)).length;
        final stok = s.products.values.where((p) => !p.isArchived && p.stockQty < p.reorderPoint).length;
        final lewat = s.hutangPiutangs.values
            .where((h) => h.status == 'Belum Lunas' && (h.jatuhTempo ?? '').isNotEmpty && normalTanggal(h.jatuhTempo!).compareTo(today) < 0)
            .length;
        final approval = s.invoices.values.where((i) => i.statusApproval == 'Menunggu Persetujuan').length +
            s.cashflowTransactions.values.where((t) => t.statusApproval == 'Menunggu Persetujuan').length;

        _BentoModule item(String label, IconData ic, Soft soft, String rute, {int badge = 0, bool owner = false}) =>
            _BentoModule(label: label, icon: ic, soft: soft, badge: badge, owner: owner, onTap: () => bukaRute(context, rute));

        return Scaffold(
          backgroundColor: GK.ground,
          body: SafeArea(
            bottom: false,
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 768),
                child: Column(
                  children: [
                    _HubTopBar(
                      title: 'Pusat Modul & Pengaturan',
                      subtitle: 'PT IndoPack Lestari · ${gk.peranLabel}',
                      onSettings: () => bukaRute(context, 'pengaturan'),
                    ),
                    Expanded(
                      child: ListView(
                        padding: const EdgeInsets.fromLTRB(16, 14, 16, 120),
                        children: [
                          const KartuAkun(),
                          if (!gk.isOperator) ...[
                            const SizedBox(height: 12),
                            // Stitch 16: Banner Crimson Asisten Administrasi AI
                            Container(
                              padding: const EdgeInsets.all(15),
                              decoration: BoxDecoration(
                                gradient: const LinearGradient(
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                  colors: [Color(0xFF9B0B24), Color(0xFF7F091D)],
                                ),
                                borderRadius: BorderRadius.circular(20),
                                boxShadow: const [BoxShadow(color: Color(0x28991B1B), blurRadius: 16, offset: Offset(0, 6))],
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Container(
                                        width: 36,
                                        height: 36,
                                        decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.16), shape: BoxShape.circle),
                                        child: const Icon(Icons.auto_awesome_rounded, size: 18, color: Colors.white),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            const Text(
                                              'Asisten Administrasi AI',
                                              style: TextStyle(fontFamily: GK.font, fontSize: 13.5, fontWeight: FontWeight.w800, color: Colors.white),
                                            ),
                                            const SizedBox(height: 2),
                                            Text(
                                              'Tanya omzet, cek stok FIFO, atau draf tagihan otomatis',
                                              style: TextStyle(fontFamily: GK.font, fontSize: 11.5, color: Colors.white.withValues(alpha: 0.85)),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 10),
                                  Align(
                                    alignment: Alignment.centerRight,
                                    child: InkWell(
                                      onTap: () => bukaRute(context, 'asisten_ai'),
                                      borderRadius: BorderRadius.circular(999),
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
                                        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(999)),
                                        child: const Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Text('Buka Chat', style: TextStyle(fontFamily: GK.font, fontSize: 11.5, fontWeight: FontWeight.w800, color: Color(0xFF9B0B24))),
                                            SizedBox(width: 5),
                                            Icon(Icons.arrow_forward_rounded, size: 14, color: Color(0xFF9B0B24)),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                          const SizedBox(height: 16),
                          _SectionTitle('Penjualan & CRM'),
                          const SizedBox(height: 8),
                          _BentoGrid2(items: [
                            item('Data Customer & Kontrak', Icons.groups_rounded, Soft.red, 'customers'),
                            item('Penawaran & Prospek', Icons.filter_alt_rounded, Soft.amber, 'prospek', badge: prospek),
                            item('Surat Jalan & Volumetrik', Icons.local_shipping_rounded, Soft.sky, 'surat_jalan', badge: siapKirim),
                            item('Etalase Mitra Web', Icons.storefront_outlined, Soft.ok, 'etalase'),
                            item('Tindak Lanjut Tagihan', Icons.task_alt_rounded, Soft.red, 'tindak_lanjut',
                                badge: gk.repo.antreanTagih().length + gk.repo.tugasJatuhTempo()),
                          ]),
                          const SizedBox(height: 16),
                          _SectionTitle('Gudang & Pengadaan'),
                          const SizedBox(height: 8),
                          _BentoGrid2(items: [
                            item('Stok Gudang FIFO', Icons.inventory_2_rounded, Soft.ok, 'stock', badge: stok),
                            item('PO Supplier & Restock', Icons.shopping_cart_rounded, Soft.red, 'stock/restock'),
                            item('Direktori Supplier', Icons.store_mall_directory_rounded, Soft.sky, 'suppliers'),
                            item('Stok Opname Fisik', Icons.fact_check_rounded, Soft.amber, 'opname'),
                            item('Master List & HPP', Icons.account_tree_rounded, Soft.gray, 'master_list'),
                            item('Sisa Sablon (Remnant)', Icons.layers_rounded, Soft.amber, 'sisa_sablon'),
                          ]),
                          const SizedBox(height: 16),
                          _SectionTitle('Keuangan & Laporan'),
                          const SizedBox(height: 8),
                          _BentoGrid2(items: [
                            item('Arus Kas & Multi-Bank', Icons.account_balance_wallet_rounded, Soft.ok, 'cashflow'),
                            item('Piutang, Hutang & PPN', Icons.request_quote_outlined, Soft.amber, 'hutang_piutang', badge: lewat),
                            item('Rekonsiliasi Bank', Icons.account_balance_rounded, Soft.gray, 'rekonsiliasi'),
                            item('Laporan & Analitik', Icons.insights_rounded, Soft.sky, 'laporan'),
                            item('Laba Rugi & Neraca', Icons.bar_chart_rounded, Soft.sky, 'laba_rugi'),
                            item('Penggajian & Slip WA', Icons.badge_rounded, Soft.ok, 'gaji'),
                          ]),
                          const SizedBox(height: 16),
                          _SectionTitle('Sistem & Kontrol Owner'),
                          const SizedBox(height: 8),
                          _BentoGrid2(items: [
                            if (gk.isOwner)
                              item('Pusat Persetujuan', Icons.verified_user_rounded, Soft.red, 'approvals', badge: approval, owner: true),
                            item('Kunci Periode & Ekspor', Icons.lock_rounded, Soft.red, 'kunci_periode'),
                            item('Log Aktivitas & Audit', Icons.history_rounded, Soft.gray, 'log'),
                            item('Pengaturan & Staf', Icons.settings_rounded, Soft.gray, 'pengaturan'),
                          ]),
                          const SizedBox(height: 18),
                          _LogoutPillButton(onTap: () => _konfirmasiKeluar(context)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      });
}

class _HubTopBar extends StatelessWidget {
  const _HubTopBar({required this.title, required this.subtitle, this.onSettings});
  final String title;
  final String subtitle;
  final VoidCallback? onSettings;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minHeight: 64),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: GK.surface,
        border: Border(bottom: BorderSide(color: GK.line)),
      ),
      child: Row(
        children: [
          const StitchLogoAvatar(size: 40),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontFamily: GK.font, fontSize: 16, fontWeight: FontWeight.w700, color: GK.ink),
                ),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w500, color: GK.muted),
                ),
              ],
            ),
          ),
          if (onSettings != null)
            IconButton(
              tooltip: 'Pengaturan',
              onPressed: onSettings,
              style: IconButton.styleFrom(
                backgroundColor: GK.segBg,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: BorderSide(color: GK.line),
                ),
              ),
              icon: Icon(Icons.settings_outlined, size: 20, color: GK.ink),
            ),
        ],
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2),
        child: Text(
          text,
          style: TextStyle(fontFamily: GK.font, fontSize: 14, fontWeight: FontWeight.w700, color: GK.ink),
        ),
      );
}

class _BentoModule {
  const _BentoModule({
    required this.label,
    required this.icon,
    required this.soft,
    required this.onTap,
    this.badge = 0,
    this.owner = false,
  });

  final String label;
  final IconData icon;
  final Soft soft;
  final VoidCallback onTap;
  final int badge;
  final bool owner;
}

class _BentoGrid2 extends StatelessWidget {
  const _BentoGrid2({required this.items});
  final List<_BentoModule> items;

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];
    for (var i = 0; i < items.length; i += 2) {
      final left = items[i];
      final right = i + 1 < items.length ? items[i + 1] : null;
      if (i > 0) rows.add(const SizedBox(height: 10));
      rows.add(
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: _BentoModuleCard(item: left)),
              const SizedBox(width: 10),
              Expanded(child: right != null ? _BentoModuleCard(item: right) : const SizedBox.shrink()),
            ],
          ),
        ),
      );
    }
    return Column(children: rows);
  }
}

class _BentoModuleCard extends StatelessWidget {
  const _BentoModuleCard({required this.item});
  final _BentoModule item;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: GK.surface,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: item.onTap,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: GK.line),
            boxShadow: const [BoxShadow(color: Color(0x0A0F172A), offset: Offset(0, 4), blurRadius: 12)],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: item.soft.bg,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(item.icon, size: 20, color: item.soft.fg),
                  ),
                  if (item.badge > 0)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                      decoration: BoxDecoration(
                        color: GK.red,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        item.badge > 99 ? '99+' : '${item.badge}',
                        style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w700),
                      ),
                    )
                  else if (item.owner)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: GK.redSoft,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        'Owner',
                        style: TextStyle(color: GK.red, fontSize: 10, fontWeight: FontWeight.w700),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                item.label,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: GK.font,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  height: 1.3,
                  color: GK.ink,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LogoutPillButton extends StatelessWidget {
  const _LogoutPillButton({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 48,
      width: double.infinity,
      child: OutlinedButton.icon(
        onPressed: onTap,
        icon: Icon(Icons.logout_rounded, size: 18, color: GK.red),
        label: Text(
          'Keluar dari Akun',
          style: TextStyle(fontFamily: GK.font, fontSize: 14, fontWeight: FontWeight.w700, color: GK.red),
        ),
        style: OutlinedButton.styleFrom(
          backgroundColor: GK.redSoft,
          side: BorderSide(color: GK.red.withValues(alpha: 0.25)),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        ),
      ),
    );
  }
}

Future<void> _konfirmasiKeluar(BuildContext context) async {
  final ya = await confirmDialog(
    context,
    title: 'Keluar dari akun?',
    message: 'Data tetap tersimpan di HP ini dan di cloud. Masuk lagi untuk melanjutkan.',
    yes: 'Keluar',
    icon: Icons.logout_rounded,
  );
  if (ya) await gk.signOut();
}

class KartuAkun extends StatelessWidget {
  const KartuAkun({super.key});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: GK.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: GK.line),
          boxShadow: const [BoxShadow(color: Color(0x0A0F172A), offset: Offset(0, 4), blurRadius: 12)],
        ),
        child: Row(
          children: [
            Monogram(gk.namaPanggil, tone: Tone.ink),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          gk.namaPanggil.isNotEmpty ? gk.namaPanggil : gk.email,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontFamily: GK.font, fontSize: 15, fontWeight: FontWeight.w700, color: GK.ink),
                        ),
                      ),
                      const SizedBox(width: 8),
                      if (gk.isOwner) const OwnerTag() else Pill(gk.peranLabel, soft: Soft.ok),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    gk.email,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 11, color: GK.muted),
                  ),
                  if (gk.syncState == SyncState.gagal) ...[
                    const SizedBox(height: 6),
                    const StatusSinkron(),
                  ],
                ],
              ),
            ),
            IconButton(
              tooltip: 'Keluar',
              onPressed: () => _konfirmasiKeluar(context),
              icon: Icon(Icons.logout_rounded, size: 20, color: GK.red),
            ),
          ],
        ),
      );
}

/// Tab Akun untuk operator.
class AkunScreen extends StatelessWidget {
  const AkunScreen({super.key});

  @override
  Widget build(BuildContext context) => Live(
        builder: (context) => Scaffold(
          backgroundColor: GK.ground,
          body: SafeArea(
            bottom: false,
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 768),
                child: Column(
                  children: [
                    _HubTopBar(
                      title: 'Profil Staf & Akun',
                      subtitle: '${gk.peranLabel} · PT IndoPack Lestari',
                    ),
                    Expanded(
                      child: ListView(
                        padding: const EdgeInsets.fromLTRB(16, 14, 16, 120),
                        children: [
                          const KartuAkun(),
                          gap14,
                          const Note('Operator melihat tugas & jadwal produksi saja. Harga dan uang hanya untuk Admin & Owner.'),
                          const SizedBox(height: 18),
                          _LogoutPillButton(onTap: () => _konfirmasiKeluar(context)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
}
