import 'package:shared_preferences/shared_preferences.dart';
// Unit test Stage 2 (Data & Sync): port dari SyncStokTest.kt, AutoIncrementModelTest.kt,
// serta verifikasi skema Firestore (nama field & koleksi) dan FirebaseAuthManager.
import 'package:flutter_test/flutter_test.dart';
import 'package:gudangku/main.dart';

String generateNextModelNumber(List<String> existingModels, String kategori) {
  final prefix = kategori.toUpperCase() == 'TUTUP' ? 'L' : 'C';
  var maxNum = 0;
  for (final model in existingModels) {
    final trimmed = model.replaceAll(RegExp(r'^[^0-9]+|[^0-9]+$'), '');
    final parsed = int.tryParse(trimmed) ??
        int.tryParse(model.replaceAll(RegExp(r'[^0-9]'), ''));
    if (parsed != null && parsed > maxNum) {
      maxNum = parsed;
    }
  }
  final nextNum = maxNum + 1;
  return '$prefix${nextNum.toString().padLeft(3, '0')}';
}

void main() {
  group('SyncStokTest (port dari SyncStokTest.kt)', () {
    test('twoPhonesSellingOfflineDoNotOverwriteEachOther', () {
      // Stok awal 5.000 di cloud & kedua HP. HP A jual 1.000 offline, HP B jual 500 offline.
      // Cloud menerima selisih dari B lebih dulu (-500) -> 4.500. Lalu HP A menerima data cloud
      // sebelum selisihnya (-1.000) terkirim: stok A harus 3.500, bukan 4.500.
      expect(
        gabungStok(remote: 4500, lokal: 4000, lokalTersinkron: 5000),
        3500,
      );
    });

    test('newProductFromCloudTakesCloudStock', () {
      expect(
        gabungStok(remote: 1200, lokal: null, lokalTersinkron: null),
        1200,
      );
    });

    test('noPendingChangeMeansCloudValue', () {
      expect(
        gabungStok(remote: 800, lokal: 900, lokalTersinkron: 900),
        800,
      );
    });

    test('mergeRemoteProduct preserves local archived flag when missing in old cloud doc', () {
      final lokal = ProductEntity(
        kodeBarang: 'PP-14OZ',
        namaBarang: 'PP 14oz',
        stockQty: 4000,
        stokTersinkron: 5000,
        isArchived: true,
      );
      final rawCloud = <String, dynamic>{
        'kodeBarang': 'PP-14OZ',
        'namaBarang': 'PP 14oz',
        'stockQty': 4500,
      };
      final remote = ProductEntity.fromFirestore('PP-14OZ', rawCloud);
      final merged = FirestoreSyncManager.mergeRemoteProduct(remote, rawCloud, lokal);
      expect(merged.stockQty, 3500);
      expect(merged.stokTersinkron, 4500);
      expect(merged.isArchived, isTrue);
    });
  });

  group('AutoIncrementModelTest (port dari AutoIncrementModelTest.kt)', () {
    test('testAutoIncrementModelNumber_CollisionPrevention', () {
      final modelsBefore = <String>[];
      final item1Model = generateNextModelNumber(modelsBefore, 'BODY');
      expect(item1Model, 'C001');

      final modelsAfterItem1 = ['C001'];
      final item2Model = generateNextModelNumber(modelsAfterItem1, 'BODY');
      expect(item2Model, 'C002');

      final modelsAfterItem2 = ['C001', 'C002'];
      final item3Model = generateNextModelNumber(modelsAfterItem2, 'BODY');
      expect(item3Model, 'C003');

      final lidModels = ['L001', 'L002', 'L005'];
      final nextLidModel = generateNextModelNumber(lidModels, 'TUTUP');
      expect(nextLidModel, 'L006');
    });
  });

  group('FirebaseAuthManager & Firestore Schema Compatibility', () {
    test('owner emails and role mapping come from explicit lists', () {
      expect(FirebaseAuthManager.isOwner('andrisyah484@gmail.com'), isTrue);
      expect(FirebaseAuthManager.isOwner('JULIANOKRIZZAYOGA@GMAIL.COM'), isTrue);
      expect(FirebaseAuthManager.isOwner('rafkazrul@gmail.com'), isTrue);
      expect(FirebaseAuthManager.isOwner('indopacklestari56@gmail.com'), isFalse);

      // Peran dari daftar operatorEmails (cara B), bukan tebakan kata di email seperti Kotlin lama.
      expect(FirebaseAuthManager.determineRoleForEmail('operator.gudang@example.com'), UserRole.SUPER_ADMIN);
    });

    test('InvoiceEntity & InvoiceItemEntity Firestore field names match Kotlin 1:1', () {
      final inv = InvoiceEntity(
        id: 'INV-1',
        nomorInvoice: 'IN/IPL/10/26/0001',
        tanggal: '2026-10-22',
        customerId: 'CUST-1',
        subtotal: 5000000,
        downPayment: 2500000,
        totalAkhir: 5000000,
        remainingAmount: 2500000,
        paymentTerms: 'DP_COD',
        statusApproval: 'Disetujui',
        accOwner: true,
      );
      final map = inv.toFirestoreMap();
      expect(map['nomorInvoice'], 'IN/IPL/10/26/0001');
      expect(map['paymentTerms'], 'DP_COD');
      expect(map['remainingAmount'], 2500000.0);
      expect(map['accOwner'], isTrue);

      final roundtrip = InvoiceEntity.fromFirestore('INV-1', map);
      expect(roundtrip.nomorInvoice, inv.nomorInvoice);
      expect(roundtrip.paymentTerms, 'DP_COD');
      expect(roundtrip.remainingAmount, 2500000.0);
      expect(roundtrip.accOwner, isTrue);

      final item = InvoiceItemEntity(
        id: 'ITEM-1',
        invoiceId: 'INV-1',
        no: 1,
        kodeBarang: 'PP-14OZ',
        namaBarang: 'PP 14oz',
        qty: 2000,
        hargaSatuan: 500,
        subtotal: 1000000,
        modalCup: 250,
        totalModalPerPcs: 350,
        hppFifoPerPcs: 280,
      );
      expect(item.modalAktualPerPcs(), 380.0);
      final itemMap = item.toFirestoreMap();
      final itemRoundtrip = InvoiceItemEntity.fromFirestore('ITEM-1', itemMap);
      expect(itemRoundtrip.modalAktualPerPcs(), 380.0);
    });
  });

  test('daftar staf dari HP dipakai saat cloud tidak bisa dibaca', () async {
    SharedPreferences.setMockInitialValues({'staf_tambahan': '{"op@indopack.id":"OPERATOR"}'});
    FirebaseAuthManager.stafTambahan = {};
    await FirebaseAuthManager.muatStaf();
    expect(FirebaseAuthManager.determineRoleForEmail('op@indopack.id'), UserRole.OPERATOR);
    FirebaseAuthManager.stafTambahan = {};
  });

  test('reset dari HP lain diterapkan sekali saja: data yang dicatat sesudahnya tidak ikut terhapus', () async {
    SharedPreferences.setMockInitialValues({'first_sync_timestamp': 1});
    var kosongkan = 0;
    FirestoreSyncManager.saatReset = () => kosongkan++;
    final meta = {'lastResetTimestamp': 5000, 'resetBy': 'andrisyah484@gmail.com'};
    final store = AppDatabase().store;
    try {
      await FirestoreSyncManager.terapkanResetUntukTes(meta, store);
      expect(kosongkan, 1);
      expect((await SharedPreferences.getInstance()).getInt('last_local_reset_timestamp'), 5000);
      // App dibuka lagi / sinyal meta yang sama datang lagi: tidak mengosongkan ulang.
      await FirestoreSyncManager.terapkanResetUntukTes(meta, store);
      expect(kosongkan, 1);
      // Reset baru dari owner: diterapkan lagi.
      await FirestoreSyncManager.terapkanResetUntukTes({'lastResetTimestamp': 9000, 'resetBy': 'andrisyah484@gmail.com'}, store);
      expect(kosongkan, 2);
    } finally {
      FirestoreSyncManager.saatReset = null;
    }
  });

  test('F3: sinyal reset diabaikan bila resetBy bukan email owner', () async {
    SharedPreferences.setMockInitialValues({'first_sync_timestamp': 1});
    var kosongkan = 0;
    FirestoreSyncManager.saatReset = () => kosongkan++;
    final store = AppDatabase().store;
    try {
      // 1. Operator mencoba mengirim sinyal reset
      final metaOperator = {
        'lastResetTimestamp': 5000,
        'resetBy': 'indopacklestari56@gmail.com',
      };
      await FirestoreSyncManager.terapkanResetUntukTes(metaOperator, store);
      expect(kosongkan, 0, reason: 'Reset dari akun operator harus diabaikan');
      expect((await SharedPreferences.getInstance()).getInt('last_local_reset_timestamp'), isNull);

      // 2. Akun non-owner / sembarang email
      final metaAsing = {
        'lastResetTimestamp': 6000,
        'resetBy': 'hacker@example.com',
      };
      await FirestoreSyncManager.terapkanResetUntukTes(metaAsing, store);
      expect(kosongkan, 0, reason: 'Reset dari email bukan owner harus diabaikan');

      // 3. Tanpa field resetBy
      final metaTanpaResetBy = {
        'lastResetTimestamp': 7000,
      };
      await FirestoreSyncManager.terapkanResetUntukTes(metaTanpaResetBy, store);
      expect(kosongkan, 0, reason: 'Reset tanpa resetBy harus diabaikan');

      // 4. Owner sah
      final metaOwner = {
        'lastResetTimestamp': 8000,
        'resetBy': 'andrisyah484@gmail.com',
      };
      await FirestoreSyncManager.terapkanResetUntukTes(metaOwner, store);
      expect(kosongkan, 1, reason: 'Reset dari owner sah harus dieksekusi');
      expect((await SharedPreferences.getInstance()).getInt('last_local_reset_timestamp'), 8000);
    } finally {
      FirestoreSyncManager.saatReset = null;
    }
  });
}
