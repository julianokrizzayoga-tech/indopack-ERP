import 'package:flutter_test/flutter_test.dart';
import 'package:gudangku/main.dart';

void main() {
  setUp(() => FirestoreSyncManager.disableCloudForTesting = true);

  test('simpan & jadikan customer menjaga sumber dan waktu dibuat prospek', () async {
    final r = IndopackRepository(AppDatabase());
    await r.simpanProspek(const ProspekEntity(id: 'P-1', nama: 'Kopi Senandika', wa: '0812', sumber: 'Instagram', createdAt: 111));
    final id = await r.jadikanCustomer(r.db.store.prospeks['P-1']!);
    final p = r.db.store.prospeks['P-1']!;
    expect(p.sumber, 'Instagram');
    expect(p.createdAt, 111);
    expect(p.tahap, 'Deal');
    expect(p.customerId, id);
    expect(r.db.store.customers[id]!.namaCustomer, 'Kopi Senandika');
  });

  test('aturan produksi: simpan angka, alasan sama bawaan disimpan kosong, isian salah ditolak', () async {
    final r = IndopackRepository(AppDatabase());
    await r.simpanAturanProduksi(
      jamKerjaPerHari: 9,
      jamScreenBaru: 2,
      jamScreenAda: 1,
      pcsPerJamCup: 900,
      pcsPerJamBowl: 400,
      alasanTelat: [...ALASAN_TELAT_BAWAAN],
      alasanReject: [' Tinta luntur ', 'Tinta luntur', ''],
    );
    final p = r.db.store.companyProfile!;
    expect(p.jamKerjaPerHari, 9);
    expect(p.pcsPerJamCup, 900);
    expect(p.alasanTelat, '');
    expect(p.alasanReject, 'Tinta luntur');
    expect(
      () => r.simpanAturanProduksi(jamKerjaPerHari: 25, jamScreenBaru: 2, jamScreenAda: 1, pcsPerJamCup: 1, pcsPerJamBowl: 1, alasanTelat: const [], alasanReject: const []),
      throwsArgumentError,
    );
  });
}
