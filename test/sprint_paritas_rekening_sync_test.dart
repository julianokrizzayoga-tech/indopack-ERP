import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gudangku/core/antrean_pembayaran_staging.dart';
import 'package:gudangku/core/entities.dart';
import 'package:gudangku/core/impor_indopack.dart';
import 'package:gudangku/core/payment_methods.dart';
import 'package:gudangku/core/vps_sync_client.dart';
import 'package:hive_ce/hive.dart';
import 'package:http/testing.dart';
import 'package:http/http.dart' as http;

void main() {
  late Directory dir;
  late Box<dynamic> box;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('indopack_paritas_');
    Hive.init(dir.path);
    box = await Hive.openBox<dynamic>('paritas_test_box');
  });

  tearDown(() async {
    VpsSyncClient.outboxBox = null;
    VpsSyncClient.pushRunner = null;
    await box.close();
    if (dir.existsSync()) dir.deleteSync(recursive: true);
  });

  test('Default rekening APK netral tanpa nomor rekening hardcoded (0 rekening pada instalasi bersih)', () {
    final store = PaymentMethodStore(box);
    expect(store.all, isEmpty);
  });

  test('PaymentMethodStore.syncFromVps memetakan skema isPrimary dari Web Admin ke utama APK', () async {
    final store = PaymentMethodStore(box);
    await store.syncFromVps(
      fetcher: (key) async {
        expect(key, 'bank_accounts');
        return [
          {
            'id': 'rek_client_1',
            'kodeAkun': '1102',
            'nama': 'BCA Klien Resmi',
            'bank': 'BCA',
            'nomorRekening': '8899001122',
            'atasNama': 'PT IndoPack Lestari',
            'alias': ['BCA Klien'],
            'isPrimary': true,
            'aktif': true,
          },
        ];
      },
    );

    final bank = store.all.where((m) => m.id == 'rek_client_1').single;
    expect(bank.utama, isTrue);
    expect(bank.nomorRekening, '8899001122');
    expect(bank.jenis, 'BANK');
    expect(store.utama?.id, 'rek_client_1');
  });

  test('AntreanPembayaranStaging mengizinkan VPS produksi HTTPS & menolak host luar', () {
    final client = MockClient((_) async => http.Response('{}', 200));

    expect(
      () => AntreanPembayaranStaging(
        box: box,
        api: Uri.parse('https://indopacklestari.com/api'),
        uid: 'admin-prod',
        token: () async => 'jwt',
        client: client,
      ),
      returnsNormally,
    );

    expect(
      () => AntreanPembayaranStaging(
        box: box,
        api: Uri.parse('https://evil.example/api'),
        uid: 'admin-prod',
        token: () async => 'jwt',
        client: client,
      ),
      throwsArgumentError,
    );
  });

  test('VpsSyncClient outbox persisten menyimpan mutasi saat offline & mengirim ulang saat flushOutbox', () async {
    VpsSyncClient.outboxBox = box;
    var offline = true;
    final sent = <String>[];
    VpsSyncClient.pushRunner = (endpoint, payload) async {
      if (offline) throw StateError('offline');
      sent.add('$endpoint:${payload['id']}');
      return {'success': true};
    };

    await VpsSyncClient.pushSafe('products', {'id': 'CUP-16-PP', 'stock': 2500});
    expect(VpsSyncClient.readOutbox(), hasLength(1));

    offline = false;
    final flushed = await VpsSyncClient.flushOutbox();
    expect(flushed, 1);
    expect(sent, ['products:CUP-16-PP']);
    expect(VpsSyncClient.readOutbox(), isEmpty);
  });

  test('Paritas Web-APK: batasKredit/limitKredit, anti potong stok ganda [VPS_STOCK_DEDUCTED], & batchLot', () {
    final cust = CustomerEntity.fromFirestore('CUST-1', {
      'name': 'Kopi Ruang Rasa',
      'limitKredit': 5000000,
    });
    expect(cust.namaCustomer, 'Kopi Ruang Rasa');
    expect(cust.batasKredit, 5000000);
    expect(cust.toFirestoreMap()['limitKredit'], 5000000);

    final inv = InvoiceEntity.fromFirestore('INV-WEB-1', {
      'nomorInvoice': 'INV/2026/11/001',
      'tanggal': '2026-11-23',
      'customerId': 'CUST-1',
      'total': 1500000,
      'stockDeducted': true,
    });
    expect(stokSudahKeluarPembukaan(inv), isTrue);
    expect(inv.toFirestoreMap()['stockDeducted'], isTrue);

    final wo = ProductionTaskEntity.fromFirestore('WO-1', {
      'produk': 'Cup 16oz Sablon',
      'qtyRencana': 2000,
      'batchLot': 'LOT-20261123-0001',
    });
    expect(wo.catatan, contains('LOT-20261123-0001'));

    final sj = SuratJalanEntity.fromFirestore('SJ-1', {
      'noSj': 'SJ/2026/11/001',
      'batchLot': 'LOT-20261123-0001',
    });
    expect(sj.catatan, contains('LOT-20261123-0001'));
  });
}
