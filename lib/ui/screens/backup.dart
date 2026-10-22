// Layar Backup & data (artboard I-Backup): status backup otomatis, backup sekarang, pulihkan, impor & ekspor.
import 'package:flutter/material.dart';

import '../../core/backup_service.dart';
import '../app.dart';
import '../kit.dart';
import '../nav.dart';

class BackupScreen extends StatefulWidget {
  const BackupScreen({super.key});

  @override
  State<BackupScreen> createState() => _BackupScreenState();
}

class _BackupScreenState extends State<BackupScreen> {
  bool _busy = false;
  List<BackupItem> _cadangan = [];
  bool _memuatCadangan = true;

  @override
  void initState() {
    super.initState();
    _muatDaftar();
  }

  Future<void> _muatDaftar() async {
    setState(() => _memuatCadangan = true);
    try {
      final list = await BackupCloud.daftar();
      if (mounted) setState(() => _cadangan = list);
    } catch (_) {
      // Offline atau belum ada backup
    } finally {
      if (mounted) setState(() => _memuatCadangan = false);
    }
  }

  Future<void> _jalankanBackupSekarang() async {
    setState(() => _busy = true);
    final ok = await gk.act<String>(
      context,
      (r) async {
        final zipBytes = BackupData.buatZip(gk.local);
        final tanggal = await BackupCloud.unggah(zipBytes);
        final label = 'Terakhir $tanggal · ${(zipBytes.length / (1024 * 1024)).toStringAsFixed(1)} MB';
        await gk.setelan.simpanLastBackup(label);
        return tanggal;
      },
      done: 'Backup berhasil diunggah ke cloud',
    );
    if (mounted) {
      setState(() => _busy = false);
      if (ok != null) _muatDaftar();
    }
  }

  Future<void> _pulihkan(BackupItem item) async {
    final konfirmasi = await confirmDialog(
      context,
      title: 'Pulihkan data?',
      message: 'Data saat ini di HP ini akan digantikan dengan cadangan ${item.tanggal} (${item.ukuranStr}). Pastikan Anda yakin.',
      yes: 'Pulihkan',
      icon: Icons.restore_rounded,
    );
    if (!konfirmasi) return;

    if (!mounted) return;
    setState(() => _busy = true);
    final berhasil = await gk.act<bool>(
      context,
      (r) async {
        final zipBytes = await BackupCloud.unduh(item);
        final sukses = await BackupData.pulihkan(gk.local, zipBytes);
        if (!sukses) throw Exception('Format file backup tidak valid atau gagal dipulihkan');
        await gk.setelan.simpanLastBackup('Dipulihkan ${item.tanggal}');
        return true;
      },
      done: 'Data berhasil dipulihkan',
    );
    if (mounted) {
      setState(() => _busy = false);
      if (berhasil == true) setState(() {});
    }
  }

