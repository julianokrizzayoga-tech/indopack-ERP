import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gudangku/core/local_db.dart';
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
    final repo = IndopackRepository(db);
    await repo.saveCustomer(const CustomerEntity(id: 'C1', namaCustomer: 'Toni', alamat: 'Tangerang'));
    await repo.saveProduct(
      const ProductEntity(kodeBarang: 'PP12', namaBarang: 'PP Inject 12 oz', stockQty: 5000, gramasi: '7gr'),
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
    expect(p.stokTersinkron, 5000, reason: 'stok yang sudah dikirim tidak boleh dikirim ulang');
    expect(db2.stockBatches, isNotEmpty, reason: 'batch FIFO hanya ada di HP, harus ikut tersimpan');
  });

  test('reset dari cloud mengosongkan HP tanpa mengirim penghapusan ke Firestore', () async {
    final db = AppDatabase();
    final local = await LocalDb.open(db, path: dir.path);
    db.store.upsertInvoice(const InvoiceEntity(id: 'I1', nomorInvoice: 'IN/IPL/10/26/0001', tanggal: '2026-10-22', customerId: 'C1'));
    await local.flush();

    db.store.purgeOperationalTables();
    expect(db.store.invoices, isEmpty);
    expect(db.log.removed['invoices'] ?? {}, isEmpty);
  });
}
