import 'package:flutter_test/flutter_test.dart';
import 'package:gudangku/core/entities.dart';
import 'package:gudangku/core/laporan_stok_harian.dart';
import 'package:gudangku/core/xlsx.dart' show bacaSemuaSheetXlsx;

void main() {
  final produk = [
    const ProductEntity(
      kodeBarang: 'CUP-PP-16OZ',
      namaBarang: 'CUP PP - 16 oz',
      kategori: 'CUP PP',
      ukuran: '16 oz',
      stockQty: 2500,
      hargaBeli: 310,
      hargaJual: 450,
      uomDusToPcs: 1000,
    ),
    const ProductEntity(
      kodeBarang: 'LID-PET-98',
      namaBarang: 'LID - PET 98',
      kategori: 'LID',
      ukuran: '98mm',
      stockQty: 4000,
      hargaBeli: 120,
      hargaJual: 200,
      uomDusToPcs: 2000,
    ),
  ];

  final mutasi = [
    const StockMovementEntity(
      id: 1,
      tanggal: '2026-11-26',
      timestamp: 1000,
      kodeBarang: 'CUP-PP-16OZ',
      tipe: 'MASUK',
      qty: 1000,
      referensi: 'Terima PO-01',
      saldoSetelah: 2300,
    ),
    const StockMovementEntity(
      id: 2,
      tanggal: '2026-11-26',
      timestamp: 2000,
      kodeBarang: 'CUP-PP-16OZ',
      tipe: 'KELUAR',
      qty: 300,
      referensi: 'SJ-01',
      saldoSetelah: 2000,
    ),
    const StockMovementEntity(
      id: 3,
      tanggal: '2026-11-27',
      timestamp: 3000,
      kodeBarang: 'CUP-PP-16OZ',
      tipe: 'MASUK',
      qty: 500,
      referensi: 'Retur Masuk Hari Ini',
      saldoSetelah: 2500,
    ),
  ];

  test('buatExcelStokPerHari menghitung rollback stok harian & menyertakan HPP untuk Admin', () {
    final bytes = buatExcelStokPerHari(produk, mutasi, '2026-11-26', includeCost: true);
    expect(bytes, isNotEmpty);

    final sheets = bacaSemuaSheetXlsx(bytes);
    expect(sheets.keys, containsAll(['Stok Per 26-11-2026', 'Mutasi 26-11-2026']));

    final rows1 = sheets['Stok Per 26-11-2026']!;
    final header1 = rows1[1];
    expect(header1, contains('Harga Beli / HPP FIFO'));
    expect(header1, contains('Total Nilai Stok (HPP)'));

    // CUP-PP-16OZ: current 2500, +500 pada 27-11 -> saldoAkhir 26-11 = 2000, masuk = 1000, keluar = 300, saldoAwal = 1300
    final cupRow = rows1[2];
    expect(double.parse(cupRow[5]), 1300);
    expect(double.parse(cupRow[6]), 1000);
    expect(double.parse(cupRow[7]), 300);
    expect(double.parse(cupRow[8]), 2000);
    expect(double.parse(cupRow[9]), 2);
    expect(double.parse(cupRow[10]), 310);
    expect(double.parse(cupRow[11]), 620000);
    expect(double.parse(cupRow[12]), 450);

    final rows2 = sheets['Mutasi 26-11-2026']!;
    // Banner + Header + 2 mutasi pada 26-11-2026
    expect(rows2.length, 4);
    expect(double.parse(rows2[2][4]), 1000);
    expect(double.parse(rows2[3][5]), 300);
  });

  test('buatExcelStokPerHari menyembunyikan kolom HPP & Harga untuk Operator', () {
    final bytes = buatExcelStokPerHari(produk, mutasi, '2026-11-26', includeCost: false);
    final sheets = bacaSemuaSheetXlsx(bytes);
    final header1 = sheets['Stok Per 26-11-2026']![1];
    expect(header1.contains('Harga Beli / HPP FIFO'), isFalse);
    expect(header1.contains('Total Nilai Stok (HPP)'), isFalse);
    expect(header1.contains('Harga Jual'), isFalse);
    expect(header1.contains('Saldo Akhir (Pcs)'), isTrue);
  });
}
