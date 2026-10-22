import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:gudangku/core/cloudinary_helper.dart';
import 'package:gudangku/core/entities.dart';
import 'package:gudangku/core/indopack_repository.dart';
import 'package:gudangku/core/unified_storage_manager.dart';

void main() {
  group('CloudinaryHelper Tests', () {
    test('uploadImage returns secure_url on successful response', () async {
      final mockClient = MockClient((request) async {
        expect(request.url.toString(), contains('api.cloudinary.com'));
        return http.Response(
          jsonEncode({
            'secure_url': 'https://res.cloudinary.com/kznivbf4/image/upload/v123/proof.jpg',
            'public_id': 'proof_123',
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      });

      final bytes = Uint8List.fromList([1, 2, 3, 4, 5]);
      final url = await CloudinaryHelper.uploadImage(
        bytes: bytes,
        filename: 'proof.jpg',
        httpClient: mockClient,
      );

      expect(url, equals('https://res.cloudinary.com/kznivbf4/image/upload/v123/proof.jpg'));
    });

    test('uploadImage returns null on server error or network exception', () async {
      final mockClientError = MockClient((request) async {
        return http.Response('Server Error', 500);
      });

      final bytes = Uint8List.fromList([1, 2, 3]);
      final url = await CloudinaryHelper.uploadImage(
        bytes: bytes,
        filename: 'proof.jpg',
        httpClient: mockClientError,
      );

      expect(url, isNull);
    });

    test('uploadImage returns null on empty bytes/file', () async {
      final mockClient = MockClient((request) async => http.Response('ok', 200));
      final url = await CloudinaryHelper.uploadImage(
        bytes: Uint8List(0),
        httpClient: mockClient,
      );
      expect(url, isNull);
    });
  });

  group('UnifiedStorageManager Failover & Offline Queue Tests', () {
    test('uploadImageWithFailover returns remote URL when Cloudinary succeeds', () async {
      final mockClient = MockClient((request) async {
        return http.Response(
          jsonEncode({'secure_url': 'https://res.cloudinary.com/kznivbf4/image/upload/sample.jpg'}),
          200,
          headers: {'content-type': 'application/json'},
        );
      });

      final result = await UnifiedStorageManager.uploadImageWithFailover(
        bytes: Uint8List.fromList([10, 20, 30]),
        filePath: '/data/user/0/cache/sample.jpg',
        httpClient: mockClient,
      );

      expect(result.isRemote, isTrue);
      expect(result.provider, equals(StorageProvider.cloudinary));
      expect(result.urlOrPath, equals('https://res.cloudinary.com/kznivbf4/image/upload/sample.jpg'));
    });

    test('uploadImageWithFailover falls back to local path and enqueues when offline', () async {
      final mockClientFails = MockClient((request) async {
        throw Exception('Offline: No Internet Connection');
      });

      final result = await UnifiedStorageManager.uploadImageWithFailover(
        bytes: Uint8List.fromList([10, 20]),
        filePath: '/data/user/0/cache/offline_proof.jpg',
        entityType: 'payment',
        entityId: 'PAY-001',
        fieldName: 'buktiPath',
        httpClient: mockClientFails,
      );

      expect(result.isRemote, isFalse);
      expect(result.provider, equals(StorageProvider.localOnly));
      expect(result.urlOrPath, equals('/data/user/0/cache/offline_proof.jpg'));

      final pending = await UnifiedStorageManager.getPendingUploads();
      expect(pending.any((p) => p.entityId == 'PAY-001'), isTrue);
    });

    test('processPendingUploads uploads queued photos and updates repository entity', () async {
      final db = AppDatabase();
      final repo = IndopackRepository(db);

      // Create a real temp file on disk
      final tempDir = Directory.systemTemp.createTempSync('gk_test');
      final tempFile = File('${tempDir.path}/bukti_local.jpg')..writeAsBytesSync([1, 2, 3, 4, 5]);

      // Seed a payment with local path
      db.store.payments['PAY-QUEUE-1'] = PaymentEntity(
        id: 'PAY-QUEUE-1',
        invoiceId: 'INV-100',
        tanggal: '2026-10-22',
        jumlah: 500000,
        metode: 'Transfer BCA',
        buktiPath: tempFile.path,
      );

      // Kas DP yang memakai foto yang sama (foto diambil sebelum record dibuat: dicocokkan lewat path).
      db.store.cashflowTransactions['CSH-Q-1'] = CashflowTransactionEntity(
        id: 'CSH-Q-1',
        tanggal: '2026-10-22',
        nominal: 500000,
        kategori: 'Penjualan',
        tipe: 'MASUK',
        metodePembayaran: 'Transfer Bank',
        keterangan: 'DP',
        buktiPath: tempFile.path,
      );

      await UnifiedStorageManager.enqueuePendingUpload(PendingUpload(
        id: 'Q-1',
        localPath: tempFile.path,
        entityType: '',
        entityId: '',
        fieldName: '',
        createdAt: 12345678,
      ));

      final mockClientSuccess = MockClient((request) async {
        return http.Response(
          jsonEncode({'secure_url': 'https://res.cloudinary.com/kznivbf4/image/upload/synced_proof.jpg'}),
          200,
          headers: {'content-type': 'application/json'},
        );
      });

      // Process pending uploads
      final count = await UnifiedStorageManager.processPendingUploads(
        repo,
        httpClient: mockClientSuccess,
      );

      expect(count, equals(1));
      final updatedPayment = db.store.payments['PAY-QUEUE-1'];
      expect(updatedPayment?.buktiPath, equals('https://res.cloudinary.com/kznivbf4/image/upload/synced_proof.jpg'));
      expect(db.store.cashflowTransactions['CSH-Q-1']?.buktiPath, equals('https://res.cloudinary.com/kznivbf4/image/upload/synced_proof.jpg'));

      tempDir.deleteSync(recursive: true);
    });
  });
}
