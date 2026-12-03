// Layar Backup & data (artboard I-Backup): status backup otomatis, backup sekarang, pulihkan, impor & ekspor.
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';


import '../../core/backup_service.dart';
import '../../core/excel_service.dart';
import '../../core/firestore_sync_manager.dart';
import '../../core/stock_repository.dart';
import '../app.dart';
import '../kit.dart';
import '../nav.dart';
import '../widgets/stitch_exact_components.dart';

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

  Future<void> _hapusCadangan(BackupItem item) async {
    final konfirmasi = await confirmDialog(
      context,
      title: 'Hapus cadangan?',
      message: 'Cadangan ${item.tanggal} (${item.ukuranStr}) akan dihapus permanen dari cloud.',
      yes: 'Hapus',
      danger: true,
      icon: Icons.delete_outline_rounded,
    );
    if (!konfirmasi) return;

    if (!mounted) return;
    setState(() => _busy = true);
    final berhasil = await gk.act<bool>(
      context,
      (r) async {
        await BackupCloud.hapus(item.id);
        return true;
      },
      done: 'Cadangan berhasil dihapus',
    );
    if (mounted) {
      setState(() {
        _busy = false;
        if (berhasil == true) {
          _cadangan.removeWhere((c) => c.id == item.id);
        }
      });
    }
  }

  /// Restock dari Excel (kolom Kode & Qty wajib). Isi supplier bila ini pembelian: totalnya jadi hutang (Kotlin RestockScreen).
  void _imporBarang() {
    final sup = TextEditingController();
    showGkSheet<void>(
      context,
      title: 'Impor barang dari Excel',
      builder: (ctx) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Kolom wajib: Kode Barang dan Qty. Opsional: Nama, Merk, Material, Bottom, Model, Ukuran, Warna, Harga. Barang yang sudah ada ditambah stoknya; kode baru dibuat.', style: tMuted),
        gap10,
        GkField(label: 'Supplier (isi bila ini pembelian → jadi hutang)', controller: sup, white: true),
        const SizedBox(height: 16),
        GkButton('Pilih file .xlsx & impor', icon: Icons.upload_file_rounded, wide: true, onTap: () async {
          final f = await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: const ['xlsx']);
          if (f.isEmpty) return;
          final hasil = parseRestockExcel(await f.first.xFile.readAsBytes(), kataTutup: gk.setelan.kataTutup);
          if (!ctx.mounted || !mounted) return;
          Navigator.pop(ctx);
          final r = await gk.act(context, (r) => r.processExcelRestockRows(f.first.name, hasil.valid, hasil.errors, supplier: sup.text));
          if (r != null && mounted) {
            toast(context, '${r.updatedCount} barang ditambah stok, ${r.createdCount} barang baru${r.errorList.isEmpty ? '' : ', ${r.errorList.length} baris gagal: ${r.errorList.first}'}');
          }
        }),
      ]),
    );
  }

  /// Customer lama dari Master List (.xlsx/.csv): hanya customer baru yang ditambah (ImporMasterList.kt).
  Future<void> _imporCustomer() async {
    final f = await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: const ['xlsx', 'csv']);
    if (f.isEmpty || !mounted) return;
    final daftar = ImporMasterList.bacaCustomer(await f.first.xFile.readAsBytes());
    if (!mounted) return;
    if (daftar.isEmpty) return toast(context, 'Kolom "Customer" tidak ditemukan di file.');
    await gk.act(context, (r) async => r.imporCustomerLama(daftar)).then((n) {
      if (n != null && mounted) toast(context, '$n customer baru ditambahkan (${daftar.length - n} sudah ada).');
    });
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
      under: Wrap(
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
        const StitchSectionHeader('Pulihkan'),
        if (_memuatCadangan)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 20),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (_cadangan.isEmpty)
          StitchCard(
            child: Row(
              children: [
                const IconBox(Icons.cloud_off_rounded, soft: Soft.gray),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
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
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        GkButton(
                          'Pulihkan',
                          kind: BtnKind.text,
                          small: true,
                          onTap: _busy ? null : () => _pulihkan(_cadangan[i]),
                        ),
                        IconButton(
                          icon: const Icon(Icons.delete_outline_rounded, size: 20, color: Colors.grey),
                          tooltip: 'Hapus cadangan ini',
                          onPressed: _busy ? null : () => _hapusCadangan(_cadangan[i]),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),

        // Impor & ekspor
        const StitchSectionHeader('Impor & ekspor'),
        StitchCard(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
          child: Column(
            children: [
              GkTile(
                leading: const IconBox(Icons.upload_file_rounded, soft: Soft.sky),
                title: 'Impor barang dari Excel',
                sub: 'Restock atau pembelian dari file',
                trailing: Icon(Icons.chevron_right_rounded, color: GK.hint),
                onTap: _imporBarang,
              ),
              const Divider(height: 1),
              GkTile(
                leading: const IconBox(Icons.upload_file_rounded, soft: Soft.sky),
                title: 'Impor customer / supplier',
                sub: 'Daftar mitra dari Excel lama',
                trailing: Icon(Icons.chevron_right_rounded, color: GK.hint),
                onTap: _imporCustomer,
              ),
              const Divider(height: 1),
              GkTile(
                leading: const IconBox(Icons.download_rounded, soft: Soft.sky),
                title: 'Ekspor semua data',
                sub: '.xlsx multi-sheet akuntan & master',
                trailing: Icon(Icons.chevron_right_rounded, color: GK.hint),
                onTap: () => bukaRute(context, 'ekspor'),
              ),
            ],
          ),
        ),
        const StitchSectionHeader('Mulai pemakaian'),
        StitchCard(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
          child: GkTile(
            leading: const IconBox(Icons.delete_sweep_outlined, soft: Soft.red),
            title: 'Hapus data uji',
            sub: 'Kosongkan transaksi percobaan di semua HP sebelum dipakai sungguhan',
            trailing: Icon(Icons.chevron_right_rounded, color: GK.hint),
            onTap: _busy ? null : _hapusDataUji,
          ),
        ),
      ],
    );
  }

  /// Owner: hapus data uji di cloud dan di HP ini. HP lain ikut lewat sinyal reset.
  /// Bawaan tanpa backup (sesuai arahan Owner agar riwayat cadangan bersih dari dummy). Opsi backup tetap tersedia via centang.
  Future<void> _hapusDataUji() async {
    var kontak = false, barang = false, buatBackup = false;
    final ketik = TextEditingController();
    final lanjut = await showGkSheet<bool>(
      context,
      title: 'Hapus data uji',
      builder: (ctx) => StatefulBuilder(builder: (ctx, set) {
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Note(
            'Dihapus di semua HP: pesanan, pembayaran, kas, hutang-piutang, jurnal, mutasi & batch stok, produksi, '
            'surat jalan, retur, PO, prospek, penawaran supplier, dan log. Nomor invoice/PO mulai lagi dari 1. '
            'Stok semua barang jadi 0; isi stok awal lewat stock opname. '
            'Tetap: profil usaha, rekening, karyawan, etalase web, akun login.\n'
            'Data uji/dummy dibersihkan langsung tanpa backup agar tidak mengotori riwayat.',
          ),
          gap10,
          CheckRow(
            title: 'Cadangkan ke cloud sebelum hapus (opsional)',
            sub: 'Biarkan tidak dicentang bila data uji tidak perlu disimpan',
            value: buatBackup,
            onChanged: (v) => set(() => buatBackup = v),
          ),
          CheckRow(title: 'Hapus juga customer & supplier', sub: 'Centang bila isinya data uji', value: kontak, onChanged: (v) => set(() => kontak = v)),
          CheckRow(title: 'Hapus juga master barang', sub: 'Biasanya tidak perlu: barang tetap, stoknya jadi 0', value: barang, onChanged: (v) => set(() => barang = v)),
          gap10,
          GkField(label: 'Ketik HAPUS untuk konfirmasi', controller: ketik, white: true),
          const SizedBox(height: 16),
          GkButton('Hapus data uji', wide: true, icon: Icons.delete_sweep_outlined, onTap: () {
            if (ketik.text.trim() == 'HAPUS') {
              Navigator.pop(ctx, true);
            } else {
              toast(ctx, 'Ketik HAPUS dengan huruf besar');
            }
          }),
        ]);
      }),
    );
    if (lanjut != true || !mounted) return;
    setState(() => _busy = true);
    final n = await gk.act<int>(
      context,
      (r) => hapusDataUjiBerurutan(
        backup: buatBackup ? () => BackupCloud.unggah(BackupData.buatZip(gk.local)) : null,
        hapusCloud: () => FirestoreSyncManager.hapusDataUji(kontak: kontak, barang: barang),
        hapusHp: () => gk.db.hapusDataUji(kontak: kontak, barang: barang),
      ),
    );
    if (!mounted) return;
    setState(() => _busy = false);
    if (n != null) {
      toast(context, '$n data uji dihapus.${buatBackup ? ' Backup tersimpan di cloud.' : ' Bersih tanpa backup.'}');
      _muatDaftar();
    }
  }
}

