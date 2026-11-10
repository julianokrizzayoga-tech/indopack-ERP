import 'package:flutter_test/flutter_test.dart';
import 'package:gudangku/core/entities.dart';

void main() {
  group('hutangPiutang.supplierIdMigrasi', () {
    test('hutangPiutang.supplierIdMigrasi: fromFirestore membaca supplierId lama ke pihakId', () {
      final dataLama = {
        'tipe': 'HUTANG',
        'pihak': 'PT Pabrik Plastik',
        'keterangan': 'Beli cup',
        'nominal': 1500000.0,
        'tanggal': '2026-10-01',
        'supplierId': 'SUP-OLD-123',
      };

      final hp = HutangPiutangEntity.fromFirestore('HTG-001', dataLama);
      expect(hp.pihakId, 'SUP-OLD-123');
      expect(hp.toFirestoreMap().containsKey('supplierId'), isFalse);
      expect(hp.toFirestoreMap()['pihakId'], 'SUP-OLD-123');
    });

    test('hutangPiutang.supplierIdMigrasi: fromJson membaca supplierId lama ke pihakId', () {
      final jsonLama = {
        'id': 'HTG-002',
        'tipe': 'HUTANG',
        'pihak': 'PT Sumber Jaya',
        'keterangan': 'Beli kardus',
        'nominal': 2000000.0,
        'tanggal': '2026-10-02',
        'status': 'Belum Lunas',
        'createdAt': 1720000000,
        'supplierId': 'SUP-OLD-456',
      };

      final hp = hutangPiutangEntityFromJson(jsonLama);
      expect(hp.pihakId, 'SUP-OLD-456');
      expect(hp.toJson().containsKey('supplierId'), isFalse);
      expect(hp.toJson()['pihakId'], 'SUP-OLD-456');
    });

    test('hutangPiutang.supplierIdMigrasi: pihakId diutamakan jika pihakId dan supplierId ada bersamaan', () {
      final dataKeduanya = {
        'tipe': 'HUTANG',
        'pihak': 'PT Mitra Plastik',
        'nominal': 500000.0,
        'tanggal': '2026-10-03',
        'pihakId': 'SUP-NEW-789',
        'supplierId': 'SUP-OLD-000',
      };

      final hpFirestore = HutangPiutangEntity.fromFirestore('HTG-003', dataKeduanya);
      expect(hpFirestore.pihakId, 'SUP-NEW-789');

      final jsonKeduanya = {
        'id': 'HTG-004',
        'tipe': 'HUTANG',
        'pihak': 'PT Mitra Plastik',
        'keterangan': '',
        'nominal': 500000.0,
        'tanggal': '2026-10-03',
        'status': 'Belum Lunas',
        'createdAt': 1720000000,
        'pihakId': 'SUP-NEW-789',
        'supplierId': 'SUP-OLD-000',
      };

      final hpJson = hutangPiutangEntityFromJson(jsonKeduanya);
      expect(hpJson.pihakId, 'SUP-NEW-789');
    });
  });
}
