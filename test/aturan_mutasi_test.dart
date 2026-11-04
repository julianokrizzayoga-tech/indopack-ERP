import 'package:flutter_test/flutter_test.dart';
import 'package:gudangku/core/aturan_mutasi.dart';
import 'package:gudangku/main.dart';

void main() {
  late AppDatabase db;
  late IndopackRepository repo;

  BankMutationEntity mutasi(String id, String ket, double nominal, {bool masuk = false}) =>
      BankMutationEntity(id: id, tanggal: '2026-11-03', nominal: nominal, keterangan: '${masuk ? PREFIX_MUTASI_MASUK : PREFIX_MUTASI_KELUAR}$ket');

  setUp(() {
    FirestoreSyncManager.disableCloudForTesting = true;
    db = AppDatabase();
    repo = IndopackRepository(db);
  });

  test('cocok per kata utuh, tanpa beda huruf besar, dan sesuai arah uang', () {
    const a = AturanMutasi(kata: 'pln', masuk: false, kategori: 'Listrik');
    expect(a.cocok('TRSF E-BANKING DB PLN 1234', false), isTrue);
    expect(a.cocok('TRSF E-BANKING CR PLN 1234', true), isFalse, reason: 'arah beda');
    expect(a.cocok('KAPLNA JAYA', false), isFalse, reason: 'bukan kata utuh');
  });

  test('dua aturan berbeda cocok = perlu dicek manusia', () {
    const pln = AturanMutasi(kata: 'PLN', masuk: false, kategori: 'Listrik');
    const spbu = AturanMutasi(kata: 'SPBU', masuk: false, kategori: 'Bensin & ongkir');
    expect(aturanCocok([pln, spbu], 'BAYAR PLN', false), pln);
    expect(aturanCocok([pln, spbu], 'PLN DAN SPBU', false), isNull);
    expect(aturanCocok([pln, spbu], 'LAINNYA', false), isNull);
  });

  test('tulis lalu baca tetap sama; baris rusak dilewati', () {
    const l = [
      AturanMutasi(kata: 'PLN', masuk: false, kategori: 'Listrik', keterangan: 'Bayar listrik'),
      AturanMutasi(kata: 'BUNGA', masuk: true, kategori: 'Bunga bank'),
    ];
    final b = bacaAturanMutasi('${tulisAturanMutasi(l)}\nrusak');
    expect(b.map((a) => (a.kata, a.masuk, a.kategori, a.keterangan)), [('PLN', false, 'Listrik', 'Bayar listrik'), ('BUNGA', true, 'Bunga bank', '')]);
    expect(bacaAturanMutasi(''), isEmpty);
    expect(bacaAturanMutasi(tulisAturanMutasi(const [AturanMutasi(kata: 'A|B', masuk: false, kategori: 'K')])).single.kata, 'A/B');
  });

  test('simpan aturan menolak kata pendek, kategori kosong, dan duplikat', () async {
    await expectLater(repo.simpanAturanMutasi(const [AturanMutasi(kata: 'AB', masuk: false, kategori: 'K')]), throwsArgumentError);
    await expectLater(repo.simpanAturanMutasi(const [AturanMutasi(kata: 'PLN', masuk: false, kategori: ' ')]), throwsArgumentError);
    await expectLater(
        repo.simpanAturanMutasi(const [AturanMutasi(kata: 'PLN', masuk: false, kategori: 'K'), AturanMutasi(kata: 'pln', masuk: false, kategori: 'L')]), throwsArgumentError);
    await repo.simpanAturanMutasi(const [AturanMutasi(kata: 'PLN', masuk: false, kategori: 'Listrik'), AturanMutasi(kata: 'PLN', masuk: true, kategori: 'Refund')]);
    expect(repo.aturanMutasi.length, 2);
  });

  test('catat semua yang cocok: masuk kas sekali, keterangan aturan, sisanya tinggal', () async {
    await repo.simpanAturanMutasi(const [
      AturanMutasi(kata: 'PLN', masuk: false, kategori: 'Listrik', keterangan: 'Bayar listrik'),
      AturanMutasi(kata: 'SPBU', masuk: false, kategori: 'Bensin & ongkir'),
    ]);
    db.bankMutations.addAll([mutasi('M1', 'TRSF DB PLN 123', 500000), mutasi('M2', 'DEBIT SPBU PERTAMINA', 150000), mutasi('M3', 'TRSF KE BUDI', 75000)]);

    expect(repo.mutasiSiapAturan(db.bankMutations).map((x) => x.mutasi.id), ['M1', 'M2']);
    expect(repo.saranKategoriMutasi(db.bankMutations[0]), 'Listrik');

    expect(await repo.catatMutasiSesuaiAturan(List.of(db.bankMutations), rekeningBawaan: 'BCA'), 2);
    final kas = db.store.cashflowTransactions.values.toList();
    expect(kas.map((t) => (t.kategori, t.tipe, t.nominal, t.keterangan, t.sumberDana)).toSet(), {
      ('Listrik', 'KELUAR', 500000.0, 'Bayar listrik', 'BCA'),
      ('Bensin & ongkir', 'KELUAR', 150000.0, 'DEBIT SPBU PERTAMINA', 'BCA'),
    });
    expect(db.bankMutations.where((m) => m.isMatched).map((m) => m.id), ['M1', 'M2']);

    await repo.catatMutasiSesuaiAturan(List.of(db.bankMutations));
    expect(db.store.cashflowTransactions.length, 2, reason: 'tidak tercatat dua kali');
  });

  test('nominal sama dengan sisa tagihan tidak ikut otomatis, tetap lewat pelunasan', () async {
    await repo.simpanAturanMutasi(const [AturanMutasi(kata: 'SETOR', masuk: true, kategori: 'Pendapatan lain')]);
    db.store.invoices['I1'] = const InvoiceEntity(
        id: 'I1', nomorInvoice: 'INV/1', customerId: 'C1', tanggal: '2026-11-01', subtotal: 300000, totalAkhir: 300000, remainingAmount: 300000, statusApproval: 'Disetujui', statusPesanan: 'Dikirim');
    db.bankMutations.addAll([mutasi('M1', 'SETOR TOKO A', 300000, masuk: true), mutasi('M2', 'SETOR LAIN', 90000, masuk: true)]);
    expect(repo.mutasiSiapAturan(db.bankMutations).map((x) => x.mutasi.id), ['M2']);
  });
}
