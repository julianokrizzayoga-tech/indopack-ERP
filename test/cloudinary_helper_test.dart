import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:gudangku/core/cloudinary_helper.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  test('cloudinary.format: hanya mengizinkan jpg, jpeg, png, pdf', () {
    expect(CloudinaryHelper.formatDiizinkan('nota.jpg'), isTrue);
    expect(CloudinaryHelper.formatDiizinkan('bukti.jpeg'), isTrue);
    expect(CloudinaryHelper.formatDiizinkan('surat.png'), isTrue);
    expect(CloudinaryHelper.formatDiizinkan('faktur.pdf'), isTrue);
    expect(CloudinaryHelper.formatDiizinkan('bahaya.exe'), isFalse);
    expect(CloudinaryHelper.formatDiizinkan('gambar.webp'), isFalse);
  });

  test('cloudinary.ukuran: menolak file di atas 5 MB', () async {
    final bytesBesar = Uint8List(5 * 1024 * 1024 + 10);
    final mockClient = MockClient((request) async => http.Response('{}', 200));

    final res = await CloudinaryHelper.uploadImage(
      bytes: bytesBesar,
      filename: 'besar.jpg',
      httpClient: mockClient,
    );
    expect(res, isNull);
  });

  test('cloudinary.signed: menyertakan signature, timestamp, api_key saat signedParams diisi', () async {
    final mockClient = MockClient((request) async {
      final body = request.body;
      expect(body.contains('name="signature"'), isTrue);
      expect(body.contains('sig_123'), isTrue);
      expect(body.contains('name="timestamp"'), isTrue);
      expect(body.contains('1700000000'), isTrue);
      expect(body.contains('name="api_key"'), isTrue);
      expect(body.contains('key_abc'), isTrue);
      expect(body.contains('name="folder"'), isTrue);
      expect(body.contains('indopack'), isTrue);
      expect(body.contains('name="upload_preset"'), isFalse);

      return http.Response(
        jsonEncode({'secure_url': 'https://res.cloudinary.com/kznivbf4/image/upload/v1/sample.jpg'}),
        200,
      );
    });

    final res = await CloudinaryHelper.uploadImage(
      bytes: Uint8List.fromList([1, 2, 3]),
      filename: 'sample.jpg',
      httpClient: mockClient,
      signedParams: {
        'signature': 'sig_123',
        'timestamp': 1700000000,
        'apiKey': 'key_abc',
        'folder': 'indopack',
      },
    );
    expect(res, 'https://res.cloudinary.com/kznivbf4/image/upload/v1/sample.jpg');
  });

  test('cloudinary.unsigned: fallback menyertakan upload_preset bila tanpa signedParams', () async {
    final mockClient = MockClient((request) async {
      final body = request.body;
      expect(body.contains('name="upload_preset"'), isTrue);
      expect(body.contains('indopack_upload'), isTrue);
      return http.Response(
        jsonEncode({'secure_url': 'https://res.cloudinary.com/kznivbf4/image/upload/v1/sample.jpg'}),
        200,
      );
    });

    final res = await CloudinaryHelper.uploadImage(
      bytes: Uint8List.fromList([1, 2, 3]),
      filename: 'sample.jpg',
      httpClient: mockClient,
    );
    expect(res, 'https://res.cloudinary.com/kznivbf4/image/upload/v1/sample.jpg');
  });
}
