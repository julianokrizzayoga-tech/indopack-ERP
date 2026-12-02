import 'package:flutter_test/flutter_test.dart';
import 'package:gudangku/core/entities.dart';
import 'package:gudangku/core/slot_pembayaran.dart';

void main() {
  test('slot pembayaran mengabaikan kredit retur dan pembayaran nol', () {
    const pembayaran = [
      PaymentEntity(
        id: 'DP',
        invoiceId: 'INV-1',
        tanggal: '2026-11-01',
        jumlah: 100,
      ),
      PaymentEntity(
        id: 'KREDIT',
        invoiceId: 'INV-1',
        tanggal: '2026-11-02',
        jumlah: 20,
        metode: 'Kredit Retur',
      ),
      PaymentEntity(
        id: 'KOSONG',
        invoiceId: 'INV-1',
        tanggal: '2026-11-03',
        jumlah: 0,
      ),
      PaymentEntity(
        id: 'PELUNASAN',
        invoiceId: 'INV-1',
        tanggal: '2026-11-04',
        jumlah: 80,
      ),
    ];

    expect(slotPembayaranTerpakai(pembayaran), 2);
  });
}
