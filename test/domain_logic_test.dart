import 'package:flutter_test/flutter_test.dart';
import 'package:gudangku/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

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
      // Batas tingkat sesuai tabel owner (Formatters.kt); tabel lama di tes ini salah.
      expect(Formatters.feeMarketingPersen(2499999.0), 6.0);
      expect(Formatters.feeMarketingPersen(2500000.0), 5.0);
      expect(Formatters.feeMarketingPersen(5000000.0), 5.0);
      expect(Formatters.feeMarketingPersen(10000000.0), 4.0);
      expect(Formatters.feeMarketingPersen(25000000.0), 3.0);
      expect(Formatters.feeMarketingPersen(25000001.0), 2.0);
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
  // PenawaranHargaTest: lihat test/kotlin_lain_port_test.dart (versi lama di sini menguji teks karangan, bukan Kotlin).

  // =========================================================================
  // 5. OcrReceiptParserTest & OcrSuratJalanParsingTest (12 tests)
  // =========================================================================
  // OCR: lihat test/kotlin_lain_port_test.dart (OcrReceiptParserTest dari Kotlin). OCR surat jalan/faktur supplier tidak dipakai (keputusan owner).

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

    test('tanda DB/CR di kolom sesudah Jumlah tidak terbaca sebagai uang masuk', () {
      const csv = '''
        Tanggal Transaksi,Keterangan,Cabang,Jumlah,,Saldo
        05/04/2026,"TRSF CR KOPI",0000,2300000.00,CR,12300000.00
        06/04/2026,"BYR PLN",0000,500000.00,DB,11800000.00
      ''';
      final hasil = ImporMutasiBank.parseCsv(csv);
      expect([for (final b in hasil) (b.masuk, b.nominal)], [(true, 2300000.0), (false, 500000.0)]);
    });

    test('baris .xlsx: tanggal nomor seri Excel, kolom "Mutasi Debit/Kredit", angka desimal mentah', () {
      final hasil = ImporMutasiBank.parseBaris([
        ['Tanggal', 'Keterangan', 'Mutasi Debit', 'Mutasi Kredit', 'Saldo'],
        ['46302', 'TRANSFER MASUK', '0', '1250000.5', '9000000'], // 46023 = 1 Jan 2026, +279 hari
        ['46303.0', 'BAYAR SUPPLIER', '750000', '0', '8250000'],
      ]);
      expect([for (final b in hasil) (b.tanggal, b.masuk, b.nominal)], [('2026-10-07', true, 1250000.5), ('2026-10-08', false, 750000.0)]);
      expect(ImporMutasiBank.angka('1.250.000'), 1250000);
      expect(ImporMutasiBank.angka('1,250,000.00'), 1250000);
    });

    test('tanggal tanpa tahun yang jatuh di masa depan memakai tahun lalu', () {
      final besok = DateTime.now().add(const Duration(days: 40));
      final teks = '${besok.day}/${besok.month}';
      expect(ImporMutasiBank.tanggalIso(teks, besok.year), startsWith('${besok.year - 1}-'));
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

  test('customerOdooFieldsSurviveCloudAndLocalRoundTrip', () {
    const c = CustomerEntity(id: 'C9', namaCustomer: 'Raka', jenisUsaha: 'Kedai kopi', terminDefault: 'dp30', marketing: 'Muslim');
    final cloud = CustomerEntity.fromFirestore('C9', c.toFirestoreMap());
    final lokal = customerEntityFromJson(Map<String, dynamic>.from(c.toJson()));
    for (final x in [cloud, lokal]) {
      expect((x.jenisUsaha, x.terminDefault, x.marketing), ('Kedai kopi', 'dp30', 'Muslim'));
    }
    // Dokumen lama dari Kotlin tanpa field baru tetap terbaca
    expect(CustomerEntity.fromFirestore('C1', {'namaCustomer': 'Toko A'}).marketing, isNull);
  });

  test('roleComesFromEmailListNotWordsInEmail', () {
    expect(FirebaseAuthManager.determineRoleForEmail('gudang.produksi@gmail.com'), UserRole.SUPER_ADMIN);
    expect(FirebaseAuthManager.determineRoleForEmail(' IndopackLestari56@gmail.com '), UserRole.OPERATOR);
    expect(FirebaseAuthManager.determineRoleForEmail('rafkazrul@gmail.com'), UserRole.SUPER_ADMIN);
    // Operator ke-2 yang ditambah owner dari app (menu Staf).
    FirebaseAuthManager.stafTambahan = {'operator2@gmail.com': 'OPERATOR', 'admin2@gmail.com': 'ADMIN'};
    expect(FirebaseAuthManager.determineRoleForEmail(' Operator2@gmail.com '), UserRole.OPERATOR);
    expect(FirebaseAuthManager.determineRoleForEmail('admin2@gmail.com'), UserRole.SUPER_ADMIN);
    FirebaseAuthManager.stafTambahan = {};
  });

  test('operator tambahan dikenali dari daftar staf di HP sebelum daftar awan termuat', () async {
    SharedPreferences.setMockInitialValues({'staf_tambahan': '{"operator3@gmail.com":"OPERATOR"}'});
    FirebaseAuthManager.stafTambahan = {};
    await FirebaseAuthManager.muatStafLokal();
    expect(FirebaseAuthManager.determineRoleForEmail('operator3@gmail.com'), UserRole.OPERATOR);
    FirebaseAuthManager.stafTambahan = {};
  });

  test('kodeSkuOtomatis sama dengan buildKodeAndNama Kotlin', () {
    expect(kodeSkuOtomatis(material: 'PET', ukuran: '16 OZ', bentuk: 'Flat', warna: 'COKLAT', model: 'C001', kategori: 'BODY'), 'PET-PET16-C001-F-CKL');
    expect(kodeSkuOtomatis(material: 'pp', ukuran: '22oz', bentuk: 'Oval', warna: 'Bening', model: 'c002', kategori: 'BODY'), 'PP-PP22-C002-O-BNG');
    expect(kodeSkuOtomatis(material: 'PET', ukuran: '95 MM', bentuk: 'Dome', warna: 'BENING', model: '', kategori: 'TUTUP'), 'LID-PET95-L001-BNG');
  });

  test('nomor model naik per material + ukuran + kategori', () async {
    FirestoreSyncManager.disableCloudForTesting = true;
    final r = IndopackRepository(AppDatabase());
    await r.saveProduct(const ProductEntity(kodeBarang: 'PET-PET16-C001-F-BNG', namaBarang: 'a', material: 'PET', ukuran: '16 OZ', kategori: 'BODY', model: 'C001'), isNew: true);
    await r.saveProduct(const ProductEntity(kodeBarang: 'PET-PET16-C002-O-BNG', namaBarang: 'b', material: 'PET', ukuran: '16 OZ', kategori: 'BODY', model: 'C002'), isNew: true);
    expect(await r.generateNextModelNumber('PET', '16 OZ', 'BODY'), 'C003');
    expect(await r.generateNextModelNumber('PET', '12 OZ', 'BODY'), 'C001');
    expect(await r.generateNextModelNumber('PET', '16 OZ', 'TUTUP'), 'L001');
  });
}
