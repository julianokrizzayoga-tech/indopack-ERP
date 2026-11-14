import 'package:flutter_test/flutter_test.dart';
import 'package:gudangku/core/batas_kredit.dart';
import 'package:gudangku/core/tindak_lanjut.dart';
import 'package:gudangku/main.dart';

void main() {
  late IndopackRepository r;

  setUp(() async {
    FirestoreSyncManager.disableCloudForTesting = true;
    r = IndopackRepository(AppDatabase());
    r.db.store.customers['C1'] = const CustomerEntity(
      id: 'C1',
      namaCustomer: 'Kopi Kenangan',
      batasKredit: 20000000,
      bolehTanpaDp: true,
    );
  });

  test('sisaPiutang: invoice 10 jt, DP 3 jt, kredit retur 1 jt -> sisa 6 jt di batas kredit, antrean tagih, umur piutang, dan cek konsistensi', () async {
    const inv = InvoiceEntity(
      id: 'INV-10JT',
      nomorInvoice: 'INV/2611/0010',
      customerId: 'C1',
      tanggal: '2026-11-01',
      subtotal: 10000000,
      totalAkhir: 10000000,
      remainingAmount: 10000000,
      statusApproval: 'Disetujui',
      statusPesanan: 'Diproses',
      tanggalKirim: '2026-11-02',
      dueDate: 1762819200000, // 2026-11-10
      createdAt: 1,
    );
    r.db.store.invoices['INV-10JT'] = inv;

    // DP 3 jt
    r.db.store.payments['PAY-DP'] = const PaymentEntity(
      id: 'PAY-DP',
      invoiceId: 'INV-10JT',
      tanggal: '2026-11-01',
      jumlah: 3000000,
      metode: 'Transfer Bank BCA',
    );
    r.db.store.cashflowTransactions['TX-DP'] = const CashflowTransactionEntity(
      id: 'TX-DP',
      invoiceId: 'INV-10JT',
      tanggal: '2026-11-01',
      nominal: 3000000,
      tipe: 'MASUK',
      kategori: 'Down Payment (DP)',
      metodePembayaran: 'Transfer Bank BCA',
    );

    // Kredit retur 1 jt dialokasikan
    r.db.store.payments['PAY-KREDIT'] = const PaymentEntity(
      id: 'PAY-KREDIT',
      invoiceId: 'INV-10JT',
      tanggal: '2026-11-02',
      jumlah: 1000000,
      metode: METODE_KREDIT_RETUR,
      catatan: 'Potong kredit retur',
    );

    // 1. Fungsi sisaPiutang harus mengembalikan 6 jt
    expect(r.sisaPiutang(inv), equals(6000000.0), reason: '10 jt - 3 jt DP - 1 jt kredit retur = 6 jt');

    // 2. Batas kredit harus menghitung piutang 6 jt (bukan 10 jt atau remainingAmount lama)
    expect(r.piutangCustomer('C1'), equals(6000000.0), reason: 'piutangCustomer harus 6 jt');

    // 3. Antrean tagih harus menampilkan sisa 6 jt
    final tagih = r.antreanTagih('2026-11-11');
    expect(tagih, isNotEmpty);
    expect(tagih.first.sisa, equals(6000000.0), reason: 'sisa di antrean tagih harus 6 jt');

    // 4. Umur piutang harus menampilkan sisa 6 jt
    final umur = await r.umurPiutang('2026-11-11');
    expect(umur, isNotEmpty);
    expect(umur.first.total, equals(6000000.0), reason: 'total di umur piutang harus 6 jt');

    // 5. Cek konsistensi Piutang Usaha hijau di laporan jurnal
    await r.postingJurnal('2026-11-30');
    final lap = (await r.laporanJurnal('2026-01-01', '2026-12-31'))!;
    final cekPtg = lap.cek.firstWhere((c) => c.nama.toLowerCase().contains('piutang'));
    expect(cekPtg.menurutJurnal, closeTo(cekPtg.menurutData, 0.5), reason: 'cek Piutang Usaha harus seimbang');
    expect(cekPtg.menurutData, equals(6000000.0), reason: 'piutang data = 6 jt');
  });
}
