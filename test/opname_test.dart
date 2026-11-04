import 'package:flutter_test/flutter_test.dart';
import 'package:gudangku/core/opname.dart';
import 'package:gudangku/main.dart';

void main() {
  late AppDatabase db;
  late IndopackRepository repo;

  setUp(() {
    FirestoreSyncManager.disableCloudForTesting = true;
    db = AppDatabase();
    repo = IndopackRepository(db);
    db.store.products['CUP'] = const ProductEntity(kodeBarang: 'CUP', namaBarang: 'Cup', stockQty: 1000, hargaBeli: 400);
    db.store.products['LID'] = const ProductEntity(kodeBarang: 'LID', namaBarang: 'Tutup', stockQty: 500, hargaBeli: 100);
  });

  int stok(String k) => db.store.products[k]!.stockQty;
  void kurangiStok(String k, int n) => db.store.products[k] = db.store.products[k]!.copyWith(stockQty: stok(k) - n);

  test('fisikAkhir memperhitungkan mutasi sesudah dihitung', () {
    expect(fisikAkhir(1000, 1000, 800), 800, reason: 'terkirim 200 sesudah dihitung');
    expect(fisikAkhir(990, 1000, 800), 790, reason: 'selisih -10 tetap terbawa');
    expect(fisikAkhir(1000, 1000, 1500), 1500, reason: 'barang masuk sesudah dihitung');
    expect(fisikAkhir(10, 100, 0), 0, reason: 'tidak boleh minus');
  });

  test('kiriman saat sesi tidak menimpa stok', () async {
    final snapshot = {'CUP': 1000};
    kurangiStok('CUP', 200); // terkirim sesudah dihitung
    final b = repo.barisOpname({'CUP': 1000}, snapshot);
    expect((b.single.fisik, b.single.selisih, b.single.adaMutasiSesudahHitung), (800, 0, true));
    await repo.tutupSesiOpname(b, alasan: '', oleh: 'admin', batasAcc: batasAccOpnameAdmin);
    expect(stok('CUP'), 800);
  });

  test('sesi lama tanpa catatan stok: hitungan dipakai apa adanya', () {
    final b = repo.barisOpname({'CUP': 950}, const {}).single;
    expect((b.fisik, b.selisih, b.nilai), (950, -50, 20000.0));
  });

  test('admin: selisih kecil langsung, selisih besar menunggu ACC', () async {
    final b = repo.barisOpname({'CUP': 700, 'LID': 490}, {'CUP': 1000, 'LID': 500});
    final h = await repo.tutupSesiOpname(b, alasan: 'Rusak', oleh: 'admin', batasAcc: batasAccOpnameAdmin);
    expect((h.disesuaikan, h.menunggu), (1, 1));
    expect(stok('LID'), 490, reason: 'Rp 1.000 di bawah batas');
    expect(stok('CUP'), 1000, reason: 'Rp 120.000 menunggu Owner');
    final p = repo.permintaanOpnameMenunggu.single;
    expect((p.kodeBarang, p.alasan, p.nilai, p.oleh), ('CUP', 'Rusak', 120000.0, 'admin'));
  });

  test('operator: semua selisih menunggu ACC; owner: langsung', () async {
    final hOp = await repo.tutupSesiOpname(repo.barisOpname({'LID': 499}, {'LID': 500}), alasan: 'Hilang', oleh: 'op', batasAcc: 0);
    expect((hOp.disesuaikan, hOp.menunggu, stok('LID')), (0, 1, 500));
    final hOw = await repo.tutupSesiOpname(repo.barisOpname({'CUP': 100}, {'CUP': 1000}), alasan: 'Hilang', oleh: 'own', batasAcc: null);
    expect((hOw.disesuaikan, hOw.menunggu, stok('CUP')), (1, 0, 100));
  });

  test('alasan wajib kalau ada selisih', () async {
    await expectLater(repo.tutupSesiOpname(repo.barisOpname({'CUP': 900}, {'CUP': 1000}), alasan: ' ', oleh: 'a', batasAcc: null), throwsArgumentError);
    final h = await repo.tutupSesiOpname(repo.barisOpname({'CUP': 1000}, {'CUP': 1000}), alasan: '', oleh: 'a', batasAcc: null);
    expect(h.disesuaikan, 0);
  });

  test('setuju memperhitungkan mutasi sampai saat ACC; tolak tidak mengubah stok', () async {
    await repo.tutupSesiOpname(repo.barisOpname({'CUP': 700}, {'CUP': 1000}), alasan: 'Rusak', oleh: 'admin', batasAcc: 0);
    kurangiStok('CUP', 100); // terkirim sambil menunggu Owner
    final id = repo.permintaanOpnameMenunggu.single.id;
    await repo.setujuiOpname(id, oleh: 'owner');
    expect(stok('CUP'), 600);
    expect(repo.permintaanOpnameMenunggu, isEmpty);
    expect(db.store.permintaanOpname[id]!.diputuskanOleh, 'owner');
    await repo.setujuiOpname(id, oleh: 'owner');
    expect(stok('CUP'), 600, reason: 'tidak diterapkan dua kali');

    await repo.tutupSesiOpname(repo.barisOpname({'LID': 400}, {'LID': 500}), alasan: 'Hilang', oleh: 'admin', batasAcc: 0);
    final id2 = repo.permintaanOpnameMenunggu.single.id;
    await repo.tolakOpname(id2, oleh: 'owner');
    expect((stok('LID'), db.store.permintaanOpname[id2]!.status), (500, statusOpnameDitolak));
  });

  test('entitas tahan simpan-baca', () {
    const p = PermintaanOpname(id: 'O', kodeBarang: 'CUP', hitungan: 9, sistemSaatHitung: 10, alasan: 'Rusak', nilai: 400, oleh: 'a', tanggal: '2026-11-04');
    final b = permintaanOpnameFromJson(p.toJson());
    expect((b.id, b.hitungan, b.sistemSaatHitung, b.nilai, b.status), ('O', 9, 10, 400.0, statusOpnameMenunggu));
  });
}
