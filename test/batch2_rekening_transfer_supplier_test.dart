import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gudangku/core/payment_methods.dart';
import 'package:gudangku/core/vps_sync_client.dart';
import 'package:hive_ce/hive.dart';

void main() {
  late Directory dir;
  late Box<dynamic> box;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('indopack_batch2_');
    Hive.init(dir.path);
    box = await Hive.openBox<dynamic>('pm_batch2_test');
  });

  tearDown(() async {
    VpsSyncClient.rekeningStagingRunner = null;
    VpsSyncClient.transferStagingRunner = null;
    VpsSyncClient.pengeluaranSupplierRunner = null;
    await box.close();
    if (dir.existsSync()) dir.deleteSync(recursive: true);
  });

  test('Batch 2: simpanRekening menyinkronkan ke registry VPS dan mempertahankan ID permanen saat rename alias', () async {
    final syncedBatches = <List<Map<String, dynamic>>>[];
    VpsSyncClient.rekeningStagingRunner = (items) async {
      syncedBatches.add(items);
      return items;
    };

    final store = PaymentMethodStore(box);
    // Tambah dua rekening dari bank yang sama (BCA) dengan nomor rekening berbeda
    final bca1 = await store.simpanRekening(const PaymentMethod(
      id: '',
      nama: 'BCA Operasional 1',
      jenis: 'BANK',
      nomorRekening: '111-222-3331',
      utama: true,
    ));
    final bca2 = await store.simpanRekening(const PaymentMethod(
      id: '',
      nama: 'BCA Cadangan 2',
      jenis: 'BANK',
      nomorRekening: '111-222-3332',
    ));
    expect(bca1.id, isNot(equals(bca2.id)));
    expect(syncedBatches.length, 2);

    // Rename alias rekening pertama harus mempertahankan ID permanen & menyimpan nama lama di alias
    final renamed = await store.simpanRekening(bca1.copyWith(nama: 'BCA Andriansyah Utama'));
    expect(renamed.id, bca1.id);
    expect(renamed.alias, contains('BCA Operasional 1'));
    expect(syncedBatches.length, 3);
    expect(store.cari('BCA Operasional 1')?.id, bca1.id);
    expect(store.cari('BCA Andriansyah Utama')?.id, bca1.id);
  });

  test('Batch 2: transfer antarrekening & bayar supplier mengirim requestId stabil ke VPS staging', () async {
    final transferCalls = <Map<String, dynamic>>[];
    final supplierCalls = <Map<String, dynamic>>[];
    VpsSyncClient.transferStagingRunner = (p) async {
      transferCalls.add(p);
      return {'success': true, 'data': p};
    };
    VpsSyncClient.pengeluaranSupplierRunner = (p) async {
      supplierCalls.add(p);
      return {'success': true, 'data': p};
    };

    await VpsSyncClient.catatTransferRekeningStaging({
      'requestId': 'TRF-BCA-MDR-001',
      'nominal': 500000,
      'tanggal': '2026-11-19',
      'rekeningAsal': '1102 Bank BCA',
      'rekeningTujuan': '1103 Mandiri Saving',
    });
    await VpsSyncClient.catatPengeluaranSupplierStaging({
      'hutangId': 'HP-SUP-1',
      'requestId': 'SUP-HP1-001',
      'nominal': 250000,
      'tanggal': '2026-11-19',
      'rekening': '1102 Bank BCA',
    });

    expect(transferCalls.single['requestId'], 'TRF-BCA-MDR-001');
    expect(supplierCalls.single['requestId'], 'SUP-HP1-001');
  });
}
