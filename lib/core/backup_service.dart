import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cryptography/cryptography.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:http/http.dart' as http;

import 'helpers.dart';
import 'local_db.dart';

/// Item cadangan yang tercatat di Firestore koleksi 'backup'.
class BackupItem {
  const BackupItem({
    required this.id,
    required this.tanggal,
    required this.url,
    required this.ukuran,
    required this.dibuat,
  });

  final String id;
  final String tanggal;
  final String url;
  final int ukuran;
  final int dibuat;

  String get ukuranStr {
    if (ukuran < 1024) return '$ukuran B';
    if (ukuran < 1024 * 1024) return '${(ukuran / 1024).toStringAsFixed(1)} KB';
    return '${(ukuran / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
}

/// Enkripsi AES-GCM 256-bit identik dengan Java/Kotlin:
/// Format: IV (12 byte) + Ciphertext + Tag (16 byte).
class BackupEncryption {
  static final _algorithm = AesGcm.with256bits();

  /// Enkripsi data dengan kunci 32-byte AES.
  static Future<Uint8List> encrypt(Uint8List data, List<int> keyBytes) async {
    if (keyBytes.length != 32) {
      throw ArgumentError('Kunci AES-256 harus tepat 32 byte (diberikan: ${keyBytes.length})');
    }
    final secretKey = SecretKey(keyBytes);
    final secretBox = await _algorithm.encrypt(data, secretKey: secretKey);
    final result = Uint8List(12 + secretBox.cipherText.length + secretBox.mac.bytes.length);
    result.setRange(0, 12, secretBox.nonce);
    result.setRange(12, 12 + secretBox.cipherText.length, secretBox.cipherText);
    result.setRange(12 + secretBox.cipherText.length, result.length, secretBox.mac.bytes);
    return result;
  }

  /// Dekripsi data terenkripsi. Melempar Exception jika data dirusak (tampered) atau kunci salah.
  static Future<Uint8List> decrypt(Uint8List encrypted, List<int> keyBytes) async {
    if (encrypted.length < 12 + 16) {
      throw ArgumentError('File backup rusak atau terlalu pendek');
    }
    if (keyBytes.length != 32) {
      throw ArgumentError('Kunci AES-256 harus tepat 32 byte (diberikan: ${keyBytes.length})');
    }
    final nonce = encrypted.sublist(0, 12);
    final cipherText = encrypted.sublist(12, encrypted.length - 16);
    final macBytes = encrypted.sublist(encrypted.length - 16);
    final secretBox = SecretBox(cipherText, nonce: nonce, mac: Mac(macBytes));
    final secretKey = SecretKey(keyBytes);
    final clearText = await _algorithm.decrypt(secretBox, secretKey: secretKey);
    return Uint8List.fromList(clearText);
  }
}

/// Format ZIP cadangan, pencegahan Zip Slip, dan parsing entry.
class BackupHelper {
  static const mediaFolders = ['receipts', 'payments', 'surat_jalan', 'cashflow', 'transfers'];

  /// Buat ZIP yang memuat database/data JSON dan foto-foto media.
  static Uint8List writeBackupToZip({
    Map<String, dynamic>? jsonData,
    Uint8List? dbBytes,
    Map<String, Uint8List>? mediaFiles,
  }) {
    final archive = Archive();

    // 1. Sertakan data JSON dari LocalDb
    if (jsonData != null) {
      final jsonStr = jsonEncode(jsonData);
      final jsonBytes = utf8.encode(jsonStr);
      archive.addFile(ArchiveFile('gudangku_data.json', jsonBytes.length, jsonBytes));
    }

    // 2. Sertakan SQLite DB (kompatibilitas dengan app Kotlin Room DB)
    if (dbBytes != null && dbBytes.isNotEmpty) {
      archive.addFile(ArchiveFile('indopack_gudang.db', dbBytes.length, dbBytes));
    }
    // Sengaja TANPA file indopack_gudang.db palsu: app Kotlin akan menimpa database Room-nya dengan file itu.
    // Tanpa file .db, validator Kotlin menolak backup Flutter, jadi data Kotlin aman.

    // 3. Sertakan file media
    if (mediaFiles != null) {
      for (final entry in mediaFiles.entries) {
        final path = entry.key;
        final bytes = entry.value;
        if (bytes.isNotEmpty) {
          archive.addFile(ArchiveFile(path, bytes.length, bytes));
        }
      }
    }

    final encoded = ZipEncoder().encode(archive);
    return Uint8List.fromList(encoded);
  }

