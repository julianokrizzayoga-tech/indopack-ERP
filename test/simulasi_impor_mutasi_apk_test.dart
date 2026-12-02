import 'package:flutter_test/flutter_test.dart';
import 'package:gudangku/main.dart';

void main() {
  test('Simulasi APK staging: impor CSV mutasi bank massal, anti-duplikat, isi keterangan & kategori per transaksi, dan verifikasi kas + jurnal', () async {
    FirestoreSyncManager.disableCloudForTesting = true;
    final repo = IndopackRepository(AppDatabase());

    // 1. Dummy CSV mutasi rekening koran BCA (5 transaksi: 1 masuk, 4 keluar)
    const csvDummy = '''
Tanggal,Keterangan,Cabang,Jumlah,Saldo
20/11/2026,TRSF CR KOPI ABC PELUNASAN,0000,3250000.00 CR,18250000.00
20/11/2026,LALAMOVE KIRIM CUP KOPI ABC,0000,150000.00 DB,18100000.00
20/11/2026,TRSF DB CV PLASTIK JAYA BAHAN,0000,2400000.00 DB,15700000.00
20/11/2026,UPAH SABLON HARIAN TIM,0000,750000.00 DB,14950000.00
20/11/2026,BIAYA ADM BULANAN BCA,0000,15000.00 DB,14935000.00
''';

    final baris = ImporMutasiBank.parseCsv(csvDummy, tahunDefault: 2026);
    expect(baris, hasLength(5));

    // 2. Impor ke APK (rekening BCA Operasional)
    final impor1 = await repo.imporMutasiBank(baris, rekening: 'BCA Operasional');
    expect(impor1, 5);
    expect(repo.getAllBankMutations(), hasLength(5));

    // 3. Impor ulang CSV yang sama persis -> wajib 0 duplikat
    final imporUlang = await repo.imporMutasiBank(baris, rekening: 'BCA Operasional');
    expect(imporUlang, 0);
    expect(repo.getAllBankMutations(), hasLength(5));

    // 4. Masukkan kategori & keterangan per transaksi seperti form _KartuCatatMutasi di RekonsiliasiScreen
    final mutasi = repo.getAllBankMutations();
    BankMutationEntity cari(String kata) =>
        mutasi.firstWhere((m) => m.keterangan.toUpperCase().contains(kata));

    final dicatat = await repo.catatMutasiKeKas(
      [
        (
          mutasiId: cari('KOPI ABC PELUNASAN').id,
          kategori: 'Pendapatan Lain',
          keterangan: 'Pelunasan Kopi ABC via BCA',
        ),
        (
          mutasiId: cari('LALAMOVE').id,
          kategori: 'Ongkir',
          keterangan: 'Ongkir Lalamove kirim 5 dus Kopi ABC',
        ),
        (
          mutasiId: cari('PLASTIK JAYA').id,
          kategori: 'Pembelian Stok',
          keterangan: 'Bayar bahan baku cup CV Plastik Jaya',
        ),
        (
          mutasiId: cari('UPAH SABLON').id,
          kategori: 'Gaji & Upah',
          keterangan: 'Jasa sablon harian operator',
        ),
        (
          mutasiId: cari('BIAYA ADM').id,
          kategori: 'Operasional',
          keterangan: 'Biaya admin bulanan rekening BCA',
        ),
      ],
      rekeningBawaan: 'BCA Operasional',
    );
    expect(dicatat, 5);

    // 5. Verifikasi seluruh mutasi berstatus cocok & masuk buku kas dengan keterangan masing-masing
    expect(repo.getAllBankMutations().every((m) => (m.matchedTransactionId ?? '').isNotEmpty), isTrue);
    final kas = repo.db.store.cashflowTransactions.values.toList();
    expect(kas, hasLength(5));

    final totalMasuk = kas.where((t) => t.tipe == 'MASUK').fold(0.0, (s, t) => s + t.nominal);
    final totalKeluar = kas.where((t) => t.tipe == 'KELUAR').fold(0.0, (s, t) => s + t.nominal);
    expect(totalMasuk, 3250000);
    expect(totalKeluar, 3315000);
    expect(kas.any((t) => t.keterangan.contains('Ongkir Lalamove kirim 5 dus Kopi ABC') && t.kategori == 'Ongkir'), isTrue);
    expect(kas.any((t) => t.keterangan.contains('Bayar bahan baku cup CV Plastik Jaya') && t.kategori == 'Pembelian Stok'), isTrue);
  });
}
