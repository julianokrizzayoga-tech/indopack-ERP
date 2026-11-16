import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gudangku/core/backup_service.dart';

void main() {
  group('BackupEncryption', () {
    final testKey = Uint8List.fromList(List.generate(32, (i) => i));

    test('encryptedBackupRoundTripsAndRejectsTampering', () async {
      final zip = utf8.encode('isi database backup asli dari GudangKu');
      final terkunci = await BackupEncryption.encrypt(Uint8List.fromList(zip), testKey);

      // Pastikan ada IV (12 byte) + tag (16 byte)
      expect(terkunci.length, zip.length + 12 + 16);

      // Dekripsi berhasil dan isinya sama
      final pulih = await BackupEncryption.decrypt(terkunci, testKey);
      expect(utf8.decode(pulih), 'isi database backup asli dari GudangKu');

      // Modifikasi payload (simulasi file rusak/diubah di cloud)
      final rusak = Uint8List.fromList(terkunci);
      rusak[rusak.length - 1] = (rusak.last + 1) % 256;

      // Harus melempar error
      expect(() => BackupEncryption.decrypt(rusak, testKey), throwsA(isA<Exception>()));
    });

    test('rejects key that is not 32 bytes', () async {
      final data = Uint8List.fromList([1, 2, 3]);
      final shortKey = Uint8List.fromList([1, 2, 3]);
      expect(() => BackupEncryption.encrypt(data, shortKey), throwsArgumentError);
      expect(() => BackupEncryption.decrypt(data, shortKey), throwsArgumentError);
    });
  });

  group('BackupHelper', () {
    test('testZipSlipWithDotDotIsRejected', () {
      final archive = Archive();
      final dbContent = utf8.encode('database_content');
      archive.addFile(ArchiveFile('indopack_gudang.db', dbContent.length, dbContent));

      final evilPayload = utf8.encode('malicious payload');
      archive.addFile(ArchiveFile('../evil.txt', evilPayload.length, evilPayload));

      final zipBytes = Uint8List.fromList(ZipEncoder().encode(archive));

      // 1. Validasi stream harus menolak
      final isValid = BackupHelper.validateBackupStream(zipBytes);
      expect(isValid, isFalse, reason: 'validateBackupStream harus mengembalikan false bila ada entry ..');

      // 2. Ekstraksi harus mengabaikan entry slip
      final extracted = BackupHelper.extractBackup(zipBytes);
      expect(extracted.mediaFiles.containsKey('../evil.txt'), isFalse);
    });

    test('testEntryStartingWithSlashIsRejected', () {
      final archive = Archive();
      final dbContent = utf8.encode('database_content');
      archive.addFile(ArchiveFile('indopack_gudang.db', dbContent.length, dbContent));

      final rootPayload = utf8.encode('malicious payload');
      archive.addFile(ArchiveFile('/absolute_file.txt', rootPayload.length, rootPayload));

      final zipBytes = Uint8List.fromList(ZipEncoder().encode(archive));

      // 1. Validasi stream harus menolak entry berawalan /
      final isValid = BackupHelper.validateBackupStream(zipBytes);
      expect(isValid, isFalse, reason: "validateBackupStream harus menolak entry berawalan '/'");

      // 2. Ekstraksi harus mengabaikan entry absolut
      final extracted = BackupHelper.extractBackup(zipBytes);
      expect(extracted.mediaFiles.containsKey('/absolute_file.txt'), isFalse);
    });

    test('testOldZipWithReceiptsOnlyRestoresSuccessfully', () {
      final archive = Archive();
      final dbContent = utf8.encode('sqlite_db_content');
      archive.addFile(ArchiveFile('indopack_gudang.db', dbContent.length, dbContent));

      final photoContent = utf8.encode('photo_bytes_dummy');
      archive.addFile(ArchiveFile('receipts/struk_lama_1.jpg', photoContent.length, photoContent));

      final zipBytes = Uint8List.fromList(ZipEncoder().encode(archive));

      // Validasi format lama
      expect(BackupHelper.validateBackupStream(zipBytes), isTrue);

      // Ekstraksi
      final extracted = BackupHelper.extractBackup(zipBytes);
      expect(extracted.dbBytes, isNotNull);
      expect(utf8.decode(extracted.dbBytes!), 'sqlite_db_content');
      expect(extracted.mediaFiles.containsKey('receipts/struk_lama_1.jpg'), isTrue);
      expect(utf8.decode(extracted.mediaFiles['receipts/struk_lama_1.jpg']!), 'photo_bytes_dummy');
    });

    test('writeBackupToZip: json + media, tanpa file .db palsu (app Kotlin akan menimpa database-nya)', () {
      final jsonPayload = {
        'products': [
          {'kodeBarang': 'CUP-1', 'namaBarang': 'Cup 12oz'}
        ]
      };
      final media = {
        'payments/bayar1.jpg': Uint8List.fromList([10, 20, 30])
      };

      final zipBytes = BackupHelper.writeBackupToZip(jsonData: jsonPayload, mediaFiles: media);
      expect(zipBytes, isNotEmpty);
      expect(BackupHelper.validateBackupStream(zipBytes), isTrue);

      final extracted = BackupHelper.extractBackup(zipBytes);
      expect(extracted.data, isNotNull);
      expect(extracted.data!['products'], isList);
      expect(extracted.mediaFiles.containsKey('payments/bayar1.jpg'), isTrue);
      expect(extracted.mediaFiles['payments/bayar1.jpg'], [10, 20, 30]);
      expect(extracted.dbBytes, isNull);
    });
  });

  test('nama file backup tanpa ekstensi yang ditolak Cloudinary', () {
    expect(namaFileBackup(123), 'backup_indopack_123');
  });

  group('hapus data uji berurutan', () {
    Future<List<String>> jalankan({bool backupGagal = false, bool cloudGagal = false, bool sertakanBackup = true}) async {
      final langkah = <String>[];
      try {
        await hapusDataUjiBerurutan(
          backup: sertakanBackup
              ? () async {
                  if (backupGagal) throw Exception('offline');
                  langkah.add('backup');
                }
              : null,
          hapusCloud: () async {
            if (cloudGagal) throw Exception('timeout');
            langkah.add('cloud');
            return 5;
          },
          hapusHp: () => langkah.add('hp'),
        );
      } catch (_) {
        langkah.add('gagal');
      }
      return langkah;
    }

    test('semua berhasil: backup, cloud, lalu HP', () async {
      expect(await jalankan(), ['backup', 'cloud', 'hp']);
    });

    test('tanpa backup: langsung cloud lalu HP (data dummy)', () async {
      expect(await jalankan(sertakanBackup: false), ['cloud', 'hp']);
    });

    test('backup gagal: tidak ada yang dihapus', () async {
      expect(await jalankan(backupGagal: true), ['gagal']);
    });

    test('cloud gagal: HP tidak dikosongkan, karena sinkron akan mengisinya lagi', () async {
      expect(await jalankan(cloudGagal: true), ['backup', 'gagal']);
    });
  });
}
