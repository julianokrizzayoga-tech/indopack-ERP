import 'package:flutter_test/flutter_test.dart';
import 'package:gudangku/core/impor_struk_massal.dart';
import 'package:gudangku/core/vps_sync_client.dart';
import 'package:gudangku/main.dart';

void main() {
  late IndopackRepository repo;

  setUp(() {
    FirestoreSyncManager.disableCloudForTesting = true;
    repo = IndopackRepository(AppDatabase());
  });

  test('DraftStrukKas.dariFile membaca petunjuk tanggal, nominal, dan arah uang dari nama file', () {
    final d = DraftStrukKas.dariFile(
      id: 'S-1',
      namaFile: '2026-11-19_nota_ongkir_150000.jpg',
      buktiPath: '/tmp/2026-11-19_nota_ongkir_150000.jpg',
      tanggalDefault: '2026-11-18',
    );
    expect(d.tanggal, '2026-11-19');
    expect(d.nominal, 150000);
    expect(d.masuk, isFalse);
    expect(d.buktiPath, '/tmp/2026-11-19_nota_ongkir_150000.jpg');
  });

  test('simpanBatchStrukKeKas menyimpan banyak struk beserta buktiPath dan menolak referensi duplikat', () async {
    final daftar = [
      const DraftStrukKas(
        id: 'S-1',
        namaFile: 'trf_1.jpg',
        buktiPath: 'bukti/trf_1.jpg',
        tanggal: '2026-11-19',
        nominal: 250000,
        masuk: true,
        kategori: 'Pemasukan usaha',
        keterangan: 'Transfer customer A',
        referensi: 'REF-STRUK-01',
      ),
      const DraftStrukKas(
        id: 'S-2',
        namaFile: 'nota_2.jpg',
        buktiPath: 'bukti/nota_2.jpg',
        tanggal: '2026-11-19',
        nominal: 75000,
        masuk: false,
        kategori: 'Bensin & ongkir',
        keterangan: 'Ongkir Lalamove',
        referensi: 'REF-STRUK-02',
      ),
    ];

    final jml = await repo.simpanBatchStrukKeKas(
      daftar,
      rekening: 'BCA Operasional',
    );
    expect(jml, 2);
    expect(repo.db.store.cashflowTransactions.values, hasLength(2));
    expect(
      repo.db.store.cashflowTransactions.values.any(
        (t) => t.buktiPath == 'bukti/trf_1.jpg' && t.tipe == 'MASUK',
      ),
      isTrue,
    );
    expect(
      repo.db.store.cashflowTransactions.values.any(
        (t) => t.buktiPath == 'bukti/nota_2.jpg' && t.tipe == 'KELUAR',
      ),
      isTrue,
    );

    // Upload ulang referensi yang sama wajib ditolak (cegah duplikat)
    await expectLater(
      repo.simpanBatchStrukKeKas([daftar.first], rekening: 'BCA Operasional'),
      throwsArgumentError,
    );
  });

  test(
    'simpanBatchStrukKeKas menolak nominal <= 0 tanpa mencatat sebagian',
    () async {
      await expectLater(
        repo.simpanBatchStrukKeKas(const [
          DraftStrukKas(
            id: 'S-OK',
            namaFile: 'ok.jpg',
            buktiPath: 'ok.jpg',
            tanggal: '2026-11-19',
            nominal: 50000,
            masuk: true,
            kategori: 'Pemasukan usaha',
            keterangan: 'Valid',
          ),
          DraftStrukKas(
            id: 'S-NOL',
            namaFile: 'kosong.jpg',
            buktiPath: 'kosong.jpg',
            tanggal: '2026-11-19',
            nominal: 0,
            masuk: false,
            kategori: 'Biaya operasional',
            keterangan: 'Belum diisi',
          ),
        ], rekening: 'BCA Operasional'),
        throwsArgumentError,
      );
      expect(repo.db.store.cashflowTransactions, isEmpty);
    },
  );
  test(
    'bukti yang sama tanpa nomor referensi ditolak pada rekening yang sama',
    () async {
      const d = DraftStrukKas(
        id: 'hash-bukti',
        namaFile: 'bukti.jpg',
        buktiPath: 'bukti.jpg',
        tanggal: '2026-11-19',
        nominal: 50000,
        masuk: true,
        kategori: 'Pemasukan usaha',
        keterangan: 'Data dummy',
      );
      expect(await repo.simpanBatchStrukKeKas([d], rekening: 'Mandiri'), 1);
      await expectLater(
        repo.simpanBatchStrukKeKas([d], rekening: ' mandiri '),
        throwsArgumentError,
      );
      expect(repo.db.store.cashflowTransactions, hasLength(1));
      expect(await repo.simpanBatchStrukKeKas([d], rekening: 'BNI'), 1);
    },
  );

  test(
    'batch dengan baris pembayaran invoice gagal sebelum kas manual dicatat',
    () async {
      const d = DraftStrukKas(
        id: 'bukti-1',
        namaFile: 'bukti.jpg',
        buktiPath: 'bukti.jpg',
        tanggal: '2026-11-19',
        nominal: 50000,
        masuk: true,
        kategori: 'Pemasukan usaha',
        keterangan: 'Data dummy',
      );
      await expectLater(
        repo.simpanBatchStrukKeKas([
          d,
          d.copyWith(invoiceId: 'INVOICE-TIDAK-ADA'),
        ], rekening: 'Mandiri'),
        throwsArgumentError,
      );
      expect(repo.db.store.cashflowTransactions, isEmpty);
    },
  );

  test(
    'Batch 1: penolakan VPS tidak meninggalkan mutasi kas lokal dan retry memakai requestId stabil',
    () async {
      addTearDown(() => VpsSyncClient.batchStrukRunner = null);
      final payloads = <Map<String, dynamic>>[];
      var failNext = true;
      VpsSyncClient.batchStrukRunner = (payload) async {
        payloads.add(payload);
        if (failNext) {
          throw StateError('Batch struk ditolak VPS (HTTP 409): periode dikunci');
        }
        return {'success': true, 'data': {'count': 1}};
      };

      const d = DraftStrukKas(
        id: 'S-VPS-1',
        namaFile: 'struk_vps.png',
        buktiPath: 'bukti-vps:0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef',
        tanggal: '2026-11-19',
        nominal: 150000,
        masuk: false,
        kategori: 'Biaya operasional',
        keterangan: 'Bensin kurir',
        referensi: 'REF-VPS-1',
      );

      await expectLater(
        repo.simpanBatchStrukKeKas([d], rekening: '1102 Bank BCA', requestId: 'REQ-STABIL-1'),
        throwsStateError,
      );
      expect(repo.db.store.cashflowTransactions, isEmpty);

      failNext = false;
      final saved = await repo.simpanBatchStrukKeKas(
        [d],
        rekening: '1102 Bank BCA',
        requestId: 'REQ-STABIL-1',
      );
      expect(saved, 1);
      expect(payloads, hasLength(2));
      expect(payloads[0]['requestId'], 'REQ-STABIL-1');
      expect(payloads[1]['requestId'], 'REQ-STABIL-1');
      expect(repo.db.store.cashflowTransactions, hasLength(1));
    },
  );
}
