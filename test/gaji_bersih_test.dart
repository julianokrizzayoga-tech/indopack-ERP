import 'package:flutter_test/flutter_test.dart';
import 'package:gudangku/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late IndopackRepository repo;

  setUp(() async {
    FirestoreSyncManager.disableCloudForTesting = true;
    repo = IndopackRepository(AppDatabase());
  });

  test('gaji.bersih: gaji 3 jt potong kasbon 500 rb -> kas keluar 2,5 jt satu baris, saldo 1210 turun 500 rb', () async {
    const k = KaryawanEntity(
      id: 'K-BUDI',
      nama: 'Budi',
      skema: 'TETAP',
      gajiPokok: 3000000,
    );
    await repo.simpanKaryawan(k);

    // 1. Beri kasbon 500 rb
    await repo.beriKasbon(k, 500000, tanggal: '2026-11-01');
    expect(repo.sisaKasbon(k), 500000);

    // Jurnal sebelum gajian: Piutang kasbon (1210) bertambah 500 rb
    await repo.postingJurnal('2026-11-01');
    var lap = (await repo.laporanJurnal('2026-11-01', '2026-11-30'))!;
    double saldo(String akun) =>
        lap.laporan.neracaSaldo.firstWhere((ns) => ns.akun == akun, orElse: () => SaldoAkun(akun, 0, 0)).saldo;

    expect(saldo(Akun.PIUTANG_LAIN), closeTo(500000, 0.5));
    expect(saldo(Akun.KAS), closeTo(-500000, 0.5));

    // 2. Hitung gaji: bruto 3 jt, kasbon 500 rb, dibayar 2,5 jt
    final r = repo.hitungGaji(k, DateTime(2026, 11, 1), DateTime(2026, 11, 30), label: 'Nov 2026');
    expect(r.bruto, 3000000);
    expect(r.kasbon, 500000);
    expect(r.dibayar, 2500000);

    // 3. Bayar gaji
    await repo.bayarGaji(r, tanggal: '2026-11-30');

    // Sisa kasbon harus 0
    expect(repo.sisaKasbon(k), 0);

    // Kas gaji hanya SATU baris kas keluar 2,5 jt (bukan 3 jt dan tidak ada kas masuk kasbon)
    final kasGaji = repo.db.store.cashflowTransactions.values.where((tx) => tx.kategori == 'Gaji').toList();
    expect(kasGaji.length, 1, reason: 'Hanya satu baris kas untuk pembayaran gaji');
    expect(kasGaji.first.nominal, 2500000, reason: 'Kas keluar sebesar nominal bersih yang dibayar');
    expect(kasGaji.first.tipe, 'KELUAR');

    // Tidak ada kas masuk palsu dari potong kasbon
    final kasMasuk = repo.db.store.cashflowTransactions.values.where((tx) => tx.tipe == 'MASUK').toList();
    expect(kasMasuk, isEmpty, reason: 'Tidak ada kas masuk palsu dari pelunasan kasbon');

    // Total baris kas di store hanya 2: beri kasbon (500 rb) dan bayar gaji bersih (2,5 jt)
    expect(repo.db.store.cashflowTransactions.length, 2);

    // 4. Periksa pembukuan & jurnal
    await repo.postingJurnal('2026-11-30');
    lap = (await repo.laporanJurnal('2026-11-01', '2026-11-30'))!;

    // Saldo kasbon (1210) harus turun 500 rb -> kembali ke 0
    expect(saldo(Akun.PIUTANG_LAIN), closeTo(0.0, 0.5), reason: 'Saldo 1210 harus 0 setelah dipotong gaji');

    // Beban gaji harus bruto 3 jt (baik di BEBAN_UMUM atau BIAYA_OPERASIONAL)
    final bebanGaji = saldo(Akun.BEBAN_UMUM) > 0 ? saldo(Akun.BEBAN_UMUM) : saldo(Akun.BIAYA_OPERASIONAL);
    expect(bebanGaji, closeTo(3000000, 0.5), reason: 'Beban gaji tercatat penuh (bruto) 3 jt');

    // Kas keluar riil total 3 jt (500 rb kasbon + 2,5 jt gaji)
    expect(saldo(Akun.KAS), closeTo(-3000000, 0.5));

    // Verifikasi struktur baris jurnal gaji: Dr Beban Gaji 3 jt / Cr 1210 500 rb / Cr Kas 2,5 jt
    final jGaji = lap.jurnal.firstWhere((j) => j.jurnal.referensi.contains('GAJI-') || j.jurnal.keterangan.contains('Gaji'));
    final totalDebet = jGaji.baris.fold<double>(0.0, (s, b) => s + b.debit);
    final totalKredit = jGaji.baris.fold<double>(0.0, (s, b) => s + b.kredit);
    expect(totalDebet, closeTo(3000000, 0.5));
    expect(totalKredit, closeTo(3000000, 0.5));

    final b1210 = jGaji.baris.where((b) => b.akun == Akun.PIUTANG_LAIN).firstOrNull;
    expect(b1210, isNotNull);
    expect(b1210!.kredit, closeTo(500000, 0.5));

    final bKas = jGaji.baris.where((b) => b.akun == Akun.KAS).firstOrNull;
    expect(bKas, isNotNull);
    expect(bKas!.kredit, closeTo(2500000, 0.5));
  });
}
