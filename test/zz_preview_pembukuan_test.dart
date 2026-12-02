// SEMENTARA: render preview pembukuan dari data dummy. Tidak di-commit.
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:gudangku/core/laporan_excel.dart';
import 'package:gudangku/core/laporan_indopack.dart';
import 'package:gudangku/main.dart';

import 'contoh_data.dart';

void main() {
  test('preview pembukuan', () async {
    FirestoreSyncManager.disableCloudForTesting = true;
    final db = AppDatabase();
    final repo = IndopackRepository(db);
    await isiContohData(repo);
    final acak = Random(42);
    String tgl(int hari) => '2026-11-${(5 + hari).toString().padLeft(2, '0')}';

    for (final (id, nama, bisnis) in const [('D-1', 'Dummy Satu', 'Kafe Dummy A'), ('D-2', 'Dummy Dua', 'Kafe Dummy B'), ('D-3', 'Dummy Tiga', 'Kafe Dummy C')]) {
      db.store.customers[id] = CustomerEntity(id: id, namaCustomer: nama, namaBisnis: bisnis, alamat: 'Dummy', lokasi: 'Dummy');
    }
    const pelanggan = ['C-JOW', 'C-KUM', 'C-SEN', 'C-BAK', 'D-1', 'D-2', 'D-3'];
    final produk = db.store.products.values.where((p) => p.hargaJual > 0).toList();
    for (var i = 0; i < 14; i++) {
      final p = produk[i % produk.length];
      final qty = (acak.nextInt(8) + 1) * 1000;
      final total = qty * p.hargaJual;
      final id = 'DINV-$i';
      db.store.invoiceItems['$id-1'] = InvoiceItemEntity(id: '$id-1', invoiceId: id, kodeBarang: p.kodeBarang, namaBarang: p.namaBarang, qty: qty,
          hargaSatuan: p.hargaJual, subtotal: total, modalCup: p.hargaBeli, itemType: p.kategori == 'TUTUP' ? 'TUTUP' : 'BODY');
      db.store.invoices[id] = InvoiceEntity(id: id, nomorInvoice: 'IN/IPL/11/26/DUMMY${i.toString().padLeft(2, '0')}', tanggal: tgl(acak.nextInt(25)),
          customerId: pelanggan[i % pelanggan.length], subtotal: total, diskonPersen: 0, diskonNominal: 0, downPayment: total / 2, totalAkhir: total,
          statusPesanan: 'Diproses', statusApproval: 'Disetujui');
    }
    const keluar = [('ONGKIR', 'Ongkir dummy'), ('BAHAN', 'Pembelian bahan dummy'), ('ADMIN', 'Biaya admin dummy'), ('GAJI', 'Gaji dummy'), ('SABLON', 'Jasa sablon dummy')];
    for (var i = 0; i < 40; i++) {
      final masuk = i % 3 == 0;
      final k = keluar[i % keluar.length];
      db.store.cashflowTransactions['DK-$i'] = CashflowTransactionEntity(
          id: 'DK-$i', tanggal: tgl(i * 25 ~/ 40), timestamp: i, tipe: masuk ? 'MASUK' : 'KELUAR',
          nominal: masuk ? (acak.nextInt(20) + 2) * 250000.0 : (acak.nextInt(40) + 1) * 25000.0,
          kategori: masuk ? 'PENJUALAN' : k.$1, keterangan: masuk ? 'Pelunasan invoice dummy ${i ~/ 3 + 1}' : '${k.$2} ${i + 1}',
          metodePembayaran: 'Bank', sumberDana: 'Rekening Dummy', statusApproval: 'Disetujui');
    }
    for (final p in db.store.products.values.toList()) {
      for (var j = 0; j < 4; j++) {
        db.stockMovements.add(StockMovementEntity(id: db.nextMovementId(), tanggal: tgl(acak.nextInt(25)), kodeBarang: p.kodeBarang,
            tipe: j.isEven ? 'MASUK' : 'KELUAR', qty: (acak.nextInt(5) + 1) * 500, referensi: 'Dummy', saldoSetelah: 0));
      }
    }
    final logo = File('assets/logo_ipl.png').readAsBytesSync();
    final bytes = buatPembukuanIndopack(repo, '2026-11-05', '2026-12-04', logo: logo);
    File(Platform.environment['PREVIEW_OUT'] ?? 'build/preview.xlsx').writeAsBytesSync(bytes);
    final dir = File(Platform.environment['PREVIEW_OUT'] ?? 'build/preview.xlsx').parent.path;
    File('$dir/STOK-APP-DUMMY-2.xlsx').writeAsBytesSync(buatStokIndopack(repo, '2026-11-05', '2026-12-04', logo: logo));
    File('$dir/MASTERLIST-APP-DUMMY-2.xlsx').writeAsBytesSync(await LaporanExcel.buat(repo, ModulLaporan.masterlist, '2026-11-05', '2026-12-04', logo: logo));
  });
}