  /// Validasi file ZIP cadangan: tolak Zip Slip dan pastikan ada database/data.
  static bool validateBackupStream(Uint8List zipBytes) {
    try {
      final archive = ZipDecoder().decodeBytes(zipBytes);
      var hasDb = false;

      for (final file in archive.files) {
        final name = file.name;
        // Tolak jika terindikasi Zip Slip atau format anomali
        if (name.contains('..') || name.startsWith('/') || name.startsWith(r'\')) {
          return false;
        }
        if (name == 'indopack_gudang.db' ||
            name.endsWith('/indopack_gudang.db') ||
            name == 'gudangku_data.json') {
          hasDb = true;
        }
      }
      return hasDb;
    } catch (_) {
      return false;
    }
  }

  /// Ekstraksi file ZIP cadangan dengan pencegahan Zip Slip.
  static ({
    Map<String, dynamic>? data,
    Uint8List? dbBytes,
    Map<String, Uint8List> mediaFiles,
  }) extractBackup(Uint8List zipBytes) {
    final archive = ZipDecoder().decodeBytes(zipBytes);
    Map<String, dynamic>? jsonData;
    Uint8List? dbBytes;
    final media = <String, Uint8List>{};

    for (final file in archive.files) {
      if (!file.isFile) continue;
      final name = file.name;

      // Proteksi Zip Slip
      if (name.contains('..') || name.startsWith('/') || name.startsWith(r'\')) {
        continue;
      }

      final content = file.content as List<int>;
      final bytes = Uint8List.fromList(content);

      if (name == 'gudangku_data.json') {
        try {
          jsonData = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>?;
        } catch (e) {
          debugPrint('gudangku_data.json rusak: $e');
        }
      } else if (name == 'indopack_gudang.db' || name.endsWith('/indopack_gudang.db')) {
        dbBytes = bytes;
      } else {
        final match = mediaFolders.any((f) => name.startsWith('$f/'));
        if (match) {
          media[name] = bytes;
        }
      }
    }

    return (data: jsonData, dbBytes: dbBytes, mediaFiles: media);
  }
}

/// Urutan hapus data uji: backup (opsional), hapus di cloud, baru hapus di HP. Langkah yang gagal menghentikan semuanya:
/// bila backup gagal tidak ada yang dihapus, dan HP tidak dikosongkan selama cloud masih berisi (sinkron akan mengisinya lagi).
/// Bila [backup] null (mis. hapus data uji/dummy tanpa disimpan), langkah backup langsung dilewati.
Future<int> hapusDataUjiBerurutan({
  Future<void> Function()? backup,
  required Future<int> Function() hapusCloud,
  required void Function() hapusHp,
}) async {
  if (backup != null) {
    await backup();
  }
  final n = await hapusCloud();
  hapusHp();
  return n;
}

/// Backup ke Cloudinary terenkripsi dengan kunci di Firestore.
/// Tanpa ekstensi: Cloudinary menolak file .bin ("resources with extension bin are not allowed").
String namaFileBackup(int timestamp) => 'backup_indopack_$timestamp';

class BackupCloud {
  static const uploadUrl = 'https://api.cloudinary.com/v1_1/kznivbf4/raw/upload';
  static const uploadPreset = 'indopack_upload';
  static const maxBytes = 9500000; // 9.5 MB limit Cloudinary raw upload gratis

  static FirebaseFirestore get _firestore => FirebaseFirestore.instance;

  /// Ambil kunci AES-256 dari Firestore `system/kunci_backup`.
  /// Jika belum ada, buat kunci 32-byte baru dan simpan.
  static Future<Uint8List> kunci() async {
    final ref = _firestore.collection('system').doc('kunci_backup');
    final snap = await ref.get();
    final tersimpan = snap.data()?['kunci'] as String?;
    if (tersimpan != null && tersimpan.isNotEmpty) {
      return base64Decode(tersimpan);
    }

    final rng = Random.secure();
    final bytes = Uint8List(32);
    for (var i = 0; i < 32; i++) {
      bytes[i] = rng.nextInt(256);
    }
    await ref.set({'kunci': base64Encode(bytes)});
    return bytes;
  }

  /// Enkripsi + unggah ke Cloudinary, simpan metadata ke Firestore collection 'backup'.
  static Future<String> unggah(Uint8List zipData, {DateTime? now}) async {
    final key = await kunci();
    final terenkripsi = await BackupEncryption.encrypt(zipData, key);

    if (terenkripsi.length > maxBytes) {
      throw Exception('Ukuran backup ${(terenkripsi.length / 1000000).toStringAsFixed(1)} MB melebihi batas 9.5 MB');
    }

    final time = now ?? DateTime.now();
    final tanggal = Formatters.getCurrentDateTimeStr();
    final timestamp = time.millisecondsSinceEpoch;
    final nama = namaFileBackup(timestamp);

    final request = http.MultipartRequest('POST', Uri.parse(uploadUrl))
      ..fields['upload_preset'] = uploadPreset
      ..files.add(http.MultipartFile.fromBytes('file', terenkripsi, filename: nama));

    final streamedResponse = await request.send();
    final response = await http.Response.fromStream(streamedResponse);

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception('Upload backup gagal (${response.statusCode}): ${response.body}');
    }

    final jsonResp = jsonDecode(response.body) as Map<String, dynamic>;
    final url = jsonResp['secure_url'] as String?;
    if (url == null || url.isEmpty) {
      throw Exception('Upload backup gagal: tidak ada alamat file di respon Cloudinary');
    }

    final docId = nama;
    await _firestore.collection('backup').doc(docId).set({
      'app': 'flutter',
      'tanggal': tanggal,
      'url': url,
      'ukuran': terenkripsi.length,
      'dibuat': timestamp,
    });

    return tanggal;
  }

  /// Ambil daftar cadangan terbaru dari Firestore (maks 15).
  static Future<List<BackupItem>> daftar() async {
    final snap = await _firestore
        .collection('backup')
        .orderBy('dibuat', descending: true)
        .limit(15)
        .get();

    return snap.docs
        .map((d) {
          final data = d.data();
          final url = data['url'] as String? ?? '';
          if (url.isEmpty) return null;
          return BackupItem(
            id: d.id,
            tanggal: data['tanggal'] as String? ?? d.id,
            url: url,
            ukuran: (data['ukuran'] as num?)?.toInt() ?? 0,
            dibuat: (data['dibuat'] as num?)?.toInt() ?? 0,
          );
        })
        .whereType<BackupItem>()
        .toList();
  }

  /// Unduh file cadangan dari Cloudinary dan dekripsi.
  static Future<Uint8List> unduh(BackupItem c) async {
    final resp = await http.get(Uri.parse(c.url));
    if (resp.statusCode != 200) {
      throw Exception('Gagal mengunduh backup (${resp.statusCode})');
    }
    final key = await kunci();
    return BackupEncryption.decrypt(resp.bodyBytes, key);
  }

  /// Hapus riwayat cadangan dari Firestore.
  static Future<void> hapus(String docId) async {
    await _firestore.collection('backup').doc(docId).delete();
  }
}

/// Backup data lokal dan pemulihan.
class BackupData {
  /// Buat paket ZIP cadangan dari LocalDb saat ini.
  static Uint8List buatZip(LocalDb localDb) {
    final tables = <String, dynamic>{};
    for (final key in localDb.box.keys) {
      tables[key.toString()] = localDb.box.get(key);
    }
    final payload = {
      'version': 1,
      'timestamp': DateTime.now().toIso8601String(),
      'tables': tables,
    };
    return BackupHelper.writeBackupToZip(jsonData: payload);
  }

  /// Pulihkan data dari ZIP ke LocalDb.
  static Future<bool> pulihkan(LocalDb localDb, Uint8List zipBytes) async {
    if (!BackupHelper.validateBackupStream(zipBytes)) {
      return false;
    }

    final extracted = BackupHelper.extractBackup(zipBytes);
    final payload = extracted.data;
    if (payload == null && extracted.dbBytes != null) {
      throw Exception('Backup ini dibuat app Kotlin (database Room). Pulihkan lewat app Kotlin.');
    }
    if (payload != null && payload['tables'] is Map) {
      final tables = payload['tables'] as Map;
      for (final entry in tables.entries) {
        await localDb.box.put(entry.key.toString(), entry.value);
      }
      // Muat ulang isi LocalDb ke in-memory AppDatabase
      await localDb.reload();
      return true;
    }
    return false;
  }
}
