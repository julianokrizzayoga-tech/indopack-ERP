import 'dart:io';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:gudangku/core/antrean_pembayaran_staging.dart';
import 'package:gudangku/core/pembayaran_server.dart';
import 'package:gudangku/core/indopack_repository.dart';
import 'package:gudangku/core/entities.dart';
import 'package:gudangku/core/pembayaran_vps_staging.dart';
import 'package:hive_ce/hive.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  late Box<dynamic> box;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('pembayaran_server_');
    Hive.init(dir.path);
    box = await Hive.openBox<dynamic>('pembayaran_server_test');
  });

  tearDown(() async {
    await box.close();
    if (dir.existsSync()) dir.deleteSync(recursive: true);
  });

  test(
    'memasang klien pembayaran VPS pada repository dengan identitas staf',
    () async {
      final db = AppDatabase();
      final repo = IndopackRepository(db);
      var tokenRequested = false;

      pasangPembayaranServer(
        repo,
        box: box,
        uid: 'staf-uji',
        token: () async {
          tokenRequested = true;
          return 'token-uji';
        },
        simpanLokal: () async {},
        rekening: const [],
        api: Uri.parse('http://127.0.0.1:3000/api'),
      );

      expect(repo.pembayaranStaging, isNotNull);
      expect(repo.pembayaranStaging!.stagingDeliveryEnabled, isFalse);
      expect(
        tokenRequested,
        isFalse,
        reason: 'token hanya diminta ketika request dibutuhkan',
      );
    },
  );

  test(
    'antrean meneruskan referensi bukti transfer dan mengikatnya ke request id',
    () async {
      late Map<String, dynamic> body;
      final client = MockClient((request) async {
        expect(request.headers['authorization'], 'Bearer token-uji');
        body = jsonDecode(request.body) as Map<String, dynamic>;
        return http.Response(
          jsonEncode({
            'success': true,
            'data': {
              'id': 'PAY-UJI',
              'invoiceId': 'INV-UJI',
              'sisa': 500,
              'slot': 1,
            },
          }),
          200,
        );
      });
      final antrean = AntreanPembayaranStaging(
        box: box,
        api: Uri.parse('http://127.0.0.1:3000/api'),
        uid: 'staf-uji',
        token: () async => 'token-uji',
        client: client,
      );

      final result = await antrean.kirim(
        invoiceId: 'INV-UJI',
        nominal: 500,
        tanggal: '2026-11-29',
        rekening: '1102 Bank BCA',
        buktiTransferUrl: 'bukti-vps:${'a' * 64}',
        buktiTransferName: 'bukti-pembayaran',
      );

      expect(body['buktiTransferUrl'], 'bukti-vps:${'a' * 64}');
      expect(body['buktiTransferName'], 'bukti-pembayaran');
      expect(body['requestId'], isNotEmpty);
      expect(result['id'], 'PAY-UJI');
      client.close();
    },
  );

  test('tidak memasang layanan untuk identitas kosong', () async {
    final db = AppDatabase();
    final repo = IndopackRepository(db);

    expect(
      () => pasangPembayaranServer(
        repo,
        box: box,
        uid: '',
        token: () async => 'token-uji',
        simpanLokal: () async {},
        rekening: const [],
        api: Uri.parse('http://127.0.0.1:3000/api'),
      ),
      throwsArgumentError,
    );
    expect(repo.pembayaranStaging, isNull);
  });

  test(
    'entitas pembayaran dan kas membaca referensi bukti dari respons VPS',
    () {
      const referensi = 'bukti-vps:0123456789abcdef';
      final payment = PaymentEntity.fromFirestore('PAY-UJI', {
        'invoiceId': 'INV-UJI',
        'buktiTransferUrl': referensi,
      });
      final cash = CashflowTransactionEntity.fromFirestore('TRX-UJI', {
        'buktiTransferUrl': referensi,
      });

      expect(payment.buktiPath, referensi);
      expect(cash.buktiPath, referensi);
    },
  );

  test(
    'pembayaran VPS menolak bukti lokal yang tak bisa dibuka perangkat lain',
    () async {
      final antrean = AntreanPembayaranStaging(
        box: box,
        api: Uri.parse('http://127.0.0.1:3000/api'),
        uid: 'staf-uji',
        token: () async => 'token-uji',
        client: MockClient(
          (_) async => throw StateError('request tidak boleh terkirim'),
        ),
      );
      final layanan = PembayaranVpsStaging(antrean, () async {});

      await expectLater(
        layanan.bayar(
          AppDatabase(),
          invoiceId: 'INV-UJI',
          nominal: 500,
          tanggal: '2026-11-29',
          metode: 'Transfer Bank',
          buktiPath: 'C:/private/bukti.jpg',
        ),
        throwsArgumentError,
      );
    },
  );
}
