import 'package:flutter_test/flutter_test.dart';
import 'package:gudangku/main.dart';

void main() {
  late IndopackRepository r;

  setUp(() async {
    FirestoreSyncManager.disableCloudForTesting = true;
    r = IndopackRepository(AppDatabase());
    await r.saveProduct(const ProductEntity(kodeBarang: 'PET12', namaBarang: 'PET 12 oz', hargaBeli: 1000, stockQty: 500), isNew: true);
    await r.tutupBuku('2026-10-31', '2026-11-05');
  });

  test('tutupBuku.retur: retur customer bertanggal di periode tutup buku ditolak tanpa mengubah stok', () async {
    final stokAwal = r.getProductByKode('PET12')!.stockQty;
    await expectLater(
      r.saveReturBarang(const ReturBarangEntity(id: 'RB-1', kodeBarang: 'PET12', qty: 100, tanggal: '2026-10-15', alasan: 'Cacat', status: 'Selesai', bisaDijual: true)),
      throwsStateError,
    );
    expect(r.getProductByKode('PET12')!.stockQty, stokAwal);
    expect(r.db.store.returBarangs['RB-1']?.status, isNot('Selesai'), reason: 'retur ditolak tidak tersimpan sebagai selesai');
  });

  test('tutupBuku.retur: retur sesudah tanggal tutup buku tetap lolos', () async {
    await r.saveReturBarang(const ReturBarangEntity(id: 'RB-2', kodeBarang: 'PET12', qty: 100, tanggal: '2026-11-06', alasan: 'Cacat', status: 'Selesai', bisaDijual: true));
    expect(r.getProductByKode('PET12')!.stockQty, 600);
  });

  test('tutupBuku.retur: update status ke Selesai di periode tutup buku ditolak', () async {
    await r.saveReturBarang(const ReturBarangEntity(id: 'RB-3', kodeBarang: 'PET12', qty: 100, tanggal: '2026-10-15', alasan: 'Cacat', status: 'Draft', bisaDijual: true));
    await expectLater(
      r.updateReturStatus('RB-3', 'Selesai'),
      throwsStateError,
    );
    expect(r.db.store.returBarangs['RB-3']?.status, 'Draft');
  });
}
