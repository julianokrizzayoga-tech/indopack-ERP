import 'package:flutter_test/flutter_test.dart';
import 'package:gudangku/core/status_jurnal.dart';
import 'package:gudangku/main.dart';

void main() {
  JurnalEntity jurnal(String tgl, {int dibuat = 1000}) =>
      JurnalEntity(id: 'J$tgl', kunci: 'K$tgl', versi: 1, tanggal: tgl, referensi: '-', keterangan: '-', sidikJari: '', createdAt: dibuat);
  CashflowTransactionEntity kas(String tgl) =>
      CashflowTransactionEntity(id: 'C$tgl', tanggal: tgl, nominal: 1000, kategori: 'Listrik', tipe: 'KELUAR', metodePembayaran: 'Transfer Bank', keterangan: '-');

  test('statusJurnal.tertinggal: kas lebih baru dari jurnal terakhir', () {
    final s = hitungStatusJurnal([jurnal('2026-11-01', dibuat: 5), jurnal('2026-11-03', dibuat: 9)], [kas('2026-11-06')], const []);
    expect(s.jurnalSampai, '2026-11-03');
    expect(s.transaksiSampai, '2026-11-06');
    expect(s.hariTertinggal, 3);
    expect(s.dipostingPada, 9);
  });

  test('statusJurnal.terkini: jurnal sudah sampai transaksi terbaru', () {
    expect(hitungStatusJurnal([jurnal('2026-11-06')], [kas('2026-11-06')], const []).hariTertinggal, 0);
  });

  test('statusJurnal.belumAda: ada transaksi tapi belum pernah posting', () {
    final s = hitungStatusJurnal(const [], [kas('2026-11-06')], const []);
    expect(s.jurnalSampai, isNull);
    expect(s.hariTertinggal, greaterThan(0));
  });
}
