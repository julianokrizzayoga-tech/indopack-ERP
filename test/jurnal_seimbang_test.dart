import 'package:flutter_test/flutter_test.dart';
import 'package:gudangku/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late IndopackRepository repo;

  setUp(() async {
    FirestoreSyncManager.disableCloudForTesting = true;
    repo = IndopackRepository(AppDatabase());
  });

  test('jurnal.seimbang: jurnal tidak seimbang buatan melempar StateError saat postingJurnal', () async {
    const tidakSeimbang = RencanaJurnal(
      kunci: 'TEST-UNBALANCED',
      tanggal: '2026-11-14',
      referensi: 'TEST-001',
      keterangan: 'Jurnal tidak seimbang buatan',
      baris: [
        BarisJurnal(Akun.KAS, 100000, 0),
        BarisJurnal(Akun.PENJUALAN, 0, 90000), // Selisih 10.000!
      ],
    );

    expect(
      () => repo.postingJurnal('2026-11-14', [tidakSeimbang]),
      throwsA(isA<StateError>()),
      reason: 'postingJurnal harus menolak jurnal dengan debit != kredit',
    );
  });
}
