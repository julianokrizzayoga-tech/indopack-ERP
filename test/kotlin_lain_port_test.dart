// Port 1:1 tes Kotlin selain RepositoryIntegrationTest (JadwalProduksiTest, ImporMutasiBankTest, dst). Nama tes = nama fungsi Kotlin.
import 'package:flutter_test/flutter_test.dart';
import 'package:gudangku/main.dart';

void main() {
  group('JadwalProduksiTest', () {
    const a = JadwalAturan();
    LocalDate d(String s) => LocalDate.parse(s);
    JadwalItem item(String id, double jam, LocalDate? deadline) => JadwalItem(id: id, jam: jam, deadline: deadline);

    test('jamTaskIsScreeningPlusPrintingAndBowlIsSlower', () {
      final cup = JadwalProduksi.kecepatan('PP Inject 14oz', a);
      final bowl = JadwalProduksi.kecepatan('PET Bowl 12 oz', a);
      expect(JadwalProduksi.jamTask(5000, true, cup, a), closeTo(7, 1e-9));
      expect(JadwalProduksi.jamTask(1000, false, cup, a), closeTo(2, 1e-9));
      expect(JadwalProduksi.jamTask(1000, false, bowl, a), closeTo(3, 1e-9));
    });

    test('ownerScheduleFor21OctoberIsEightHoursOver', () {
      // Rabu 21 Okt 2026: Kumintang 7, Amaka 3, Ini Ruang Kopi 12oz 3 + 16oz 2, Kalu 3 = 18 jam
      final antrean = [7.0, 3.0, 3.0, 2.0, 3.0].indexed.map((e) => item('T${e.$1}', e.$2, d('2026-10-21'))).toList();
      final h = JadwalProduksi.susun(antrean, d('2026-10-21'), a);
      expect(h.beban[d('2026-10-21')], closeTo(10, 1e-9));
      expect(h.beban[d('2026-10-22')], closeTo(8, 1e-9));
      expect(h.untuk('T0')!.telat, isFalse);
      expect(h.untuk('T4')!.telat, isTrue);
      expect(h.untuk('T4')!.selesai, d('2026-10-22'));
    });

    test('bigOrderSpansWorkdaysAndSkipsWeekend', () {
      // 2tang 50.000 pcs logo baru = 52 jam, mulai Kamis 15 Okt 2026
      final h = JadwalProduksi.susun([item('2TANG', 52, d('2026-10-19'))], d('2026-10-15'), a);
      final r = h.untuk('2TANG')!;
      expect(r.perHari.keys.toList(), ['2026-10-15', '2026-10-16', '2026-10-19', '2026-10-20', '2026-10-21', '2026-10-22'].map(d).toList());
      expect(r.perHari[d('2026-10-22')], closeTo(2, 1e-9));
      expect(h.beban[d('2026-10-17')], isNull);
      expect(r.telat, isTrue);
    });

    test('overtimeAndExtraDaysChangeCapacity', () {
      final lembur = a.copyWith(jamKhusus: {d('2026-10-17'): 8.0, d('2026-10-16'): 13.0, d('2026-10-19'): 0.0});
      expect(JadwalProduksi.kapasitas(d('2026-10-16'), lembur), closeTo(13, 1e-9));
      expect(JadwalProduksi.kapasitas(d('2026-10-17'), lembur), closeTo(8, 1e-9)); // Sabtu dibuka
      expect(JadwalProduksi.kapasitas(d('2026-10-18'), lembur), closeTo(0, 1e-9)); // Minggu libur
      expect(JadwalProduksi.kapasitas(d('2026-10-19'), lembur), closeTo(0, 1e-9)); // Senin ditutup
      final h = JadwalProduksi.susun([item('A', 25, null)], d('2026-10-16'), lembur);
      expect(h.untuk('A')!.selesai, d('2026-10-20')); // 13 + 8 + 0 + 4
    });

    test('parsesAndFormatsSpecialHours', () {
      const teks = '2026-10-17=8;2026-10-19=0';
      final m = JadwalProduksi.bacaJamKhusus(teks);
      expect(m, {d('2026-10-17'): 8.0, d('2026-10-19'): 0.0});
      expect(JadwalProduksi.tulisJamKhusus(m), teks);
      expect(JadwalProduksi.bacaJamKhusus('rusak;2026-13-40=x'), isEmpty);
    });

    test('noCapacityForAYearMeansNoFinishDate', () {
      final tutup = a.copyWith(jamKerjaPerHari: 0);
      final r = JadwalProduksi.susun([item('X', 1, null)], d('2026-10-21'), tutup).untuk('X')!;
      expect(r.selesai, isNull);
      expect(r.telat, isTrue);
    });
  });

  group('ImporMutasiBankTest', () {
    test('readsBcaStyleCsvWithCrDbAndNoYear', () {
      const csv = 'Informasi Rekening - Mutasi Rekening\n'
          'Tanggal Transaksi,Keterangan,Cabang,Jumlah,Saldo\n'
          "'01/10,TRSF E-BANKING CR KOPI SENJA,0000,\"1,250,000.00 CR\",\"5,000,000.00\"\n"
          "'02/10,BIAYA ADM,0000,\"15,000.00 DB\",\"4,985,000.00\"\n"
          'Saldo Awal,,,,\n';
      final baris = ImporMutasiBank.parseCsv(csv, tahunDefault: 2026);
      expect(baris.length, 2);
      expect([baris[0].tanggal, baris[0].nominal, baris[0].masuk, baris[0].keterangan], ['2026-10-01', 1250000.0, true, 'TRSF E-BANKING CR KOPI SENJA']);
      expect([baris[1].tanggal, baris[1].nominal, baris[1].masuk, baris[1].keterangan], ['2026-10-02', 15000.0, false, 'BIAYA ADM']);
    });

    test('readsSeparateDebitCreditColumnsWithIndonesianNumbers', () {
      final rows = [
        ['Tgl', 'Uraian', 'Debet', 'Kredit'],
        ['05/10/2026', 'Bayar Iqbal', '350.000,00', ''],
        ['06/10/2026', 'DP Empat Coffee', '', '2.000.000,00'],
      ];
      final baris = ImporMutasiBank.parseBaris(rows, tahunDefault: 2026);
      expect(baris.map((b) => b.masuk), [false, true]);
      expect(baris.map((b) => b.nominal), [350000.0, 2000000.0]);
    });

    test('unknownFormatGivesNothingInsteadOfWrongData', () {
      expect(
          ImporMutasiBank.parseBaris([
            ['a', 'b'],
            ['1', '2'],
          ], tahunDefault: 2026),
          isEmpty);
    });
  });
}
