// Layar Notifikasi, tema & tampilan (artboard I-NotifTema).
import 'package:flutter/material.dart';

import '../app.dart';
import '../kit.dart';
import '../nav.dart';

class NotifTemaScreen extends StatefulWidget {
  const NotifTemaScreen({super.key});

  @override
  State<NotifTemaScreen> createState() => _NotifTemaScreenState();
}

class _NotifTemaScreenState extends State<NotifTemaScreen> {
  // Notifikasi switches
  bool _notifJatuhTempo = true;
  bool _notifDp = true;
  bool _notifApproval = true;
  bool _notifStok = true;
  bool _notifTelat = true;
  bool _notifHarian = false;

  bool _teksBesar = false;

  @override
  void initState() {
    super.initState();
    final box = gk.local.box;
    _notifJatuhTempo = (box.get('notif_jatuh_tempo') as bool?) ?? true;
    _notifDp = (box.get('notif_dp') as bool?) ?? true;
    _notifApproval = (box.get('notif_approval') as bool?) ?? true;
    _notifStok = (box.get('notif_stok') as bool?) ?? true;
    _notifTelat = (box.get('notif_telat') as bool?) ?? true;
    _notifHarian = (box.get('notif_harian') as bool?) ?? false;
    _teksBesar = (box.get('app_large_text') as bool?) ?? false;
  }

  Future<void> _setBool(String key, bool val, void Function() update) async {
    await gk.local.box.put(key, val);
    setState(update);
    gk.ubahTampilan();
  }

  @override
  Widget build(BuildContext context) {
    return GkPage(
      title: 'Notifikasi & tampilan',
      back: true,
      children: [
        const SectionHeader('Kirim notifikasi untuk'),
        GkCard(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
          child: Column(
            children: [
              SwitchRow(
                title: 'Hutang & piutang jatuh tempo',
                sub: 'H-1 & hari H · 08.00',
                value: _notifJatuhTempo,
                onChanged: (v) => _setBool('notif_jatuh_tempo', v, () => _notifJatuhTempo = v),
              ),
              const Divider(height: 1),
              SwitchRow(
                title: 'DP / pembayaran masuk',
                value: _notifDp,
                onChanged: (v) => _setBool('notif_dp', v, () => _notifDp = v),
              ),
              const Divider(height: 1),
              SwitchRow(
                title: 'Permintaan persetujuan',
                sub: 'Hanya Owner',
                value: _notifApproval,
                onChanged: (v) => _setBool('notif_approval', v, () => _notifApproval = v),
              ),
              const Divider(height: 1),
              SwitchRow(
                title: 'Stok menipis & habis',
                value: _notifStok,
                onChanged: (v) => _setBool('notif_stok', v, () => _notifStok = v),
              ),
              const Divider(height: 1),
              SwitchRow(
                title: 'Tugas produksi telat',
                value: _notifTelat,
                onChanged: (v) => _setBool('notif_telat', v, () => _notifTelat = v),
              ),
              const Divider(height: 1),
              SwitchRow(
                title: 'Ringkasan harian',
                sub: '17.00',
                value: _notifHarian,
                onChanged: (v) => _setBool('notif_harian', v, () => _notifHarian = v),
              ),
            ],
          ),
        ),

        const SectionHeader('Tampilan'),
        SegmentedTabs<String>(
          items: const [('sistem', 'Ikuti HP'), ('terang', 'Terang'), ('gelap', 'Gelap')],
          value: gk.tema,
          onChanged: (v) async {
            await gk.local.box.put('app_tema', v);
            gk.ubahTampilan();
          },
        ),
        const SizedBox(height: 12),
        GkCard(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
          child: SwitchRow(
            title: 'Ukuran teks besar',
            sub: 'Untuk dibaca di gudang',
            value: _teksBesar,
            onChanged: (v) => _setBool('app_large_text', v, () => _teksBesar = v),
          ),
        ),

        const SectionHeader('Legal'),
        GkCard(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
          child: Column(
            children: [
              GkTile(
                leading: const IconBox(Icons.policy_outlined, soft: Soft.gray),
                title: 'Kebijakan privasi',
                trailing: Icon(Icons.chevron_right_rounded, color: GK.hint),
                onTap: () => bukaRute(context, 'legal:privasi'),
              ),
              const Divider(height: 1),
              GkTile(
                leading: const IconBox(Icons.gavel_rounded, soft: Soft.gray),
                title: 'Syarat & ketentuan',
                trailing: Icon(Icons.chevron_right_rounded, color: GK.hint),
                onTap: () => bukaRute(context, 'legal:syarat'),
              ),
              const Divider(height: 1),
              GkTile(
                leading: const IconBox(Icons.description_outlined, soft: Soft.gray),
                title: 'Lisensi open source',
                trailing: Icon(Icons.chevron_right_rounded, color: GK.hint),
                onTap: () => showLicensePage(
                  context: context,
                  applicationName: 'Indopack Lestari',
                  applicationVersion: 'v3.1.0',
                  applicationLegalese: '© 2026 PT IndoPack Lestari',
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
