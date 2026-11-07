// Lainnya (artboard B-Lainnya): hub semua menu + akun. AkunScreen untuk operator.
import 'package:flutter/material.dart';

import '../../core/akuntansi.dart' show normalTanggal;
import '../../core/tindak_lanjut.dart';
import '../app.dart';
import '../format.dart';
import '../kit.dart';
import '../nav.dart';
import '../widgets.dart';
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

        MenuTile t(String label, IconData ic, Tone tone, String rute, {int badge = 0, bool owner = false}) =>
            MenuTile(label: label, icon: ic, tone: tone, badge: badge, owner: owner, onTap: () => bukaRute(context, rute));

        return GkPage(
          title: 'Lainnya',
          subtitle: 'Semua menu IndoPack Lestari',
          actions: [GkIconButton(icon: Icons.settings_outlined, label: 'Pengaturan', onTap: () => bukaRute(context, 'pengaturan'))],
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 120),
          children: [
            const KartuAkun(),
            const SectionHeader('Penjualan'),
            MenuGrid(children: [
              t('Customer', Icons.groups_rounded, Tone.ok, 'customers'),
              t('Prospek', Icons.filter_alt_rounded, Tone.sky, 'prospek', badge: prospek),
              t('Surat jalan', Icons.local_shipping_rounded, Tone.red, 'surat_jalan', badge: siapKirim),
            ]),
            const SectionHeader('Barang & pembelian'),
            MenuGrid(children: [
              t('Stok', Icons.inventory_2_rounded, Tone.ok, 'stock', badge: stok),
              t('Etalase Web', Icons.storefront_outlined, Tone.ok, 'etalase'),
              t('Restock', Icons.shopping_cart_rounded, Tone.red, 'stock/restock'),
              t('Supplier', Icons.storefront_rounded, Tone.sky, 'suppliers'),
              t('Stok opname', Icons.fact_check_rounded, Tone.amber, 'opname'),
              t('Master List', Icons.account_tree_rounded, Tone.ink, 'master_list'),
              t('Sisa sablon', Icons.layers_rounded, Tone.amber, 'sisa_sablon'),
            ]),
            const SectionHeader('Uang & laporan'),
            MenuGrid(children: [
              t('Cashflow', Icons.account_balance_wallet_rounded, Tone.ink, 'cashflow'),
              t('Hutang Piutang', Icons.request_quote_outlined, Tone.amber, 'hutang_piutang', badge: lewat),
              t('Tindak lanjut', Icons.task_alt_rounded, Tone.red, 'tindak_lanjut', badge: gk.repo.antreanTagih().length + gk.repo.tugasJatuhTempo()),
              t('Laporan', Icons.insights_rounded, Tone.sky, 'laporan'),
            ]),
            const SectionHeader('Sistem'),
            MenuGrid(children: [
              if (gk.isOwner) t('Persetujuan', Icons.verified_user_rounded, Tone.red, 'approvals', badge: approval, owner: true),
              t('Log aktivitas', Icons.history_rounded, Tone.ink, 'log'),
              t('Pengaturan', Icons.settings_rounded, Tone.ink, 'pengaturan'),
            ]),
          ],
        );
      });
}

class KartuAkun extends StatelessWidget {
  const KartuAkun({super.key});

  @override
  Widget build(BuildContext context) => GkCard(
        child: Row(children: [
          Monogram(gk.namaPanggil, tone: Tone.ink),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(gk.email, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700), overflow: TextOverflow.ellipsis),
              const SizedBox(height: 4),
              Wrap(spacing: 6, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                if (gk.isOwner) const OwnerTag() else Pill(gk.peranLabel, soft: Soft.gray),
                const StatusSinkron(),
              ]),
            ]),
          ),
          GkButton('Keluar', kind: BtnKind.text, onTap: () async {
            final ya = await confirmDialog(
              context,
              title: 'Keluar dari akun?',
              message: 'Data tetap tersimpan di HP ini dan di cloud. Masuk lagi untuk melanjutkan.',
              yes: 'Keluar',
              icon: Icons.logout_rounded,
            );
            if (ya) await gk.signOut();
          }),
        ]),
      );
}

/// Tab Akun untuk operator.
class AkunScreen extends StatelessWidget {
  const AkunScreen({super.key});

  @override
  Widget build(BuildContext context) => Live(
        builder: (context) => GkPage(
          title: 'Akun',
          subtitle: gk.peranLabel,
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 120),
          children: [
            const KartuAkun(),
            gap14,
            const Note('Operator melihat tugas & jadwal produksi saja. Harga dan uang hanya untuk Admin & Owner.'),
          ],
        ),
      );
}