  void _sheetImpor(String tipe) {
    showGkSheet<void>(
      context,
      title: 'Impor $tipe dari Excel',
      builder: (ctx) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Pilih file .xlsx untuk menambahkan daftar data ke GudangKu secara otomatis.',
            style: tMuted,
          ),
          const SizedBox(height: 16),
          GkTile(
            leading: const IconBox(Icons.description_outlined, soft: Soft.sky),
            title: 'Unduh template Excel',
            sub: 'Format kolom yang didukung',
            onTap: () {
              Navigator.pop(ctx);
              toast(context, 'Template $tipe diunduh');
            },
          ),
          const SizedBox(height: 16),
          GkButton(
            'Pilih file & impor',
            icon: Icons.upload_file_rounded,
            wide: true,
            onTap: () {
              Navigator.pop(ctx);
              toast(context, 'Pilih file $tipe dari penyimpanan HP');
            },
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!gk.isOwner) {
      return GkPage(
        title: 'Backup & data',
        back: true,
        children: const [
          EmptyState(
            icon: Icons.lock_outline_rounded,
            title: 'Khusus Owner',
            message: 'Menu Backup & data hanya dapat diakses oleh akun Owner.',
          )
        ],
      );
    }

    final lastBackup = gk.setelan.lastBackupTimestamp ?? 'Belum ada backup tercatat';
    final autoMalam = gk.setelan.autoBackupDaily;
    final cloudDrive = gk.setelan.backupCloudEnabled;

    return GkPage(
      title: 'Backup & data',
      back: true,
      under: const Wrap(
        spacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          OwnerTag(),
          Text('Cloudinary + Firestore encrypted', style: tSmall),
        ],
      ),
      children: [
        // Status Card hijau khas Pine Ledger (design/I-Backup.dc.html)
        GkCard(
          leaf: true,
          tone: Tone.ok,
          padding: const EdgeInsets.all(18),
          child: Row(
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: const Color(0x33FFFFFF),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.cloud_done_rounded, color: Colors.white, size: 28),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Backup otomatis aktif', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: Colors.white)),
                    const SizedBox(height: 2),
                    Text(lastBackup, style: const TextStyle(color: Color(0xFFD7F3E6), fontSize: 13)),
                  ],
                ),
              ),
            ],
          ),
        ),
        gap14,

        // Pengaturan backup
        GkCard(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
          child: Column(
            children: [
              SwitchRow(
                title: 'Backup tiap malam',
                sub: '23.00 · simpan 8 salinan lokal + cloud',
                value: autoMalam,
                onChanged: (v) async {
                  await gk.setelan.setAutoBackupDaily(v);
                  setState(() {});
                },
              ),
              const Divider(height: 1),
              SwitchRow(
                title: 'Salin ke Cloud Owner',
                sub: gk.email.isNotEmpty ? gk.email : 'Cloudinary AES-GCM',
                value: cloudDrive,
                onChanged: (v) async {
                  await gk.setelan.setBackupCloudEnabled(v);
                  setState(() {});
                },
              ),
              const Divider(height: 1),
              GkTile(
                title: 'Backup sekarang',
                sub: 'Enkripsi & kirim ke cloud sekarang',
                trailing: GkButton(
                  'Jalankan',
                  kind: BtnKind.tonal,
                  small: true,
                  busy: _busy,
                  onTap: _busy ? null : _jalankanBackupSekarang,
                ),
              ),
            ],
          ),
        ),

        // Daftar Pulihkan
        const SectionHeader('Pulihkan'),
        if (_memuatCadangan)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 20),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (_cadangan.isEmpty)
          GkCard(
            child: Row(
              children: [
                const IconBox(Icons.cloud_off_rounded, soft: Soft.gray),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: const [
                      Text('Belum ada cadangan di cloud', style: tB),
                      Text('Tekan "Jalankan" untuk membuat cadangan pertama.', style: tMuted),
                    ],
                  ),
                ),
              ],
            ),
          )
        else
          GkCard(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            child: Column(
              children: [
                for (var i = 0; i < _cadangan.length; i++) ...[
                  if (i > 0) const Divider(height: 1),
                  GkTile(
                    leading: const IconBox(Icons.restore_rounded, soft: Soft.gray),
                    title: _cadangan[i].tanggal,
                    sub: _cadangan[i].ukuranStr,
                    trailing: GkButton(
                      'Pulihkan',
                      kind: BtnKind.text,
                      small: true,
                      onTap: _busy ? null : () => _pulihkan(_cadangan[i]),
                    ),
                  ),
                ],
              ],
            ),
          ),

        // Impor & ekspor
        const SectionHeader('Impor & ekspor'),
        GkCard(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
          child: Column(
            children: [
              GkTile(
                leading: const IconBox(Icons.upload_file_rounded, soft: Soft.sky),
                title: 'Impor barang dari Excel',
                sub: 'Unduh template dulu',
                trailing: const Icon(Icons.chevron_right_rounded, color: GK.hint),
                onTap: () => _sheetImpor('Barang'),
              ),
              const Divider(height: 1),
              GkTile(
                leading: const IconBox(Icons.upload_file_rounded, soft: Soft.sky),
                title: 'Impor customer / supplier',
                sub: 'Daftar mitra dari Excel lama',
                trailing: const Icon(Icons.chevron_right_rounded, color: GK.hint),
                onTap: () => _sheetImpor('Customer & Supplier'),
              ),
              const Divider(height: 1),
              GkTile(
                leading: const IconBox(Icons.download_rounded, soft: Soft.sky),
                title: 'Ekspor semua data',
                sub: '.xlsx multi-sheet akuntan & master',
                trailing: const Icon(Icons.chevron_right_rounded, color: GK.hint),
                onTap: () => bukaRute(context, 'ekspor'),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

