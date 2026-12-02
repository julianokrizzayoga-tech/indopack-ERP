import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart' show FirebaseException;
import 'package:flutter_test/flutter_test.dart';
import 'package:gudangku/core/catat_galat.dart';
import 'package:gudangku/core/local_db.dart';
import 'package:gudangku/core/vps_sync_client.dart';
import 'package:gudangku/main.dart';
import 'package:hive_ce/hive.dart';

void main() {
  late Directory dir;

  setUp(() async {
    FirestoreSyncManager.disableCloudForTesting = true;
    dir = await Directory.systemTemp.createTemp('gk_hive');
  });

  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('data tetap ada setelah app dibuka ulang (semua field, termasuk stokTersinkron)', () async {
    final db = AppDatabase();
    final local = await LocalDb.open(db, path: dir.path);
    expect(VpsSyncClient.outboxBox, same(local.box));
    final repo = IndopackRepository(db);
    await repo.saveCustomer(
      const CustomerEntity(id: 'C1', namaCustomer: 'Toni', alamat: 'Tangerang'),
    );
    await repo.saveProduct(
      const ProductEntity(
        kodeBarang: 'PP12',
        namaBarang: 'PP Inject 12 oz',
        stockQty: 5000,
        gramasi: '7gr',
      ),
      isNew: true,
    );
    await local.flush();
    await Hive.close();

    final db2 = AppDatabase();
    await LocalDb.open(db2, path: dir.path);
    expect(db2.store.customers['C1']?.namaCustomer, 'Toni');
    final p = db2.store.products['PP12']!;
    expect(p.stockQty, 5000);
    expect(p.gramasi, '7gr');
    expect(
      p.stokTersinkron,
      5000,
      reason: 'stok yang sudah dikirim tidak boleh dikirim ulang',
    );
    expect(
      db2.stockBatches,
      isNotEmpty,
      reason: 'batch FIFO hanya ada di HP, harus ikut tersimpan',
    );
  });

  test(
    'reset dari cloud mengosongkan HP tanpa mengirim penghapusan ke Firestore',
    () async {
    final db = AppDatabase();
    final local = await LocalDb.open(db, path: dir.path);
      db.store.upsertInvoice(
        const InvoiceEntity(
          id: 'I1',
          nomorInvoice: 'IN/IPL/10/26/0001',
          tanggal: '2026-10-22',
          customerId: 'C1',
        ),
      );
    await local.flush();

    db.store.purgeOperationalTables();
    expect(db.store.invoices, isEmpty);
    expect(db.log.removed['invoices'] ?? {}, isEmpty);
    },
  );

  test('hapus data uji: stok benar-benar nol, antrean kirim ulang dan galat ikut bersih', () async {
    final db = AppDatabase();
    await LocalDb.open(db, path: dir.path);
    db.store.products['P'] = const ProductEntity(
      kodeBarang: 'P',
      namaBarang: 'Cup',
      stockQty: 1000,
      stokTersinkron: 1000,
    );
    antreanKirimUlang.value = const [BarisGagal(table: 'invoices', key: 'I1')];
    catatGalat('uji', StateError('x'));

    db.hapusDataUji();

    final p = db.store.products['P']!;
    expect((p.stockQty, p.stokTersinkron), (0, 0));
    expect(
      FirestoreSyncManager.mergeRemoteProduct(p, const {}, p).stockQty,
      0,
      reason: 'sinyal stok 0 dari cloud tidak membuatnya minus',
    );
    expect(antreanKirimUlang.value, isEmpty);
    expect(daftarGalat.value, isEmpty);
  });

  group('data ditolak server', () {
    final ditolak = FirebaseException(
      plugin: 'cloud_firestore',
      code: 'aborted',
    );

    Future<LocalDb> buka(AppDatabase db) => LocalDb.open(db, path: dir.path);

    test('galat dan antrean tetap ada setelah app dibuka ulang', () async {
      await buka(AppDatabase());
      kirimBaris('invoices', 'INV1', () => catatGalat('syncInvoice', ditolak));
      await Future<void>.delayed(Duration.zero);
      await Hive.close();
      daftarGalat.value = const [];
      antreanKirimUlang.value = const [];

      await buka(AppDatabase());
      expect(daftarGalat.value.single.sumber, 'syncInvoice');
      expect(antreanKirimUlang.value.map((b) => (b.table, b.key, b.hapus)), [
        ('invoices', 'INV1', false),
      ]);
      antreanKirimUlang.value = const [];
      bersihkanGalat();
    });

    test('offline tidak masuk antrean; baris sama hanya sekali', () async {
      await buka(AppDatabase());
      kirimBaris(
        'invoices',
        'A',
        () => catatGalat(
          's',
          FirebaseException(plugin: 'x', code: 'unavailable'),
        ),
      );
      expect(antreanKirimUlang.value, isEmpty);
      kirimBaris('invoices', 'B', () => catatGalat('s', ditolak));
      kirimBaris('invoices', 'B', () => catatGalat('s', ditolak));
      expect(antreanKirimUlang.value.length, 1);
      antreanKirimUlang.value = const [];
      bersihkanGalat();
    });

    test('selisih stok yang ditolak dikembalikan lalu ikut terkirim saat kirim ulang', () async {
      final db = AppDatabase();
      final local = await buka(db);
      db.store.products['P'] = const ProductEntity(
        kodeBarang: 'P',
        namaBarang: 'Cup',
        stockQty: 70,
        stokTersinkron: 70,
      );
      await local.flush();

      kirimBaris(
        'products',
        'P',
        delta: -30,
        () => catatGalat('syncProduct', ditolak),
      );
      expect(
        db.store.products['P']!.stokTersinkron,
        100,
        reason: 'selisih -30 belum sampai cloud',
      );
      expect(antreanKirimUlang.value.single.key, 'P');

      await local.kirimUlang();
      expect(antreanKirimUlang.value, isEmpty);
      expect(daftarGalat.value, isEmpty);
      expect(
        db.store.products['P']!.stokTersinkron,
        70,
        reason: 'terkirim ulang',
      );
    });
  });
}
