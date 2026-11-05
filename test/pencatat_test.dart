import 'package:flutter_test/flutter_test.dart';
import 'package:gudangku/main.dart';

void main() {
  late AppDatabase db;
  late IndopackRepository repo;

  setUp(() {
    FirestoreSyncManager.disableCloudForTesting = true;
    FirebaseAuthManager.testEmailOverride = 'Admin@Indopack.id';
    db = AppDatabase();
    repo = IndopackRepository(db);
  });

  tearDown(() => FirebaseAuthManager.testEmailOverride = null);

  PaymentEntity bayar(String id, {String? oleh}) => PaymentEntity(id: id, invoiceId: 'INV', tanggal: '2026-11-05', jumlah: 100, metode: 'Tunai', oleh: oleh);

  StockMovementEntity mutasi() =>
      const StockMovementEntity(id: 1, tanggal: '2026-11-05', kodeBarang: 'CUP', tipe: 'MASUK', qty: 10, referensi: 'R', saldoSetelah: 10);

  test('transaksi baru mencatat email login', () {
    db.store.payments['P'] = bayar('P');
    db.stockMovements.add(mutasi());
    expect(db.store.payments['P']!.oleh, 'admin@indopack.id');
    expect(db.stockMovements.single.oleh, 'admin@indopack.id');
  });

  test('pencatat pertama tidak tertimpa saat baris diubah orang lain', () {
    db.store.payments['P'] = bayar('P');
    FirebaseAuthManager.testEmailOverride = 'owner@indopack.id';
    db.store.payments['P'] = db.store.payments['P']!.copyWith(jumlah: 200);
    expect(db.store.payments['P']!.oleh, 'admin@indopack.id');
    expect(db.store.payments['P']!.jumlah, 200);
  });

  test('data dari cloud dan data lama tidak diberi pencatat', () {
    final asal = db.log.fromRemote;
    db.log.fromRemote = () => true;
    db.store.payments['DARI-CLOUD'] = bayar('DARI-CLOUD');
    db.stockMovements.add(mutasi());
    db.log.fromRemote = asal;
    expect(db.store.payments['DARI-CLOUD']!.oleh, isNull);
    expect(db.stockMovements.single.oleh, isNull);

    db.log.loading = true;
    db.store.payments['DARI-FILE'] = bayar('DARI-FILE');
    db.log.loading = false;
    expect(db.store.payments['DARI-FILE']!.oleh, isNull);
  });

  test('belum login: pencatat kosong', () {
    FirebaseAuthManager.testEmailOverride = '';
    db.store.payments['P'] = bayar('P');
    expect(db.store.payments['P']!.oleh, isNull);
  });

  test('mutasi yang diberi uid tetap menyimpan pencatat', () async {
    db.stockMovements.add(mutasi());
    await repo.unggahMutasiTertunda();
    expect(db.stockMovements.single.uid, isNotNull);
    expect(db.stockMovements.single.oleh, 'admin@indopack.id');
  });

  test('hutang dan piutang menyimpan id master, mitra tetap teks', () {
    db.store.suppliers['S1'] = const SupplierEntity(id: 'S1', nama: 'Pabrik Cup');
    db.store.customers['C1'] = const CustomerEntity(id: 'C1', namaCustomer: 'Toko A');
    HutangPiutangEntity h(String id, String tipe, String pihak) =>
        HutangPiutangEntity(id: id, tipe: tipe, pihak: pihak, keterangan: '', nominal: 1000, tanggal: '2026-11-05', status: 'Belum Lunas');
    db.store.hutangPiutangs['H1'] = h('H1', 'HUTANG', ' pabrik cup ');
    db.store.hutangPiutangs['H2'] = h('H2', 'PIUTANG', 'Toko A');
    db.store.hutangPiutangs['H3'] = h('H3', 'HUTANG', 'Iqbal Sablon');
    expect(db.store.hutangPiutangs['H1']!.pihakId, 'S1');
    expect(db.store.hutangPiutangs['H2']!.pihakId, 'C1');
    expect(db.store.hutangPiutangs['H3']!.pihakId, isNull);
  });

  test('kolom baru tahan simpan-baca dan data lama tetap terbaca', () {
    final p = bayar('P', oleh: 'a@x');
    expect(paymentEntityFromJson(p.toJson()).oleh, 'a@x');
    expect(PaymentEntity.fromFirestore('P', p.toFirestoreMap()).oleh, 'a@x');
    expect(bayar('L').toFirestoreMap().containsKey('oleh'), isFalse, reason: 'tidak menimpa pencatat di cloud');
    expect(paymentEntityFromJson(bayar('L').toJson()).oleh, isNull);

    final m = mutasi().denganOleh('a@x');
    expect(stockMovementEntityFromJson(m.toJson()).oleh, 'a@x');
  });
}
