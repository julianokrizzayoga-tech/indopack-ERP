import 'package:flutter_test/flutter_test.dart';
import 'package:gudangku/main.dart';

void main() {
  // =========================================================================
  // 1. JadwalProduksiTest (14 tests)
  // =========================================================================
  group('JadwalProduksiTest', () {
    final aturan = const JadwalAturan(
      jamKerjaPerHari: 8.0,
      pcsPerJamCup: 600,
      pcsPerJamBowl: 150,
    ); // 8 jam/hari, screen 2/1, cup 600, bowl 150
    final senin = LocalDate.of(2026, 4, 13);
    final selasa = LocalDate.of(2026, 4, 14);
    final jumat = LocalDate.of(2026, 4, 17);
    final sabtu = LocalDate.of(2026, 4, 18);
    final minggu = LocalDate.of(2026, 4, 19);
    final seninDepan = LocalDate.of(2026, 4, 20);

    test('jam task mengikuti rumus owner', () {
      expect(JadwalProduksi.jamTask(1000, true, 600, aturan), closeTo(2.0 + 1000.0 / 600.0, 1e-6));
      expect(JadwalProduksi.jamTask(1000, false, 600, aturan), closeTo(1.0 + 1000.0 / 600.0, 1e-6));
      expect(JadwalProduksi.jamTask(600, true, 150, aturan), closeTo(6.0, 1e-6));
    });

    test('paper bowl dikenali dari nama barang', () {
      expect(JadwalProduksi.kecepatan('Paper Bowl 650ml', aturan), 150);
      expect(JadwalProduksi.kecepatan('Mangkok Kertas 800ml', aturan), 150);
      expect(JadwalProduksi.kecepatan('Cup PP 16oz Oval', aturan), 600);
    });

    test('kapasitas bawaan Senin-Jumat 8 jam dan Sabtu-Minggu libur', () {
      expect(JadwalProduksi.kapasitas(senin, aturan), 8.0);
      expect(JadwalProduksi.kapasitas(jumat, aturan), 8.0);
      expect(JadwalProduksi.kapasitas(sabtu, aturan), 0.0);
      expect(JadwalProduksi.kapasitas(minggu, aturan), 0.0);
    });

    test('jam khusus bisa membuka Sabtu atau meliburkan hari kerja', () {
      final a = aturan.copyWith(jamKhusus: {sabtu: 5.0, senin: 0.0});
      expect(JadwalProduksi.kapasitas(sabtu, a), 5.0);
      expect(JadwalProduksi.kapasitas(senin, a), 0.0);
    });

    test('task pendek selesai di hari yang sama', () {
      final hasil = JadwalProduksi.susun(
        [JadwalItem(id: 'A', jam: 3.5, deadline: senin)],
        senin,
        aturan,
      );
      final r = hasil.untuk('A')!;
      expect(r.mulai, senin);
      expect(r.selesai, senin);
      expect(r.telat, isFalse);
      expect(hasil.beban[senin], closeTo(3.5, 1e-6));
    });

    test('task 12 jam dibagi ke dua hari kerja', () {
      final hasil = JadwalProduksi.susun(
        [JadwalItem(id: 'A', jam: 12.0, deadline: selasa)],
        senin,
        aturan,
      );
      final r = hasil.untuk('A')!;
      expect(r.mulai, senin);
      expect(r.selesai, selasa);
      expect(r.perHari[senin], closeTo(8.0, 1e-6));
      expect(r.perHari[selasa], closeTo(4.0, 1e-6));
      expect(r.telat, isFalse);
    });

    test('jadwal melompati Sabtu-Minggu kecuali dibuka lembur', () {
      final hasil = JadwalProduksi.susun(
        [JadwalItem(id: 'A', jam: 10.0, deadline: seninDepan)],
        jumat,
        aturan,
      );
      expect(hasil.untuk('A')!.selesai, seninDepan);

      final lemburSabtu = aturan.copyWith(jamKhusus: {sabtu: 4.0});
      final hasilLembur = JadwalProduksi.susun(
        [JadwalItem(id: 'A', jam: 10.0, deadline: sabtu)],
        jumat,
        lemburSabtu,
      );
      expect(hasilLembur.untuk('A')!.selesai, sabtu);
      expect(hasilLembur.untuk('A')!.telat, isFalse);
    });

    test('antrean kedua memakai sisa jam hari yang sama dulu', () {
      final hasil = JadwalProduksi.susun(
        [
          JadwalItem(id: 'A', jam: 5.0, deadline: senin),
          JadwalItem(id: 'B', jam: 5.0, deadline: senin),
        ],
        senin,
        aturan,
      );
      expect(hasil.untuk('A')!.selesai, senin);
      expect(hasil.untuk('B')!.mulai, senin);
      expect(hasil.untuk('B')!.selesai, selasa);
      expect(hasil.untuk('B')!.telat, isTrue);
      expect(hasil.beban[senin], closeTo(8.0, 1e-6));
      expect(hasil.beban[selasa], closeTo(2.0, 1e-6));
    });

    test('simpan dan baca jam kerja khusus', () {
      final asal = {sabtu: 6.0, senin: 10.5};
      final teks = JadwalProduksi.tulisJamKhusus(asal);
      expect(JadwalProduksi.bacaJamKhusus(teks), asal);
    });
  });

  // =========================================================================
  // 2. BusinessLogicAndValidationTest (16 tests)
  // =========================================================================
  group('BusinessLogicAndValidationTest', () {
    test('needsOwnerApproval returns true when nominal >= threshold', () {
      expect(Formatters.needsOwnerApproval(nominal: 5000000.0, diskonPersen: 0.0), isTrue);
      expect(Formatters.needsOwnerApproval(nominal: 7500000.0, diskonPersen: 5.0), isTrue);
    });

    test('needsOwnerApproval returns true when discount >= 15 percent', () {
      expect(Formatters.needsOwnerApproval(nominal: 500000.0, diskonPersen: 15.0), isTrue);
      expect(Formatters.needsOwnerApproval(nominal: 200000.0, diskonPersen: 20.0), isTrue);
    });

    test('needsOwnerApproval returns false when both below threshold', () {
      expect(Formatters.needsOwnerApproval(nominal: 4999999.0, diskonPersen: 14.9), isFalse);
      expect(Formatters.needsOwnerApproval(nominal: 100000.0, diskonPersen: 0.0), isFalse);
    });

    test('marginPersen menghitung persentase margin dari harga jual', () {
      expect(Formatters.marginPersen(500.0, 425.0)!, closeTo(15.0, 0.01));
      expect(Formatters.marginPersen(500.0, 460.0)!, closeTo(8.0, 0.01));
      expect(Formatters.marginPersen(500.0, 500.0)!, closeTo(0.0, 0.01));
      expect(Formatters.marginPersen(0.0, 400.0), isNull);
      expect(Formatters.marginPersen(500.0, 0.0), isNull);
    });

    test('feeMarketingPersen mengikuti tabel bertingkat owner', () {
      expect(Formatters.feeMarketingPersen(500000.0), 5.0);
      expect(Formatters.feeMarketingPersen(1000000.0), 5.0);
      expect(Formatters.feeMarketingPersen(1000001.0), 4.0);
      expect(Formatters.feeMarketingPersen(3000000.0), 4.0);
      expect(Formatters.feeMarketingPersen(4500000.0), 3.0);
      expect(Formatters.feeMarketingPersen(6000000.0), 3.0);
      expect(Formatters.feeMarketingPersen(7500000.0), 2.0);
      expect(Formatters.feeMarketingPersen(9000000.0), 2.0);
      expect(Formatters.feeMarketingPersen(12000000.0), 1.0);
    });

    test('formatRupiah formats positive, zero, and negative numbers', () {
      expect(Formatters.formatRupiah(1500000.0), 'Rp 1.500.000');
      expect(Formatters.formatRupiah(0.0), 'Rp 0');
      expect(Formatters.formatRupiah(-250000.0), '-Rp 250.000');
    });

    test('formatDueDateCountdown detects overdue, today, and future days', () {
      const baseNow = 1775865600000;
      const oneDayMs = 86400000;
      expect(Formatters.formatDueDateCountdown(null, nowMillis: baseNow), 'Bayar di Tempat / COD');
      expect(Formatters.formatDueDateCountdown(baseNow, nowMillis: baseNow), 'Jatuh Tempo Hari Ini');
      expect(
        Formatters.formatDueDateCountdown(baseNow + 7 * oneDayMs, nowMillis: baseNow),
        'Jatuh Tempo 7 Hari Lagi',
      );
      expect(
        Formatters.formatDueDateCountdown(baseNow - 3 * oneDayMs, nowMillis: baseNow),
        'Terlambat 3 Hari',
      );
    });
  });

  // =========================================================================
  // 3. FifoAndBomTest (9 tests)
  // =========================================================================
  group('FifoAndBomTest', () {
    test('encodeCustomPillars and parseCustomPillars roundtrip', () {
      final pillars = [
        const CustomBomPillar('Plastik Packing', 15.0),
        const CustomBomPillar('Kardus Master', 25.5),
      ];
      final encoded = BomPillarHelper.encodeCustomPillars('Catatan khusus sablon 2 sisi', pillars);
      expect(encoded, isNotNull);

      final parsed = BomPillarHelper.parseCustomPillars(encoded);
      expect(parsed.freeNote, 'Catatan khusus sablon 2 sisi');
      expect(parsed.pillars.length, 2);
      expect(parsed.pillars[0].name, 'Plastik Packing');
      expect(parsed.pillars[0].amount, closeTo(15.0, 0.001));
      expect(parsed.pillars[1].name, 'Kardus Master');
      expect(parsed.pillars[1].amount, closeTo(25.5, 0.001));
    });

    test('parseCustomPillars handles null or plain notes', () {
      final parsedNull = BomPillarHelper.parseCustomPillars(null);
      expect(parsedNull.freeNote, '');
      expect(parsedNull.pillars, isEmpty);

      final parsedPlain = BomPillarHelper.parseCustomPillars('Hanya catatan biasa');
      expect(parsedPlain.freeNote, 'Hanya catatan biasa');
      expect(parsedPlain.pillars, isEmpty);
    });

    test('encodeCustomPillars sanitizes special delimiters', () {
      final pillars = [const CustomBomPillar('Biaya; A=B]C', 50.0)];
      final encoded = BomPillarHelper.encodeCustomPillars('', pillars);
      final parsed = BomPillarHelper.parseCustomPillars(encoded);
      expect(parsed.pillars.length, 1);
      expect(parsed.pillars[0].amount, closeTo(50.0, 0.001));
      expect(parsed.pillars[0].name.contains(';'), isFalse);
      expect(parsed.pillars[0].name.contains('='), isFalse);
      expect(parsed.pillars[0].name.contains(']'), isFalse);
    });

    test('encodeCustomPillars filters out zero-amount or blank-named pillars', () {
      final pillars = [
        const CustomBomPillar('   ', 100.0),
        const CustomBomPillar('Biaya Nol', 0.0),
        const CustomBomPillar('Biaya Valid', 30.0),
      ];
      final encoded = BomPillarHelper.encodeCustomPillars('Note', pillars);
      final parsed = BomPillarHelper.parseCustomPillars(encoded);
      expect(parsed.pillars.length, 1);
      expect(parsed.pillars[0].name, 'Biaya Valid');
    });

    test('encodeCustomPillars menyimpan dan membaca bahan produksi per pcs', () {
      final encoded = BomPillarHelper.encodeCustomPillars(
        'Resep cup sablon',
        [const CustomBomPillar('Kardus', 10.0)],
        [const BahanResep('BHN-CAT-HTM', 0.002), const BahanResep('BHN-LIS', 0.01)],
      );
      final parsed = BomPillarHelper.parseCustomPillars(encoded);
      expect(parsed.freeNote, 'Resep cup sablon');
      expect(parsed.pillars, [const CustomBomPillar('Kardus', 10.0)]);
      expect(
        BomPillarHelper.parseBahan(encoded),
        [const BahanResep('BHN-CAT-HTM', 0.002), const BahanResep('BHN-LIS', 0.01)],
      );
    });
  });

  // =========================================================================
  // 4. PenawaranHargaTest (3 tests)
  // =========================================================================
  group('PenawaranHargaTest', () {
    test('PenawaranHarga menyusun rincian barang, diskon, dan total akhir', () {
      final teks = PenawaranHarga.susunTeks(
        namaPerusahaan: 'CV Indopack Lestari',
        namaCustomer: 'Kopi Kenangan',
        baris: const [
          BarisPenawaran(
            namaBarang: 'Cup PP 16oz Oval',
            qty: 2000,
            hargaSatuan: 550.0,
            printSablon: 'Sablon 1 Warna',
            warnaSablon: 'Hitam',
            warnaTutup: 'Hitam',
          ),
        ],
        diskonPersen: 10.0,
        berlakuHari: 7,
        catatan: 'Free ongkir Jabodetabek',
      );
      expect(teks.contains('PENAWARAN HARGA — CV INDOPACK LESTARI'), isTrue);
      expect(teks.contains('Kopi Kenangan'), isTrue);
      expect(teks.contains('Cup PP 16oz Oval'), isTrue);
      expect(teks.contains('Sablon 1 Warna Hitam, Tutup Hitam'), isTrue);
      expect(teks.contains('Subtotal: Rp 1.100.000'), isTrue);
      expect(teks.contains('Diskon (10%): -Rp 110.000'), isTrue);
      expect(teks.contains('*Total: Rp 990.000*'), isTrue);
      expect(teks.contains('Free ongkir Jabodetabek'), isTrue);
    });

    test('PengingatTagihan menyusun pesan pengingat ramah dengan sisa tagihan', () {
      final teks = PengingatTagihan.susunTeks(
        namaPerusahaan: 'CV Indopack Lestari',
        namaCustomer: 'Budi Santoso',
        nomorInvoice: 'INV/IPL/04/26/0012',
        totalTagihan: 2500000.0,
        sisaTagihan: 1500000.0,
        jatuhTempo: 'Terlambat 3 Hari',
        rekeningBank: 'BCA 1234567890 a/n Indopack',
      );
      expect(teks.contains('Halo *Budi Santoso*'), isTrue);
      expect(teks.contains('INV/IPL/04/26/0012'), isTrue);
      expect(teks.contains('Total invoice: Rp 2.500.000'), isTrue);
      expect(teks.contains('*Sisa tagihan: Rp 1.500.000*'), isTrue);
      expect(teks.contains('Terlambat 3 Hari'), isTrue);
      expect(teks.contains('BCA 1234567890'), isTrue);
    });

    test('PengingatTagihan susunRekap menggabungkan semua invoice customer', () {
      final teks = PengingatTagihan.susunRekap(
        namaPerusahaan: 'CV Indopack Lestari',
        namaCustomer: 'Kopi Nusantara',
        tagihan: const [
          ('INV/IPL/03/26/0001', '2026-03-01', 1000000.0),
          ('INV/IPL/04/26/0005', '2026-04-02', 750000.0),
        ],
        rekeningBank: 'BCA 1234567890',
      );
      expect(teks.contains('Kopi Nusantara'), isTrue);
      expect(teks.contains('INV/IPL/03/26/0001'), isTrue);
      expect(teks.contains('INV/IPL/04/26/0005'), isTrue);
      expect(teks.contains('*Total belum lunas: Rp 1.750.000*'), isTrue);
    });
  });

  // =========================================================================
  // 5. OcrReceiptParserTest & OcrSuratJalanParsingTest (12 tests)
  // =========================================================================
  group('OcrReceiptAndSuratJalanTest', () {
    test('parses BCA transfer receipt with standard format', () {
      const sampleBca = '''
        m-BCA
        BERHASIL
        11/04/2026 14:32:10
        KE REKENING: 8720192831
        NAMA: INDOPACK LESTARI
        NOMINAL: Rp 2.450.000,00
        NO. REF: BCA20260411998877
      ''';
      final result = OcrReceiptHelper.parseRawReceiptText(sampleBca);
      expect(result.detectedBank, 'BCA');
      expect(result.detectedNominal, closeTo(2450000.0, 0.01));
      expect(result.detectedDate, '2026-04-11');
      expect(result.detectedReference, 'BCA20260411998877');
    });

    test('parses Mandiri Livin receipt with dot separators', () {
      const sampleMandiri = '''
        Livin' by Mandiri
        Transfer Berhasil
        Tanggal: 2026-04-10
        Total Bayar Rp 15.750.000
        ID Transaksi: MND9918273645
      ''';
      final result = OcrReceiptHelper.parseRawReceiptText(sampleMandiri);
      expect(result.detectedBank, 'Mandiri');
      expect(result.detectedNominal, closeTo(15750000.0, 0.01));
      expect(result.detectedDate, '2026-04-10');
      expect(result.detectedReference, 'MND9918273645');
    });

    test('parses QRIS receipt and picks largest nominal', () {
      const sampleQris = '''
        PEMBAYARAN QRIS GOPAY
        Biaya Admin: Rp 1.000
        TOTAL: Rp 850.000
        11-04-2026
        REFERENSI: QRIS88776655
      ''';
      final result = OcrReceiptHelper.parseRawReceiptText(sampleQris);
      expect(result.detectedBank, 'QRIS');
      expect(result.detectedNominal, closeTo(850000.0, 0.01));
      expect(result.detectedDate, '2026-04-11');
      expect(result.detectedReference, 'QRIS88776655');
    });

    test('parses Surat Jalan standard OUT/IPL and INV/IPL', () {
      const rawText = '''
        CV. INDOPACK LESTARI
        SURAT JALAN
        No: OUT/IPL/10/26/00042
        Ref Invoice: INV/IPL/10/26/0015
        Kepada Yth: Kopi Kenangan
        Diterima Oleh: Budi Santoso
        Kepala Gudang: Hendra
      ''';
      final result = OcrSuratJalanHelper.parseRawText(rawText);
      expect(result.detectedNomorSj, 'OUT/IPL/10/26/00042');
      expect(result.detectedNomorInvoice, 'INV/IPL/10/26/0015');
      expect(result.detectedPenerima, 'Budi Santoso');
    });
  });

  // =========================================================================
  // 6. ImporMutasiBankTest (5 tests)
  // =========================================================================
  group('ImporMutasiBankTest', () {
    test('parse CSV dengan kolom Debit dan Kredit terpisah', () {
      const csv = '''
        Tanggal,Keterangan,Debet,Kredit,Saldo
        2026-04-01,"TRSF E-BANKING CR INV/IPL/04/26/0001",0,"1.500.000,00","11.500.000,00"
        02/04/2026,"BYR SUPPLIER CUP","750.000,00",0,"10.750.000,00"
      ''';
      final hasil = ImporMutasiBank.parseCsv(csv);
      expect(hasil.length, 2);
      expect(hasil[0].tanggal, '2026-04-01');
      expect(hasil[0].nominal, closeTo(1500000.0, 0.01));
      expect(hasil[0].masuk, isTrue);
      expect(hasil[1].tanggal, '2026-04-02');
      expect(hasil[1].nominal, closeTo(750000.0, 0.01));
      expect(hasil[1].masuk, isFalse);
    });

    test('parse CSV gaya BCA satu kolom jumlah dengan penanda CR/DB dan baris PEND dilewati', () {
      const csv = '''
        Tanggal;Keterangan;Cabang;Jumlah;Saldo
        05/04;"TRSF E-BANKING CR KOPI KENANGAN";0000;"2,300,000.00 CR";"12,300,000.00"
        06/04;"TARIKAN ATM";0000;"500,000.00 DB";"11,800,000.00"
        PEND;"TRANSAKSI PENDING";0000;"100,000.00 DB";"11,700,000.00"
      ''';
      final hasil = ImporMutasiBank.parseCsv(csv, tahunDefault: 2026);
      expect(hasil.length, 2);
      expect(hasil[0].tanggal, '2026-04-05');
      expect(hasil[0].nominal, closeTo(2300000.0, 0.01));
      expect(hasil[0].masuk, isTrue);
      expect(hasil[1].tanggal, '2026-04-06');
      expect(hasil[1].nominal, closeTo(500000.0, 0.01));
      expect(hasil[1].masuk, isFalse);
    });
  });

  // =========================================================================
  // 7. SablonColorOptionTest & SuratJalanPdfDataTest (7 tests)
  // =========================================================================
  group('SablonColorOptionAndSuratJalanDataTest', () {
    test('StitchDesignTokens maps common Indonesian color names to non-null colorDot', () {
      final colors = [
        'Hitam',
        'Putih Susu',
        'Bening Transparan',
        'Merah',
        'Biru',
        'Hijau',
        'Kuning',
        'Emas Gold',
        'Pink',
        'Ungu',
        'Oranye',
        'Coklat',
        'Silver Abu',
      ];
      for (final c in colors) {
        final opt = StitchDesignTokens.withColor(c, c);
        expect(opt.colorDot, isNotNull, reason: 'Color dot should not be null for $c');
      }
    });

    test('SuratJalanData holds both cup items and separated lid items', () {
      const data = SuratJalanData(
        nomorSuratJalan: 'OUT/IPL/04/26/00001',
        nomorInvoice: 'INV/IPL/04/26/0001',
        tanggal: '2026-04-11',
        customerName: 'Budi Kopi',
        items: [
          SuratJalanItem(
            no: 1,
            kodeBarang: 'PP-16OZ',
            namaBarang: 'Cup PP 16oz',
            spesifikasi: 'Sablon 1 Warna - Hitam',
            qty: 2000,
          ),
        ],
        itemsTutup: [
          SuratJalanItemTutup(
            no: 1,
            namaTutup: 'Tutup Cup PP 16oz',
            warnaTutup: 'Hitam',
            qty: 2000,
          ),
        ],
      );
      expect(data.items.length, 1);
      expect(data.itemsTutup.length, 1);
      expect(data.namaKepalaGudang, 'Kepala Gudang Indopack');
    });
  });
}
