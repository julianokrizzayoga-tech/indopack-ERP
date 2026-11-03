import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gudangku/core/entities.dart';
import 'package:gudangku/ui/screens/etalase.dart';

void main() {
  group('ProdukEtalase Model & Logic Test', () {
    test('ProdukEtalase instansiasi & toMap/fromMap round-trip', () {
      final p = ProdukEtalase(
        id: 'test-cup-1',
        kodeBarang: 'CUP-16-PP',
        nama: 'Cup PP 16oz Oval Test',
        ukuran: '16 oz',
        material: 'PP Bening',
        harga: 750,
        moq: 'MOQ 1.000 pcs',
        lids: ['Dome Lid 95mm', 'Flat Lid 95mm'],
        straws: ['Sedotan Plastik Higienis'],
        fotoUrl: 'https://example.com/cup.jpg',
        tag: 'Terlaris',
        aktif: true,
      );

      final map = p.toMap();
      expect(map['id'], 'test-cup-1');
      expect(map['kodeBarang'], 'CUP-16-PP');
      expect(map['nama'], 'Cup PP 16oz Oval Test');
      expect(map['harga'], 0, reason: 'harga tidak pernah dikirim ke web');
      expect(map['lids'], contains('Dome Lid 95mm'));

      final restored = ProdukEtalase.fromMap(map);
      expect(restored.id, p.id);
      expect(restored.kodeBarang, p.kodeBarang);
      expect(restored.nama, p.nama);
      expect(restored.ukuran, p.ukuran);
      expect(restored.material, p.material);
      expect(restored.moq, p.moq);
      expect(restored.lids, equals(p.lids));
      expect(restored.straws, equals(p.straws));
      expect(restored.fotoUrl, p.fotoUrl);
      expect(restored.tag, p.tag);
      expect(restored.aktif, isTrue);
    });

    test('ProdukEtalase fallback default fromMap dengan nilai kosong', () {
      final restored = ProdukEtalase.fromMap({});
      expect(restored.id, isEmpty);
      expect(restored.kodeBarang, isEmpty);
      expect(restored.nama, isEmpty);
      expect(restored.harga, 0);
      expect(restored.moq, 'MOQ 1.000 pcs');
      expect(restored.lids, isEmpty);
      expect(restored.straws, isEmpty);
      expect(restored.aktif, isTrue);
    });

    test('Status aktif dapat diubah untuk menyembunyikan/menampilkan dari etalase', () {
      final p = ProdukEtalase(
        id: 'cup-2',
        kodeBarang: 'CUP-12-PP',
        nama: 'Cup PP 12oz',
        ukuran: '12 oz',
        material: 'PP Bening',
        harga: 650,
        moq: 'MOQ 1.000 pcs',
        lids: ['Flat Lid 95mm'],
        straws: [],
        fotoUrl: '',
        aktif: true,
      );

      p.aktif = false;
      expect(p.aktif, isFalse);
      expect(p.toMap()['aktif'], isFalse);
    });

    test('Foto produk berubah secara unik untuk setiap ukuran cup (8oz - 22oz)', () {
      final p = ProdukEtalase(
        id: 'cup-multi-size',
        kodeBarang: 'CUP-PP-OVAL',
        nama: 'Cup PP Oval Custom',
        ukuran: '16 oz',
        material: 'PP Bening',
        harga: 750,
        moq: 'MOQ 1.000 pcs',
        lids: ['Flat Lid 95mm (Datar)', 'Dome Lid 95mm (Cembung)'],
        straws: ['Sedotan Plastik Higienis'],
        fotoUrl: 'assets/cup_16oz.jpeg',
      );

      final sizes = ['8 oz', '12 oz', '14 oz', '16 oz', '18 oz', '22 oz'];
      final photos = <String>{};
      for (final sz in sizes) {
        final photo = p.fotoUntukUkuran(sz);
        expect(photo, isNotEmpty);
        expect(photo, equals(kSizePresetAssets[sz]));
        photos.add(photo);
      }
      // Semua 6 ukuran wajib memiliki foto yang berbeda
      expect(photos.length, equals(sizes.length));
    });
  });

  group('EtalaseScreen Widget Dynamic Size Photo Switching Test', () {
    testWidgets('Mengganti ukuran cup pada kartu & detail mengubah foto produk sesuai ukuran', (tester) async {
      final sampleProd = ProdukEtalase(
        id: 'cup-test-ui',
        kodeBarang: 'CUP-16-PP-OVAL',
        nama: 'Cup PP Oval Kopi Custom',
        ukuran: '16 oz',
        material: 'PP Bening',
        harga: 750,
        moq: 'MOQ 1.000 pcs',
        lids: ['Flat Lid 95mm (Datar)', 'Dome Lid 95mm (Cembung)'],
        straws: ['Sedotan Plastik Higienis'],
        fotoUrl: 'assets/cup_16oz.jpeg',
        tag: 'Terlaris',
        aktif: true,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: EtalaseScreen(initialProducts: [sampleProd]),
        ),
      );
      await tester.pumpAndSettle();

      // Awalnya ukuran aktif adalah 16 oz dengan foto assets/cup_16oz.jpeg
      expect(
        find.byKey(const ValueKey('card_cup_photo_cup-test-ui_16 oz_assets/cup_16oz.jpeg')),
        findsOneWidget,
      );

      // Klik ukuran 12 oz pada kartu -> foto otomatis berubah ke assets/cup_12oz.jpeg
      await tester.tap(find.byKey(const Key('card_size_chip_cup-test-ui_12 oz')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('card_cup_photo_cup-test-ui_12 oz_assets/cup_12oz.jpeg')),
        findsOneWidget,
      );

      // Klik ukuran 22 oz pada kartu -> foto otomatis berubah ke assets/cup_22oz.jpeg
      await tester.tap(find.byKey(const Key('card_size_chip_cup-test-ui_22 oz')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('card_cup_photo_cup-test-ui_22 oz_assets/cup_22oz.jpeg')),
        findsOneWidget,
      );

      // Buka Detail Produk & uji pergantian ukuran di halaman detail
      await tester.ensureVisible(find.text('Detail'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Detail'));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('detail_main_22 oz_0_assets/cup_22oz.jpeg')),
        findsOneWidget,
      );

      // Pilih 14 oz di detail -> foto utama berubah menjadi assets/cup_14oz.jpeg
      await tester.ensureVisible(find.byKey(const Key('detail_size_chip_14 oz')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('detail_size_chip_14 oz')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('detail_main_14 oz_0_assets/cup_14oz.jpeg')),
        findsOneWidget,
      );

      // Pilih 18 oz di detail -> foto utama berubah menjadi assets/cup_18oz.jpeg
      await tester.ensureVisible(find.byKey(const Key('detail_size_chip_18 oz')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('detail_size_chip_18 oz')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('detail_main_18 oz_0_assets/cup_18oz.jpeg')),
        findsOneWidget,
      );
    });
  });

  test('etalase dari stok: SKU cup per material+bentuk, foto admin dipertahankan, harga tidak dikirim', () {
    const stok = [
      ProductEntity(kodeBarang: 'PP-PP12-C001-O-BNG', namaBarang: 'PP 12 OZ Oval', material: 'PP', bottomType: 'Oval', ukuran: '12 OZ', kategori: 'BODY', hargaJual: 1300, moq: 1000),
      ProductEntity(kodeBarang: 'PP-PP16-C001-O-BNG', namaBarang: 'PP 16 OZ Oval', material: 'PP', bottomType: 'Oval', ukuran: '16 OZ', kategori: 'BODY', moq: 500),
      ProductEntity(kodeBarang: 'PET-PET16-C001-F-BNG', namaBarang: 'PET 16 OZ Flat', material: 'PET', bottomType: 'Flat', ukuran: '16 OZ', kategori: 'BODY'),
      ProductEntity(kodeBarang: 'LID-PP95-L001-BNG', namaBarang: 'Tutup Dome 95', material: 'PP', ukuran: '95 MM', kategori: 'TUTUP'),
      ProductEntity(kodeBarang: 'ARSIP', namaBarang: 'lama', material: 'PS', bottomType: 'Flat', ukuran: '8 OZ', kategori: 'BODY', isArchived: true),
    ];
    final lama = [
      ProdukEtalase(id: 'STOK-PP-OVAL', kodeBarang: 'x', nama: 'Cup PP Oval Terlaris', ukuran: '16 oz', material: 'PP', harga: 750, moq: '', lids: const [], straws: const ['Sedotan Kertas'],
          fotoUrl: 'https://res.cloudinary.com/x/a.jpg', aktif: false),
      ProdukEtalase(id: 'MANUAL-1', kodeBarang: 'M', nama: 'Paper Cup', ukuran: '8 oz', material: 'Paper', harga: 0, moq: '', lids: const [], straws: const [], fotoUrl: 'assets/cup1.jpeg'),
    ];
    final hasil = gabungDenganStok(lama, stok);
    expect(hasil.map((x) => x.id).toList(), ['STOK-PP-OVAL', 'STOK-PET-FLAT', 'MANUAL-1']);
    final pp = hasil.first;
    expect(pp.sizes, ['12 oz', '16 oz']);
    expect(pp.moq, 'MOQ 500 pcs');
    expect(pp.lids, ['Tutup Dome 95']);
    expect((pp.nama, pp.fotoUrl, pp.aktif), ('Cup PP Oval Terlaris', 'https://res.cloudinary.com/x/a.jpg', false));
    expect(pp.straws, isEmpty, reason: 'Indopack tidak menjual sedotan');
    final web = hasil[1].toMap();
    expect((web['price'], web['harga']), (0, 0));
    expect(web['img'], '/assets/cup_16oz.jpeg', reason: 'aset app dikirim sebagai jalur web absolut');
    // Fase 8: spesifikasi per ukuran dari master stok, tanpa harga.
    expect(pp.spek['16 oz']!['Kapasitas'], '16 oz (± 473 ml)');
    expect(pp.spek['16 oz']!['Minimal order'], '500 pcs');
    expect(pp.spek['12 oz']!['Kode'], 'PP-PP12-C001-O-BNG');
    expect(pp.spek['16 oz']!.containsKey('Diameter mulut'), isFalse, reason: 'nama tutup tanpa "mm"');
    expect((pp.toMap()['spek'] as Map).keys, ['12 oz', '16 oz']);
    expect(pp.toMap().toString().contains('1300'), isFalse, reason: 'harga jual tidak ikut ke web');

    // Pasangan pilihan admin tidak ditimpa sinkron; tutup yang hilang dari stok dibuang; sedotan dari stok.
    final stok2 = [
      ...stok,
      const ProductEntity(kodeBarang: 'LID-FLAT-90', namaBarang: 'Tutup Flat 90', material: 'PP', ukuran: '90 MM', kategori: 'TUTUP'),
      const ProductEntity(kodeBarang: 'STR-6', namaBarang: 'Sedotan 6 mm Hitam', material: 'PP', bottomType: 'Flat', ukuran: '-', kategori: 'BODY'),
    ];
    final diatur = gabungDenganStok(hasil, stok2);
    expect(diatur.map((x) => x.id), isNot(contains('STOK-PP-FLAT')), reason: 'sedotan bukan kartu cup');
    expect(diatur[1].lids, ['Tutup Dome 95', 'Tutup Flat 90'], reason: 'belum diatur: semua tutup');
    diatur[1]
      ..lids = ['Tutup Flat 90', 'Tutup Hilang']
      ..pasanganDiatur = true;
    final lagi = gabungDenganStok(diatur, stok2);
    expect(lagi[1].lids, ['Tutup Flat 90']);
    expect(lagi[1].pasanganDiatur, isTrue);
    expect(gabungDenganStok(const [], stok2).first.straws, isEmpty);
  });
}
