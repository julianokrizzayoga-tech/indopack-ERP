import 'package:flutter_test/flutter_test.dart';
import 'package:gudangku/main.dart';

void main() {
  setUp(() {
    FirestoreSyncManager.disableCloudForTesting = true;
    FirestoreSyncManager.bulanJendelaSinkron = 12;
    FirestoreSyncManager.ambilDokumenOverride = null;
  });

  tearDown(() {
    FirestoreSyncManager.bulanJendelaSinkron = 12;
    FirestoreSyncManager.ambilDokumenOverride = null;
  });

  test('I6: batasTanggalSinkron dan masukJendelaSinkron menyaring data > 12 bulan', () {
    final acuan = DateTime(2026, 11, 16);
    expect(FirestoreSyncManager.bulanJendelaSinkron, 12);
    expect(FirestoreSyncManager.batasTanggalSinkron(acuan), '2025-11-16');

    expect(
      FirestoreSyncManager.masukJendelaSinkron(
        {'tanggal': '2025-11-16'},
        acuan: acuan,
      ),
      isTrue,
    );
    expect(
      FirestoreSyncManager.masukJendelaSinkron(
        {'tanggal': '17/11/2025'},
        acuan: acuan,
      ),
      isTrue,
    );
    expect(
      FirestoreSyncManager.masukJendelaSinkron(
        {'tanggal': '2025-11-15', 'statusPesanan': 'Selesai'},
        acuan: acuan,
      ),
      isFalse,
    );
    // Transaksi lama tapi statusnya masih aktif tetap masuk jendela sinkron
    expect(
      FirestoreSyncManager.masukJendelaSinkron(
        {'tanggal': '2024-05-01', 'statusPesanan': 'Proses Produksi'},
        acuan: acuan,
        statusAktif: const {'Proses Produksi', 'Menunggu DP'},
      ),
      isTrue,
    );
  });

  test('I6: ambilDokumen & ambilInvoiceLama mengambil arsip lama secara on-demand', () async {
    FirestoreSyncManager.ambilDokumenOverride = (col, id) async {
      if (col == 'invoices' && id == 'INV-ARSIP-2024') {
        return {
          'nomorInvoice': 'INV/2024/001',
          'tanggal': '2024-03-10',
          'customerId': 'C-OLD',
          'subtotal': 500000,
          'totalAkhir': 500000,
          'statusPesanan': 'Selesai',
          'statusApproval': 'Disetujui',
        };
      }
      return null;
    };

    final raw = await FirestoreSyncManager.ambilDokumen('invoices', 'INV-ARSIP-2024');
    expect(raw, isNotNull);
    expect(raw!['nomorInvoice'], 'INV/2024/001');

    final inv = await FirestoreSyncManager.ambilInvoiceLama('INV-ARSIP-2024');
    expect(inv, isNotNull);
    expect(inv!.id, 'INV-ARSIP-2024');
    expect(inv.nomorInvoice, 'INV/2024/001');
    expect(inv.totalAkhir, 500000.0);

    final hilang = await FirestoreSyncManager.ambilInvoiceLama('TIDAK-ADA');
    expect(hilang, isNull);
  });
}
