// Pengaturan yang di app Kotlin disimpan per HP (SharedPreferences): opsi sablon, warna, catatan invoice.
// 1:1 dengan StitchDesignTokens.kt & InvoiceTemplateSettings.kt.
import 'package:hive_ce/hive.dart';

import 'excel_service.dart' show kataTutupBawaan;

class OpsiSablon {
  const OpsiSablon(this.nama, {this.aktif = true, this.hex = ''});
  final String nama;
  final bool aktif;
  final String hex;

  Map<String, Object?> toMap() => {'nama': nama, 'aktif': aktif, 'hex': hex};
  factory OpsiSablon.fromMap(Map<dynamic, dynamic> m) =>
      OpsiSablon(m['nama'] as String, aktif: (m['aktif'] as bool?) ?? true, hex: (m['hex'] as String?) ?? '');
}

class PengaturanLokal {
  PengaturanLokal(this._box);
  final Box<dynamic> _box;

  static const _cetakBawaan = [
    OpsiSablon('Polos'),
    OpsiSablon('Sablon 1 Warna'),
    OpsiSablon('Sablon 2 Warna', aktif: false),
    OpsiSablon('Sablon Gold Foil'),
  ];
  static const _warnaBawaan = [
    OpsiSablon('Merah', hex: '#B61722'),
    OpsiSablon('Hitam', hex: '#000000'),
    OpsiSablon('Putih', hex: '#FFFFFF'),
    OpsiSablon('Emas', hex: '#D4AF37'),
  ];

  static const catatanBawaan = [
    'Pengerjaan akan dilakukan setelah Down Payment dikonfirmasi.',
    'Pengerjaan akan dilakukan dalam waktu 3-4 hari.',
    'Sisa tagihan harus dikirimkan setelah barang diterima.',
  ];

  List<OpsiSablon> _baca(String key, List<OpsiSablon> bawaan) {
    final raw = _box.get(key);
    if (raw is List && raw.isNotEmpty) return raw.map((m) => OpsiSablon.fromMap(m as Map)).toList();
    return bawaan;
  }

  List<OpsiSablon> get opsiCetak => _baca('print_options', _cetakBawaan);
  List<OpsiSablon> get opsiWarna => _baca('color_options', _warnaBawaan);

  Future<void> simpanCetak(List<OpsiSablon> l) => _box.put('print_options', l.map((o) => o.toMap()).toList());
  Future<void> simpanWarna(List<OpsiSablon> l) => _box.put('color_options', l.map((o) => o.toMap()).toList());

  /// Tambah warna baru (aktif) bila belum ada; dipakai "Warna baru" di form invoice.
  Future<void> tambahWarna(String nama, {String hex = ''}) async {
    final l = opsiWarna;
    if (l.any((o) => o.nama.toLowerCase() == nama.trim().toLowerCase())) return;
    await simpanWarna([...l, OpsiSablon(nama.trim(), hex: hex)]);
  }

  /// Catatan bawaan invoice, satu per baris (urutan dari Pengaturan).
  List<String> get catatan {
    final raw = _box.get('invoice_notes');
    if (raw is List && raw.isNotEmpty) return raw.cast<String>();
    return catatanBawaan;
  }

  Future<void> simpanCatatan(List<String> l) => _box.put('invoice_notes', l);

  /// Kata kunci barang tutup untuk impor Excel & "Kategorikan ulang".
  List<String> get kataTutup {
    final raw = _box.get('tutup_keywords');
    if (raw is List && raw.isNotEmpty) return raw.cast<String>();
    return kataTutupBawaan;
  }

  Future<void> simpanKataTutup(List<String> l) => _box.put('tutup_keywords', l);

  /// Catatan waktu backup terakhir yang ditampilkan di menu Backup & Data.
  String? get lastBackupTimestamp => _box.get('last_backup_timestamp') as String?;
  Future<void> simpanLastBackup(String ts) => _box.put('last_backup_timestamp', ts);

  /// Status saklar backup otomatis tiap malam.
  bool get autoBackupDaily => (_box.get('auto_backup_daily') as bool?) ?? true;
  Future<void> setAutoBackupDaily(bool v) => _box.put('auto_backup_daily', v);

  /// Status saklar salin ke cloud / drive.
  bool get backupCloudEnabled => (_box.get('backup_cloud_enabled') as bool?) ?? true;
  Future<void> setBackupCloudEnabled(bool v) => _box.put('backup_cloud_enabled', v);
}
