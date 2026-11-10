import 'package:flutter_test/flutter_test.dart';
import 'package:gudangku/main.dart';

void main() {
  test('jadwal.mundurHariKerja: Senin mundur 1 hari kerja = Jumat, libur dilewati', () {
    const a = JadwalAturan();
    expect(JadwalProduksi.mundurHariKerja(DateTime(2026, 11, 9, 17), 1, a), DateTime(2026, 11, 6, 17));
    final libur = JadwalAturan(jamKhusus: {LocalDate.parse('2026-11-06'): 0});
    expect(JadwalProduksi.mundurHariKerja(DateTime(2026, 11, 9, 17), 1, libur), DateTime(2026, 11, 5, 17));
    expect(JadwalProduksi.mundurHariKerja(DateTime(2026, 11, 9, 17), 0, a), DateTime(2026, 11, 9, 17));
  });

  test('jadwal.majuHariKerja: Kamis + 3 hari kerja = Selasa, akhir pekan dilewati', () {
    expect(JadwalProduksi.majuHariKerja(DateTime(2026, 11, 12, 10), 3, const JadwalAturan()), DateTime(2026, 11, 17, 10));
  });

  test('jadwal.hariKirim: batas produksi = deadline customer − hari kirim; tugas pas di deadline jadi telat', () async {
    FirestoreSyncManager.disableCloudForTesting = true;
    final r = IndopackRepository(AppDatabase());
    await r.saveCompanyProfile(const CompanyProfileEntity(id: 1, hariKirim: 1));
    const t = ProductionTaskEntity(id: 'T', nomorTask: 'T', kodeBarang: 'CUP', namaBarang: 'Cup 16oz', qtyTarget: 6000, deadlineTanggal: '2026-11-10', deadlineJam: '17:00', logoBaru: false);
    final a = r.aturanJadwal(r.db.store.companyProfile);
    expect(a.hariKirim, 1);
    expect(r.batasProduksi(t, a), DateTime(2026, 11, 9, 17));
    // Senin 09.00: 1 jam screen + 6 jam cetak = 7 jam, selesai Senin 17.00 = batas Senin. Tepat waktu.
    final senin = LocalDate.parse('2026-11-09');
    expect(r.susunJadwal([t], r.db.store.companyProfile, senin).untuk('T')!.rencana.telat, isFalse);
    // Deadline customer Senin 17.00 dengan jeda 1 hari: harus selesai Jumat, jadi kalau baru mulai Senin = telat.
    final mepet = t.copyWith(deadlineTanggal: '2026-11-09');
    expect(r.susunJadwal([mepet], r.db.store.companyProfile, senin).untuk('T')!.rencana.telat, isTrue);
  });

  test('jadwal.efisiensi: efisiensi 50% menggandakan waktu cetak, screen tetap', () {
    expect(JadwalProduksi.jamTask(5000, false, 1000, const JadwalAturan()), closeTo(1 + 5, 1e-9));
    expect(JadwalProduksi.jamTask(5000, false, 1000, const JadwalAturan(efisiensiPersen: 50)), closeTo(1 + 10, 1e-9));
  });
}
