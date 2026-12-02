import 'package:flutter_test/flutter_test.dart';
import 'package:gudangku/core/entities.dart';
import 'package:gudangku/core/excel_service.dart';
import 'package:gudangku/core/xlsx.dart' as xls;

void main() {
  test('parseImportStokHarianExcel membaca kolom Masuk/Keluar dan Tipe/Qty', () {
    final wb = xls.Workbook();
    final ws = wb.worksheets[0];
    ws.getRangeByIndex(1, 1).setText('Kode Barang');
    ws.getRangeByIndex(1, 2).setText('Masuk');
    ws.getRangeByIndex(1, 3).setText('Keluar');
    ws.getRangeByIndex(1, 4).setText('Tanggal');
    ws.getRangeByIndex(1, 5).setText('Referensi');

    ws.getRangeByIndex(2, 1).setText('CUP-01');
    ws.getRangeByIndex(2, 2).setNumber(500);
    ws.getRangeByIndex(2, 3).setNumber(120);
    ws.getRangeByIndex(2, 4).setText('2026-12-02');
    ws.getRangeByIndex(2, 5).setText('Harian Gudang');

    final bytes = wb.saveAsStream();
    final produk = [
      ProductEntity(
        kodeBarang: 'CUP-01',
        namaBarang: 'Cup 16oz',
        kategori: 'Cup',
        harga: 500,
        hargaBeli: 300,
        hargaJual: 500,
        stockQty: 1000,
      ),
    ];

    final res = parseImportStokHarianExcel(bytes, produk);
    expect(res.galat, isEmpty);
    expect(res.baris.length, 2);
    expect(res.baris[0].tipe, 'MASUK');
    expect(res.baris[0].qty, 500);
    expect(res.baris[1].tipe, 'KELUAR');
    expect(res.baris[1].qty, 120);
  });

  test('parseImportHutangPiutangExcel kompatibel dengan exportHutangPiutangRows', () async {
    final bytes = await ExcelService.exportHutangPiutangRows(
      isPiutang: true,
      rows: [
        {
          'pihak': 'Toko Maju',
          'referensi': 'INV-001',
          'tanggal': '2026-12-01',
          'jatuhTempo': '2026-12-15',
          'total': 1500000.0,
          'sudahBayar': 500000.0,
          'sisa': 1000000.0,
          'status': 'Belum Lunas',
          'catatan': 'Tempo 14 hari',
        },
      ],
    );

    final res = parseImportHutangPiutangExcel(bytes, defaultPiutang: true);
    expect(res.galat, isEmpty);
    expect(res.baris.length, 1);
    expect(res.baris.first.tipe, 'PIUTANG');
    expect(res.baris.first.pihak, 'Toko Maju');
    expect(res.baris.first.nominal, 1000000.0);
    expect(res.baris.first.status, 'Belum Lunas');
  });
}
