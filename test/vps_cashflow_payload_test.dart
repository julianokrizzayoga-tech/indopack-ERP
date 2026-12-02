import 'package:flutter_test/flutter_test.dart';
import 'package:gudangku/core/entities.dart';
import 'package:gudangku/core/firestore_sync_manager.dart';
import 'package:gudangku/core/vps_cashflow_payload.dart';
import 'package:gudangku/core/vps_sync_client.dart';

void main() {
  tearDown(() {
    VpsSyncClient.pushRunner = null;
  });

  test('payload transaksi kas memetakan kontrak API dan ID retry tetap', () {
    const tx = CashflowTransactionEntity(
      id: 'CSH-INV-1-REQ-1',
      tanggal: '2026-11-30',
      nominal: 125000,
      kategori: 'Penjualan',
      tipe: 'MASUK',
      sumberDana: 'BCA Andriansyah',
      keterangan: 'Pembayaran Invoice IPL/26/0001',
      invoiceId: 'INV-1',
      statusApproval: 'Disetujui',
      referensiTransaksi: 'IPL/26/0001',
      oleh: 'admin@indopack.test',
    );

    final payload = buatPayloadCashflowVps(tx);

    expect(payload['id'], tx.id);
    expect(payload['requestId'], tx.id);
    expect(payload['type'], 'in');
    expect(payload['category'], 'Penjualan');
    expect(payload['amount'], 125000);
    expect(payload['rekening'], 'BCA Andriansyah');
    expect(payload['date'], '2026-11-30');
    expect(payload['invoiceId'], 'INV-1');
  });

  test('payload menolak ID tidak sah dan nominal nol', () {
    const base = CashflowTransactionEntity(
      id: 'CSH-1',
      tanggal: '2026-11-30',
      nominal: 10,
      kategori: 'Operasional',
      tipe: 'KELUAR',
    );

    expect(
      () => buatPayloadCashflowVps(base.copyWith(id: 'kas/1')),
      throwsArgumentError,
    );
    expect(
      () => buatPayloadCashflowVps(base.copyWith(nominal: 0)),
      throwsArgumentError,
    );
  });

  test(
    'kas menunggu persetujuan tidak dikirim ke saldo dan jurnal VPS',
    () async {
      final pushed = <Map<String, dynamic>>[];
      VpsSyncClient.enabled = true;
      VpsSyncClient.pushRunner = (endpoint, payload) async {
        expect(endpoint, 'transactions');
        pushed.add(payload);
        return {'success': true};
      };
      const approved = CashflowTransactionEntity(
        id: 'CSH-APPROVED',
        tanggal: '2026-11-30',
        nominal: 1000,
        kategori: 'Penjualan',
        tipe: 'MASUK',
        statusApproval: 'Disetujui',
      );
      const pending = CashflowTransactionEntity(
        id: 'CSH-PENDING',
        tanggal: '2026-11-30',
        nominal: 2000,
        kategori: 'Operasional',
        tipe: 'KELUAR',
        statusApproval: 'Menunggu Persetujuan',
      );

      await FirestoreSyncManager.syncCashflowTransaction(approved);
      await FirestoreSyncManager.syncCashflowTransaction(pending);
      await Future<void>.delayed(Duration.zero);

      expect(pushed, hasLength(1));
      expect(pushed.single['id'], 'CSH-APPROVED');
    },
  );
}
