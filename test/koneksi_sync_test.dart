import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart' show FirebaseException;
import 'package:flutter_test/flutter_test.dart';
import 'package:gudangku/core/catat_galat.dart';
import 'package:gudangku/core/entities.dart';
import 'package:gudangku/core/firestore_sync_manager.dart';
import 'package:gudangku/core/indopack_repository.dart';
import 'package:gudangku/core/vps_sync_client.dart';
import 'package:gudangku/ui/app.dart';

void main() {
  setUp(() {
    bersihkanGalat();
    gk.reconnectTimer?.cancel();
    gk.koneksiStreamOverride = null;
    VpsSyncClient.connectionProbeRunner = null;
    VpsSyncClient.fetchCollectionRunner = null;
    VpsSyncClient.fetchObjectRunner = null;
    VpsSyncClient.invoiceSyncRunner = null;
    FirestoreSyncManager.disableCloudForTesting = false;
    FirestoreSyncManager.vpsSnapshotReady = false;
  });

  tearDown(() {
    gk.reconnectTimer?.cancel();
    gk.koneksiStreamOverride = null;
    VpsSyncClient.connectionProbeRunner = null;
    VpsSyncClient.fetchCollectionRunner = null;
    VpsSyncClient.fetchObjectRunner = null;
    VpsSyncClient.invoiceSyncRunner = null;
    FirestoreSyncManager.disableCloudForTesting = false;
    FirestoreSyncManager.vpsSnapshotReady = false;
  });

  testWidgets(
    'koneksi.reconnect: error listener memicu penjadwalan ulang dengan jeda backoff bertahap',
    (tester) async {
      final controllers = <StreamController<dynamic>>[];
      StreamController<dynamic> makeController() {
        final c = StreamController<dynamic>();
        controllers.add(c);
        return c;
      }

      gk.koneksiStreamOverride = () => makeController().stream;
      gk.watchConnectionForTesting(resetJeda: true);

      expect(gk.reconnectDelaySec, 10);
      expect(gk.reconnectTimer, isNull);

      // Error 1: jeda awal 10s, jeda berikutnya naik jadi 20s
      controllers[0].addError(
        FirebaseException(plugin: 'cloud_firestore', code: 'unavailable'),
      );
      await tester.pump();

      expect(gk.online, false);
      expect(gk.reconnectTimer, isNotNull);
      expect(gk.reconnectTimer!.isActive, true);
      expect(gk.reconnectDelaySec, 20);

      // Maju 10 detik, timer selesai dan controller baru dipasang
      await tester.pump(const Duration(seconds: 10));
      expect(controllers.length, 2);

      // Error 2: jeda 20s, jeda berikutnya naik jadi 40s
      controllers[1].addError(
        FirebaseException(plugin: 'cloud_firestore', code: 'unavailable'),
      );
      await tester.pump();

      expect(gk.reconnectDelaySec, 40);

      // Maju 20 detik
      await tester.pump(const Duration(seconds: 20));
      expect(controllers.length, 3);

      // Error 3: jeda 40s, jeda berikutnya naik jadi 60s (maksimal)
      controllers[2].addError(
        FirebaseException(plugin: 'cloud_firestore', code: 'unavailable'),
      );
      await tester.pump();

      expect(gk.reconnectDelaySec, 60);

      // Maju 40 detik
      await tester.pump(const Duration(seconds: 40));
      expect(controllers.length, 4);

      // Error 4: jeda tetap mentok di 60s
      controllers[3].addError(
        FirebaseException(plugin: 'cloud_firestore', code: 'unavailable'),
      );
      await tester.pump();

      expect(gk.reconnectDelaySec, 60);

      // Bersihkan sebelum selesai
      gk.reconnectTimer?.cancel();
    },
  );

  testWidgets(
    'koneksi.pemulihan: data sukses mereset jeda reconnect ke 10 detik',
    (tester) async {
      final c = StreamController<dynamic>();
      gk.koneksiStreamOverride = () => c.stream;
      gk.watchConnectionForTesting(resetJeda: true);

      // Simulasikan jeda sudah naik
      gk.reconnectDelaySec = 40;

      // Data masuk sukses
      c.add('dummy_snapshot');
      await tester.pump();

      expect(gk.online, true);
      expect(gk.reconnectDelaySec, 10);

      await c.close();
    },
  );

  testWidgets('koneksi.vps: status APK diperiksa lewat endpoint VPS', (
    tester,
  ) async {
    var diperiksa = false;
    VpsSyncClient.connectionProbeRunner = () async {
      diperiksa = true;
    };
    VpsSyncClient.enabled = true;

    gk.watchConnectionForTesting();
    await tester.pump();

    expect(diperiksa, isTrue);
    expect(gk.online, isTrue);
  });

  test('sinkronisasi VPS menarik item invoice secara idempoten', () async {
    VpsSyncClient.enabled = true;
    VpsSyncClient.fetchCollectionRunner = (endpoint) async =>
        endpoint == 'invoices'
        ? [
            {
              'id': 'INV-VPS-1',
              'nomorInvoice': 'IPL/26/0001',
              'tanggal': '2026-11-30',
              'customerId': 'CUST-1',
              'status': 'Diproses',
              'items': [
                {
                  'no': 1,
                  'kode': 'PP-12',
                  'keterangan': 'PP Inject 12 oz',
                  'qty': 5000,
                  'unit': 'PCS',
                  'price': 125,
                  'total': 625000,
                },
              ],
            },
          ]
        : <Map<String, dynamic>>[];
    VpsSyncClient.fetchObjectRunner = (endpoint) async =>
        endpoint == 'hutang-piutang'
        ? {'hutang': <dynamic>[], 'piutang': <dynamic>[]}
        : <String, dynamic>{};
    final store = InMemorySyncStore();

    await FirestoreSyncManager.pullFromVps(store);
    await FirestoreSyncManager.pullFromVps(store);

    expect(store.invoiceItems, hasLength(1));
    final item = store.invoiceItems.values.single;
    expect(item.invoiceId, 'INV-VPS-1');
    expect(item.kodeBarang, 'PP-12');
    expect(item.namaBarang, 'PP Inject 12 oz');
    expect(item.qty, 5000);
    expect(item.hargaSatuan, 125);
    expect(item.subtotal, 625000);
    expect(FirestoreSyncManager.vpsSnapshotReady, isTrue);
  });

  test(
    'snapshot VPS gagal tidak dianggap siap dan bisa dicoba ulang',
    () async {
      VpsSyncClient.enabled = true;
      var gagalPertama = true;
      VpsSyncClient.fetchCollectionRunner = (endpoint) async {
        if (endpoint == 'products' && gagalPertama) {
          gagalPertama = false;
          throw StateError('snapshot belum tersedia');
        }
        return <Map<String, dynamic>>[];
      };
      VpsSyncClient.fetchObjectRunner = (endpoint) async =>
          endpoint == 'hutang-piutang'
          ? {'hutang': <dynamic>[], 'piutang': <dynamic>[]}
          : <String, dynamic>{};
      final store = InMemorySyncStore();

      final gagal = await FirestoreSyncManager.pullFromVps(store);
      expect(gagal.failedDomains, contains('products'));
      expect(FirestoreSyncManager.vpsSnapshotReady, isFalse);

      final ulang = await FirestoreSyncManager.pullFromVps(store);
      expect(ulang.failedDomains, isEmpty);
      expect(FirestoreSyncManager.vpsSnapshotReady, isTrue);
    },
  );

  test('VPS invoice upsert memakai ID stabil agar retry memperbarui invoice yang sama', () async {
    Map<String, dynamic>? diterima;
    VpsSyncClient.invoiceSyncRunner = (payload) async {
      diterima = payload;
      return {'id': payload['id']};
    };
    const invoice = InvoiceEntity(
      id: 'INV-STABIL-1',
      nomorInvoice: 'IPL/26/0001',
      tanggal: '2026-11-30',
      customerId: 'CUST-1',
      totalAkhir: 500000,
      remainingAmount: 400000,
    );
    const item = InvoiceItemEntity(
      id: 'ITEM-STABIL-1',
      invoiceId: 'INV-STABIL-1',
      kodeBarang: 'PP-12',
      namaBarang: 'PP Inject 12 oz',
      qty: 4000,
      hargaSatuan: 125,
      subtotal: 500000,
    );

    await VpsSyncClient.upsertInvoice({
      'id': invoice.id,
      'requestId': invoice.id,
      'items': [item.toFirestoreMap()],
    });

    expect(diterima?['id'], invoice.id);
    expect(diterima?['requestId'], invoice.id);
    expect(diterima?['items'], hasLength(1));
  });

  test('VPS invoice serializes simultaneous local updates for one invoice ID', () async {
    var aktif = 0;
    var maksimumAktif = 0;
    final remote = <String, Map<String, dynamic>>{};
    VpsSyncClient.invoiceSyncRunner = (payload) async {
      aktif++;
      if (aktif > maksimumAktif) maksimumAktif = aktif;
      await Future<void>.delayed(const Duration(milliseconds: 5));
      remote[payload['id'] as String] = Map<String, dynamic>.from(payload);
      aktif--;
      return {'id': payload['id']};
    };

    await Future.wait([
      VpsSyncClient.upsertInvoice({'id': 'INV-SERIAL-1', 'status': 'Diproses'}),
      VpsSyncClient.upsertInvoice({'id': 'INV-SERIAL-1', 'status': 'Dikirim'}),
    ]);

    expect(maksimumAktif, 1);
    expect(remote, hasLength(1));
    expect(remote['INV-SERIAL-1']?['status'], 'Dikirim');
  });
}
