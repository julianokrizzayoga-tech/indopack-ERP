import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gudangku/core/laporan_indopack.dart';
import 'package:gudangku/core/xlsx.dart' as xls;
import 'package:gudangku/main.dart';

void main() {
  late AppDatabase db;
  late IndopackRepository repo;

  ProductEntity cup(String k, String nama, {int stok = 0, String kategori = 'BODY', String material = 'PP'}) => ProductEntity(
      kodeBarang: k, namaBarang: nama, stockQty: stok, hargaBeli: 300, kategori: kategori, material: material, uomDusToPcs: 1000, reorderPoint: 1000, merk: 'ASB');

  StockMovementEntity m(String k, String tipe, int qty, String tgl, {String ref = 'R'}) =>
      StockMovementEntity(id: db.nextMovementId(), tanggal: tgl, kodeBarang: k, tipe: tipe, qty: qty, referensi: ref, saldoSetelah: 0);

  setUp(() {
    FirestoreSyncManager.disableCloudForTesting = true;
    db = AppDatabase();
    repo = IndopackRepository(db);
  });

  test('periode tutup buku: tanggal 5 sampai tanggal 4 bulan berikutnya', () {
    expect(periodeIndopack(DateTime(2026, 11, 6)), ('2026-11-05', '2026-12-04'));
    expect(periodeIndopack(DateTime(2026, 11, 4)), ('2026-10-05', '2026-11-04'));
    expect(periodeIndopack(DateTime(2026, 1, 2)), ('2025-12-05', '2026-01-04'));
  });

  test('status mengikuti rumus file Indopack', () {
    expect((statusStok(0, 1000), statusStok(999, 1000), statusStok(1000, 1000)), ('HABIS', 'RESTOCK', 'AMAN'));
    expect((statusPiutang(1000, 1000), statusPiutang(1000, 500), statusPiutang(1000, 0)), ('LUNAS', 'DP 50%', 'BELUM LUNAS'));
  });

  test('kategori barang mengikuti pengelompokan stok Indopack', () {
    expect(kategoriStokIndopack(cup('A', 'PP 14 OZ')), 'CUP PP');
    expect(kategoriStokIndopack(cup('B', 'PP INJECT 12 OZ')), 'CUP PP Inject');
    expect(kategoriStokIndopack(cup('C', 'PET 14 OZ', material: 'PET')), 'CUP PET');
    expect(kategoriStokIndopack(cup('D', 'Paper Cup 8 oz', material: 'Paper')), 'CUP PAPER');
    expect(kategoriStokIndopack(cup('E', 'Sippy', kategori: 'TUTUP')), 'LID');
  });

  test('stok awal dihitung mundur, opname mengikuti selisih, mutasi di luar periode tidak masuk kolom', () {
    db.store.products['A'] = cup('A', 'PP 14 OZ', stok: 1300);
    db.stockMovements.addAll([
      m('A', 'MASUK', 9000, '2026-10-20'), // sebelum periode: sudah termasuk stok awal
      m('A', 'MASUK', 1000, '2026-11-06'),
      m('A', 'KELUAR', 500, '2026-11-07 10:00:00'),
      m('A', 'OPNAME', 200, '2026-11-08', ref: 'Stok Opname Gudang (Selisih: -200)'),
      m('A', 'KELUAR', 100, '2026-12-10'), // sesudah periode
    ]);
    final b = ringkasStokIndopack(repo, '2026-11-05', '2026-12-04').single;
    expect(b.awal, 1100, reason: '1300 + 100 + 200 + 500 - 1000');
    expect(b.masuk, {'2026-11-06': 1000});
    expect(b.keluar, {'2026-11-07': 500, '2026-11-08': 200});
    expect(b.sisa, 1400, reason: 'sisa di akhir periode, sebelum keluar tanggal 10 Des');
  });

  test('barang pesanan tercatat keluar di hari produksi selesai, dan tidak dihitung lagi saat dikirim', () {
    db.store.products['A'] = cup('A', 'PP 14 OZ', stok: 1000);
    db.store.invoices['I'] = const InvoiceEntity(id: 'I', nomorInvoice: 'INV-1', tanggal: '2026-11-05', customerId: 'C', subtotal: 1, diskonPersen: 0, diskonNominal: 0, downPayment: 0, totalAkhir: 1, statusPesanan: 'Diproses', statusApproval: 'Disetujui');
    db.store.productionTasks['T'] = ProductionTaskEntity(id: 'T', nomorTask: 'PRD-1', kodeBarang: 'A', namaBarang: 'PP 14 OZ', qtyTarget: 300, deadlineTanggal: '2026-11-06', status: 'Selesai', selesaiTimestamp: DateTime(2026, 11, 6, 15).millisecondsSinceEpoch);
    db.taskInvoiceRefs.add(ProductionTaskInvoiceCrossRef(taskId: 'T', invoiceId: 'I', qtyDefisit: 0));

    final belumDikirim = ringkasStokIndopack(repo, '2026-11-05', '2026-12-04').single;
    expect(belumDikirim.keluar, {'2026-11-06': 300});
    expect((belumDikirim.awal, belumDikirim.sisa), (1000, 700));

    db.store.products['A'] = cup('A', 'PP 14 OZ', stok: 700);
    db.stockMovements.add(StockMovementEntity(id: db.nextMovementId(), tanggal: '2026-11-08', kodeBarang: 'A', tipe: 'KELUAR', qty: 300, referensi: 'Invoice INV-1', saldoSetelah: 700, invoiceId: 'I'));
    final dikirim = ringkasStokIndopack(repo, '2026-11-05', '2026-12-04').single;
    expect(dikirim.keluar, {'2026-11-06': 300});
    expect((dikirim.awal, dikirim.sisa), (1000, 700));
  });

  test('bahan produksi tidak ikut stok cup', () {
    db.store.products['T'] = cup('T', 'Tinta', kategori: 'Bahan Produksi');
    expect(ringkasStokIndopack(repo, '2026-11-05', '2026-12-04'), isEmpty);
  });

  test('saldo awal kas hanya transaksi sah sebelum periode', () {
    CashflowTransactionEntity t(String id, String tgl, double n, String tipe, {String? st}) =>
        CashflowTransactionEntity(id: id, tanggal: tgl, timestamp: 1, nominal: n, kategori: 'BAHAN', tipe: tipe, metodePembayaran: 'Bank', keterangan: '', statusApproval: st ?? 'Disetujui');
    db.store.cashflowTransactions['1'] = t('1', '2026-10-01', 1000, 'MASUK');
    db.store.cashflowTransactions['2'] = t('2', '2026-10-02', 300, 'KELUAR');
    db.store.cashflowTransactions['3'] = t('3', '2026-10-03', 900, 'KELUAR', st: 'Menunggu Persetujuan');
    db.store.cashflowTransactions['4'] = t('4', '2026-11-06', 50, 'MASUK');
    expect(saldoKasSebelum(repo, '2026-11-05'), 700);
  });

  test('kedua buku kerja terbentuk dan bisa dibaca', () {
    db.store.products['A'] = cup('A', 'PP 14 OZ', stok: 1000);
    final stok = buatStokIndopack(repo, '2026-11-05', '2026-12-04');
    final pembukuan = buatPembukuanIndopack(repo, '2026-11-05', '2026-12-04');
    final baris = xls.bacaBarisXlsx(stok);
    expect(baris.expand((b) => b).contains('DASHBOARD STOCK CUP INDOPACK LESTARI NOVEMBER'), isTrue);
    expect(xls.bacaBarisXlsx(pembukuan).expand((b) => b).contains('TOTAL /NETT ( SETELAH DIKURANGI HUTANG)'), isTrue);
    Directory('build/tampilan').createSync(recursive: true);
    File('build/tampilan/contoh_stok_indopack.xlsx').writeAsBytesSync(stok);
    File('build/tampilan/contoh_pembukuan_indopack.xlsx').writeAsBytesSync(pembukuan);
  });
}
