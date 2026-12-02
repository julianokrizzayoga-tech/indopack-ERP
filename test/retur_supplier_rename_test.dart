import 'package:flutter_test/flutter_test.dart';
import 'package:gudangku/core/pembelian.dart';
import 'package:gudangku/core/retur_supplier.dart';
import 'package:gudangku/main.dart';

void main() {
  setUp(() => FirestoreSyncManager.disableCloudForTesting = true);

  test('retur.supplier: ganti nama supplier, retur tetap memotong hutang supplier itu lewat supplierId', () async {
    final r = IndopackRepository(AppDatabase());

    // 1. Setup supplier awal
    r.db.store.suppliers['SUP-1'] = const SupplierEntity(
      id: 'SUP-1',
      nama: 'Pabrik Plastik Lama',
    );
    r.db.store.products['CUP'] = const ProductEntity(
      kodeBarang: 'CUP',
      namaBarang: 'Cup 16oz',
      hargaBeli: 200,
      harga: 300,
      stockQty: 500,
    );

    // 2. Ada batch stok dan hutang pembelian ke supplier itu
    await r.recordIncomingStockBatch(
      kodeBarang: 'CUP',
      qty: 500,
      hppSatuan: 200,
      noPoOrRef: 'PO-001',
      supplierId: 'SUP-1',
    );
    final hutangAwal = HutangPiutangEntity(
      id: 'HTG-PO-001',
      tipe: 'HUTANG',
      pihak: 'Pabrik Plastik Lama',
      pihakId: 'SUP-1',
      keterangan: 'Hutang pembelian PO-001',
      nominal: 100000,
      tanggal: '2026-11-01',
      statusFaktur: 'TERBIT',
    );
    r.db.store.hutangPiutangs['HTG-PO-001'] = hutangAwal;

    // Pastikan hutang terbuka terdeteksi
    expect(r.hutangPembelianTerbuka('Pabrik Plastik Lama').length, 1);

    // 3. Supplier diganti namanya
    r.db.store.suppliers['SUP-1'] = const SupplierEntity(
      id: 'SUP-1',
      nama: 'PT Mitra Plastik Baru',
    );

    // 4. Retur 100 pcs barang ke supplier dengan supplierId 'SUP-1'
    final nilai = await r.returKeSupplier(
      kodeBarang: 'CUP',
      qty: 100,
      supplier: 'PT Mitra Plastik Baru',
      supplierId: 'SUP-1',
      alasan: 'Cacat produksi',
    );

    expect(nilai, 20000);

    // 5. Hutang harus terpotong dari 100.000 menjadi 80.000 (bukan jadi piutang baru)
    final sisa = r.sisaHutangPiutang(r.db.store.hutangPiutangs['HTG-PO-001']!);
    expect(sisa, 80000, reason: 'retur ke supplier tetap memotong hutang walaupun nama supplier sudah diganti');

    // Tidak boleh ada piutang baru yang salah terbit
    final adaPiutang = r.db.store.hutangPiutangs.values.any((h) => h.tipe == 'PIUTANG');
    expect(adaPiutang, isFalse, reason: 'karena hutang masih cukup, tidak boleh jadi piutang');
  });

  test('J1: ganti nama supplier tetap hubungkan PO, hutang, batch, leadTime, dan getVendorSummary lewat supplierId', () async {
    final r = IndopackRepository(AppDatabase());

    r.db.store.suppliers['SUP-1'] = const SupplierEntity(
      id: 'SUP-1',
      nama: 'PT A',
    );
    r.db.store.products['CUP-1'] = const ProductEntity(
      kodeBarang: 'CUP-1',
      namaBarang: 'Cup 14oz',
      hargaBeli: 150,
      harga: 250,
      stockQty: 0,
    );

    // 1. PO diterima dan PO aktif dengan supplierId 'SUP-1'
    await r.createPurchaseOrder(
      const PurchaseOrderEntity(
        id: 'PO-LAMA-0',
        nomorPO: 'PO/000',
        supplierId: 'SUP-1',
        tanggalPesan: '2026-10-01',
        diterimaTanggal: '2026-10-05',
        status: 'Diterima',
        totalHarga: 300000,
      ),
      [
        const PurchaseOrderItemEntity(
          id: 'POI-0',
          poId: 'PO-LAMA-0',
          kodeBarang: 'CUP-1',
          namaBarang: 'Cup 14oz',
          qty: 2000,
          hargaSatuan: 150,
        ),
      ],
    );

    // 2. Pembelian via Excel restock dengan supplierId 'SUP-1'
    await r.processExcelRestockRows(
      'beli_pta.xlsx',
      const [
        ProductEntity(
          kodeBarang: 'CUP-1',
          namaBarang: 'Cup 14oz',
          hargaBeli: 155,
          harga: 250,
          stockQty: 1000,
        ),
      ],
      const [],
      supplier: 'SUP-1',
    );

    // Pastikan batch stok menyimpan supplierId canonical 'SUP-1'
    expect(r.db.stockBatches.single.supplierId, 'SUP-1');

    // 3. Supplier diganti namanya dari 'PT A' menjadi 'PT A Baru'
    const supplierBaru = SupplierEntity(
      id: 'SUP-1',
      nama: 'PT A Baru',
    );
    r.db.store.suppliers['SUP-1'] = supplierBaru;

    // 4. getVendorSummary harus tetap menemukan PO dan hutang lama berdasarkan supplierId
    final summary = await r.getVendorSummary(supplierBaru);
    expect(summary.pos.length, 1);
    expect(summary.totalPembelian, 300000);
    expect(summary.utangBelumLunas, 155000);

    // 5. leadTimeSupplier dan skorSupplier memakai nama baru setelah rename
    final lead = r.leadTimeSupplier();
    expect(lead['PT A Baru'], 4.0);
    expect(r.skorSupplier(supplierBaru).leadTimeHari, 4.0);

    // 6. hutangPembelianTerbuka dan bandingHargaSupplier tetap terhubung ke nama baru
    expect(r.hutangPembelianTerbuka('PT A Baru', supplierId: 'SUP-1').length, 1);
    final banding = await r.bandingHargaSupplier('CUP-1');
    expect(banding.single.supplier, 'PT A Baru');
  });

  test('J9: retur ke supplier terhubung ke PO terkait sebagai nota kredit dan jurnal balik', () async {
    final r = IndopackRepository(AppDatabase());
    await r.saveProduct(
      const ProductEntity(kodeBarang: 'BOWL', namaBarang: 'Bowl 500ml', hargaBeli: 10000, stockQty: 0),
      isNew: true,
    );
    await r.saveSupplier(const SupplierEntity(id: 'SUP-1', nama: 'PT Pabrik', terminHari: 30));

    // PO-1 lama Rp 5.000.000 (tidak diretur)
    const po1 = PurchaseOrderEntity(
      id: 'PO-1',
      nomorPO: 'PO/001',
      supplierId: 'SUP-1',
      tanggalPesan: '2026-11-01',
      status: 'Dipesan',
      totalHarga: 5000000,
    );
    const it1 = PurchaseOrderItemEntity(
      id: 'POI-1',
      poId: 'PO-1',
      kodeBarang: 'BOWL',
      namaBarang: 'Bowl 500ml',
      qty: 500,
      hargaSatuan: 10000,
      subtotal: 5000000,
    );
    await r.createPurchaseOrder(po1, [it1]);
    await terimaPo(r, po: po1, supplier: 'PT Pabrik', baris: const [BarisTerima(it1, 500)], tanggal: '2026-11-01', nomorFaktur: 'FK-1');

    // PO-2 Rp 10.000.000 (akan diretur 200 pcs = Rp 2.000.000)
    const po2 = PurchaseOrderEntity(
      id: 'PO-2',
      nomorPO: 'PO/002',
      supplierId: 'SUP-1',
      tanggalPesan: '2026-11-05',
      status: 'Dipesan',
      totalHarga: 10000000,
    );
    const it2 = PurchaseOrderItemEntity(
      id: 'POI-2',
      poId: 'PO-2',
      kodeBarang: 'BOWL',
      namaBarang: 'Bowl 500ml',
      qty: 1000,
      hargaSatuan: 10000,
      subtotal: 10000000,
    );
    await r.createPurchaseOrder(po2, [it2]);
    await terimaPo(r, po: po2, supplier: 'PT Pabrik', baris: const [BarisTerima(it2, 1000)], tanggal: '2026-11-05', nomorFaktur: 'FK-2');

    final hPo1 = r.db.store.hutangPiutangs.values.firstWhere((h) => h.poId == 'PO-1' && h.nominal > 0);
    final hPo2 = r.db.store.hutangPiutangs.values.firstWhere((h) => h.poId == 'PO-2' && h.nominal > 0);
    expect(r.sisaHutangPiutang(hPo1), 5000000);
    expect(r.sisaHutangPiutang(hPo2), 10000000);

    final nilaiRetur = await r.returKeSupplier(
      kodeBarang: 'BOWL',
      qty: 200,
      supplier: 'PT Pabrik',
      supplierId: 'SUP-1',
      alasan: 'Cacat cetak',
      poId: 'PO-2',
    );
    expect(nilaiRetur, 2000000);

    // PO-2 terpotong menjadi 8.000.000, PO-1 tetap 5.000.000
    expect(r.sisaHutangPiutang(hPo1), 5000000);
    expect(r.sisaHutangPiutang(hPo2), 8000000);

    final notaKredit = r.db.store.hutangPiutangs.values.firstWhere((h) => h.id.startsWith(prefixHutangReturSupplier));
    expect(notaKredit.poId, 'PO-2');
    expect(notaKredit.nominal, -2000000);

    final now = DateTime.now();
    final akhir = '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
    await r.postingJurnal(akhir);
    final lap = (await r.laporanJurnal('2026-11-01', akhir))!;
    expect(lap.cek.every((c) => c.cocok), isTrue, reason: 'Semua cek konsistensi harus lolos setelah retur ke supplier');
    final saldoByAkun = {for (final s in lap.laporan.neracaSaldo) s.akun: s.saldo};
    expect(-(saldoByAkun[Akun.UTANG_USAHA] ?? 0), closeTo(13000000, 1)); // 5jt + 8jt
    expect(saldoByAkun[Akun.PERSEDIAAN] ?? 0, closeTo(13000000, 1)); // 5jt + 10jt - 2jt
    expect(saldoByAkun[Akun.PEMBELIAN_BELUM_DITAGIH] ?? 0, closeTo(0, 1));
  });
}
