import 'package:flutter_test/flutter_test.dart';
import 'package:gudangku/main.dart';

void main() {
  setUp(() => FirestoreSyncManager.disableCloudForTesting = true);

  test('simpan & jadikan customer menjaga sumber dan waktu dibuat prospek', () async {
    final r = IndopackRepository(AppDatabase());
    await r.simpanProspek(const ProspekEntity(id: 'P-1', nama: 'Kopi Senandika', wa: '0812', sumber: 'Instagram', createdAt: 111));
    final id = await r.jadikanCustomer(r.db.store.prospeks['P-1']!);
    final p = r.db.store.prospeks['P-1']!;
    expect(p.sumber, 'Instagram');
    expect(p.createdAt, 111);
    expect(p.tahap, 'Deal');
    expect(p.customerId, id);
    expect(r.db.store.customers[id]!.namaCustomer, 'Kopi Senandika');
  });
}
