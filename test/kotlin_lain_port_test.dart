// Port 1:1 tes Kotlin selain RepositoryIntegrationTest (JadwalProduksiTest, ImporMutasiBankTest, dst). Nama tes = nama fungsi Kotlin.
import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gudangku/core/excel_service.dart';
import 'package:gudangku/core/pesan_wa.dart';
import 'package:gudangku/main.dart';

void main() {
  group('JadwalProduksiTest', () {
    const a = JadwalAturan(jamKerjaPerHari: 10);
    LocalDate d(String s) => LocalDate.parse(s);
    JadwalItem item(String id, double jam, LocalDate? deadline) => JadwalItem(id: id, jam: jam, deadline: deadline);

    test('jamTaskIsScreeningPlusPrintingAndBowlIsSlower', () {
      final cup = JadwalProduksi.kecepatan('PP Inject 14oz', a);
      final bowl = JadwalProduksi.kecepatan('PET Bowl 12 oz', a);
      expect(JadwalProduksi.jamTask(5000, true, cup, a), closeTo(7, 1e-9));
      expect(JadwalProduksi.jamTask(1000, false, cup, a), closeTo(2, 1e-9));
      expect(JadwalProduksi.jamTask(1000, false, bowl, a), closeTo(3, 1e-9));
    });

    test('ownerScheduleFor21OctoberIsEightHoursOver', () {
      // Rabu 21 Okt 2026: Kumintang 7, Amaka 3, Ini Ruang Kopi 12oz 3 + 16oz 2, Kalu 3 = 18 jam
      final antrean = [7.0, 3.0, 3.0, 2.0, 3.0].indexed.map((e) => item('T${e.$1}', e.$2, d('2026-10-21'))).toList();
      final h = JadwalProduksi.susun(antrean, d('2026-10-21'), a);
      expect(h.beban[d('2026-10-21')], closeTo(10, 1e-9));
      expect(h.beban[d('2026-10-22')], closeTo(8, 1e-9));
      expect(h.untuk('T0')!.telat, isFalse);
      expect(h.untuk('T4')!.telat, isTrue);
      expect(h.untuk('T4')!.selesai, d('2026-10-22'));
    });

    test('bigOrderSpansWorkdaysAndSkipsWeekend', () {
      // 2tang 50.000 pcs logo baru = 52 jam, mulai Kamis 15 Okt 2026
      final h = JadwalProduksi.susun([item('2TANG', 52, d('2026-10-19'))], d('2026-10-15'), a);
      final r = h.untuk('2TANG')!;
      expect(r.perHari.keys.toList(), ['2026-10-15', '2026-10-16', '2026-10-19', '2026-10-20', '2026-10-21', '2026-10-22'].map(d).toList());
      expect(r.perHari[d('2026-10-22')], closeTo(2, 1e-9));
      expect(h.beban[d('2026-10-17')], isNull);
      expect(r.telat, isTrue);
    });

    test('overtimeAndExtraDaysChangeCapacity', () {
      final lembur = a.copyWith(jamKhusus: {d('2026-10-17'): 8.0, d('2026-10-16'): 13.0, d('2026-10-19'): 0.0});
      expect(JadwalProduksi.kapasitas(d('2026-10-16'), lembur), closeTo(13, 1e-9));
      expect(JadwalProduksi.kapasitas(d('2026-10-17'), lembur), closeTo(8, 1e-9)); // Sabtu dibuka
      expect(JadwalProduksi.kapasitas(d('2026-10-18'), lembur), closeTo(0, 1e-9)); // Minggu libur
      expect(JadwalProduksi.kapasitas(d('2026-10-19'), lembur), closeTo(0, 1e-9)); // Senin ditutup
      final h = JadwalProduksi.susun([item('A', 25, null)], d('2026-10-16'), lembur);
      expect(h.untuk('A')!.selesai, d('2026-10-20')); // 13 + 8 + 0 + 4
    });

    test('parsesAndFormatsSpecialHours', () {
      const teks = '2026-10-17=8;2026-10-19=0';
      final m = JadwalProduksi.bacaJamKhusus(teks);
      expect(m, {d('2026-10-17'): 8.0, d('2026-10-19'): 0.0});
      expect(JadwalProduksi.tulisJamKhusus(m), teks);
      expect(JadwalProduksi.bacaJamKhusus('rusak;2026-13-40=x'), isEmpty);
    });

    test('noCapacityForAYearMeansNoFinishDate', () {
      final tutup = a.copyWith(jamKerjaPerHari: 0);
      final r = JadwalProduksi.susun([item('X', 1, null)], d('2026-10-21'), tutup).untuk('X')!;
      expect(r.selesai, isNull);
      expect(r.telat, isTrue);
    });
  });

  group('PenawaranHargaTest', () {
    InvoiceWithDetails details() => const InvoiceWithDetails(
          invoice: InvoiceEntity(
            id: 'D1',
            nomorInvoice: 'INV/IPL/10/26/0012',
            tanggal: '15/10/2026',
            customerId: 'C1',
            subtotal: 1450000,
            totalAkhir: 1450000,
            downPayment: 725000,
            diskonPersen: 0,
            diskonNominal: 0,
            statusPesanan: 'Draf',
            deadlineTanggal: '19/10/2026',
            statusApproval: 'Draft',
            catatan: 'Pengerjaan 3-4 hari.',
          ),
          customer: CustomerEntity(id: 'C1', namaCustomer: 'Toni', namaBisnis: 'Kopi Jowkowee', phone: '0812-3456-789', alamat: ''),
          items: [
            InvoiceItemEntity(
                id: '1', invoiceId: 'D1', no: 1, kodeBarang: 'CUP', namaBarang: 'PP Inject 12 oz', qty: 1000, hargaSatuan: 1300, subtotal: 1300000, printSablon: 'Sablon 1 Warna', warnaSablon: 'Hitam', pairedKodeBarang: 'LID'),
            InvoiceItemEntity(id: '2', invoiceId: 'D1', no: 2, kodeBarang: 'LID', namaBarang: 'Cap Flip', qty: 1000, hargaSatuan: 150, subtotal: 150000, itemType: 'TUTUP'),
          ],
          payments: [],
          suratJalan: null,
          totalPaid: 0,
          remainingBalance: 1450000,
          paymentStatus: 'Belum Bayar',
        );

    test('lidIsListedUnderItsCupNotAsSeparateItem', () {
      final pesan = PenawaranHarga.buildPesan(details(), '22/10/2026');
      expect(pesan, contains('1. PP Inject 12 oz'));
      expect(pesan, contains('+ Tutup Cap Flip'));
      expect(pesan, isNot(contains('2. Cap Flip')));
      expect(pesan, contains('Sablon: Sablon 1 Warna (Hitam)'));
      expect(pesan, contains('Penawaran berlaku sampai 22/10/2026.'));
      expect(pesan, contains('1. Pengerjaan 3-4 hari.'));
    });

    test('reminderSaysOverdueAndWhereToTransfer', () {
      const rek = RekeningWa('BCA', '0450940534', 'ANDRIANSYAH');
      final lewat = PengingatTagihan.pesanPengingat('Toni', 'INV-1', 725000, '2026-10-10', '2026-10-16', rek);
      expect(lewat, contains('sudah melewati jatuh tempo 2026-10-10'));
      expect(lewat, contains('BCA 0450940534 a.n. ANDRIANSYAH'));
      final belum = PengingatTagihan.pesanPengingat('Toni', 'INV-1', 725000, '2026-10-20', '2026-10-16', null);
      expect(belum, contains(', jatuh tempo 2026-10-20.'));
      expect(belum, isNot(contains('ditransfer')));
    });

    test('statementListsOpenInvoicesAndTotal', () {
      final rekap = PengingatTagihan.pesanRekap('Kopi Jowkowee', [('INV-1', '01/10/2026', 500000.0), ('INV-2', '05/10/2026', 250000.0)], null);
      expect(rekap, contains('2. INV-2 (05/10/2026)'));
      expect(rekap, anyOf(contains('Total belum dibayar: Rp 750.000'), contains('Total belum dibayar: Rp750.000')));
    });

    test('phoneIsNormalisedForWa', () {
      expect(PenawaranHarga.normalisasiNomor('0812-3456-789'), '628123456789');
      expect(PenawaranHarga.normalisasiNomor('8123'), '628123');
      expect(PenawaranHarga.normalisasiNomor(null), '');
    });
  });

  group('OcrReceiptParserTest', () {
    test('parsesIndonesianAndMbankingNumberFormats', () {
      expect(OcrReceiptHelper.parseAngkaRupiah('2.175.000,00'), closeTo(2175000, 0.001));
      expect(OcrReceiptHelper.parseAngkaRupiah('2,175,000.00'), closeTo(2175000, 0.001));
      expect(OcrReceiptHelper.parseAngkaRupiah('150.000'), closeTo(150000, 0.001));
      expect(OcrReceiptHelper.parseAngkaRupiah('150,000'), closeTo(150000, 0.001));
    });

    test('readsNominalAndBankFromBcaMobileText', () {
      const teks = 'Transfer Berhasil\nBCA mobile\nIDR 2,175,000.00\n16/10/2026 14:22\nRef: ABC123456789';
      final hasil = OcrReceiptHelper.parseExtractedText(teks);
      expect(hasil.nominal, closeTo(2175000, 0.001));
      expect(hasil.bankName, 'Transfer Bank BCA');
    });
  });

  group('ExcelExportTest', () {
    // Header laporan mengikuti file Indopack owner: latar merah tua #980000, tulisan putih (dulu kuning seperti Kotlin).
    test('header ekspor merah tua tulisan putih seperti file Indopack', () async {
      final bytes = await ExcelService.exportMasterKatalogBarang(const [ProductEntity(kodeBarang: 'TEST01', namaBarang: 'Cup 12oz Indopack', stockQty: 10000)]);
      final styles = utf8.decode(ZipDecoder().decodeBytes(bytes).findFile('xl/styles.xml')!.content as List<int>);
      expect(styles, contains('<patternFill patternType="solid"><fgColor rgb="FF980000"/>'));
      expect(styles, contains('<color rgb="FFFFFFFF"/>'));
      expect(styles, isNot(contains('FFFFFF00')));
    });
  });

  group('ImporMutasiBankTest', () {
    test('readsBcaStyleCsvWithCrDbAndNoYear', () {
      const csv = 'Informasi Rekening - Mutasi Rekening\n'
          'Tanggal Transaksi,Keterangan,Cabang,Jumlah,Saldo\n'
          "'01/10,TRSF E-BANKING CR KOPI SENJA,0000,\"1,250,000.00 CR\",\"5,000,000.00\"\n"
          "'02/10,BIAYA ADM,0000,\"15,000.00 DB\",\"4,985,000.00\"\n"
          'Saldo Awal,,,,\n';
      final baris = ImporMutasiBank.parseCsv(csv, tahunDefault: 2026);
      expect(baris.length, 2);
      expect([baris[0].tanggal, baris[0].nominal, baris[0].masuk, baris[0].keterangan], ['2026-10-01', 1250000.0, true, 'TRSF E-BANKING CR KOPI SENJA']);
      expect([baris[1].tanggal, baris[1].nominal, baris[1].masuk, baris[1].keterangan], ['2026-10-02', 15000.0, false, 'BIAYA ADM']);
    });

    test('readsSeparateDebitCreditColumnsWithIndonesianNumbers', () {
      final rows = [
        ['Tgl', 'Uraian', 'Debet', 'Kredit'],
        ['05/10/2026', 'Bayar Iqbal', '350.000,00', ''],
        ['06/10/2026', 'DP Empat Coffee', '', '2.000.000,00'],
      ];
      final baris = ImporMutasiBank.parseBaris(rows, tahunDefault: 2026);
      expect(baris.map((b) => b.masuk), [false, true]);
      expect(baris.map((b) => b.nominal), [350000.0, 2000000.0]);
    });

    test('unknownFormatGivesNothingInsteadOfWrongData', () {
      expect(
          ImporMutasiBank.parseBaris([
            ['a', 'b'],
            ['1', '2'],
          ], tahunDefault: 2026),
          isEmpty);
    });
  });
}
