import 'package:flutter_test/flutter_test.dart';
import 'package:gudangku/main.dart';

void main() {
  setUp(() {
    FirestoreSyncManager.disableCloudForTesting = true;
    FirestoreSyncManager.serviceOverride = null;
  });

  test('I9: tutupBuku menolak jika masih ada mutasi bank belum cocok pada atau sebelum tanggal tutup', () async {
    final repo = IndopackRepository(AppDatabase());
    // Mutasi bulan Oktober belum cocok -> harus memblokir tutup buku 2026-10-31
    repo.db.bankMutations.add(const BankMutationEntity(
      id: 'MUT-OCT-1',
      tanggal: '2026-10-15',
      nominal: 500000,
      keterangan: 'TRF MASUK TOKO A',
      isMatched: false,
    ));
    // Mutasi bulan November (setelah periode tutup) tidak memblokir tutup buku Oktober
    repo.db.bankMutations.add(const BankMutationEntity(
      id: 'MUT-NOV-1',
      tanggal: '2026-11-02',
      nominal: 300000,
      keterangan: 'TRF MASUK TOKO B',
      isMatched: false,
    ));

    await expectLater(
      repo.tutupBuku('2026-10-31', '2026-11-05'),
      throwsA(
        isA<StateError>().having(
          (e) => e.message,
          'message',
          allOf(contains('mutasi bank'), contains('belum dicocokkan')),
        ),
      ),
    );
    expect(await repo.tanggalTutupBuku(), isNull);

    // Setelah mutasi Oktober dicocokkan, tutup buku Oktober berhasil meski mutasi November belum cocok
    repo.db.bankMutations[0] = repo.db.bankMutations[0].copyWith(isMatched: true);
    await repo.tutupBuku('2026-10-31', '2026-11-05');
    expect(await repo.tanggalTutupBuku(), '2026-10-31');
  });
}
