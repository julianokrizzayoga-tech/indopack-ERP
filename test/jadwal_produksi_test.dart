import 'package:flutter_test/flutter_test.dart';
import 'package:gudangku/core/jadwal_produksi.dart';

void main() {
  group('H4 (P2-4): Fallback kapasitas jadwal produksi', () {
    test('kapasitas harian mengevaluasi jamKerjaHarian: null => fallback 7.0 jam', () {
      final a = JadwalAturan();
      // Senin: 2026-11-16
      final kap = JadwalProduksi.kapasitas(LocalDate(2026, 11, 16), a);
      // Fallback default: 9-17 = 8jam, minus 12-13 break = 7jam kerja efektif
      expect(kap, 7.0,
          reason: 'Fallback default jamKerjaHarian harus menghasilkan 7.0 jam');
    });

    test('kapasitas harian mengevaluasi jamKerjaHarian: custom string => hitung sesuai string', () {
      final a = JadwalAturan();
      final kap = JadwalProduksi.kapasitas(LocalDate(2026, 11, 16), a, jamKerjaHarian: '08:00-16:00;12:00-13:00');
      // 8-16 = 8 jam, minus 12-13 break = 7 jam
      expect(kap, 7.0,
          reason: 'Kapasitas custom jamKerjaHarian harus digunakan');

      final kap2 = JadwalProduksi.kapasitas(LocalDate(2026, 11, 16), a, jamKerjaHarian: '08:00-18:00;12:00-13:00');
      // 8-18 = 10 jam, minus 12-13 break = 9 jam
      expect(kap2, 9.0,
          reason: 'Kapasitas custom jamKerjaHarian (10 jam span) harus menghasilkan 9 jam');
    });

    test('kapasitas harian hari Minggu => 0.0', () {
      final a = JadwalAturan();
      final kap = JadwalProduksi.kapasitas(LocalDate(2026, 11, 15), a); // hari Minggu
      expect(kap, 0.0,
          reason: 'Hari libur (Minggu) kapasitas harus 0.0');
    });

    test('kapasitas harian hari Sabtu => 0.0', () {
      final a = JadwalAturan();
      final kap = JadwalProduksi.kapasitas(LocalDate(2026, 11, 14), a); // hari Sabtu
      expect(kap, 0.0,
          reason: 'Hari libur (Sabtu) kapasitas harus 0.0');
    });
  });
}