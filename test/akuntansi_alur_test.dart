// Uji akuntansi satu alur penuh dengan angka yang dihitung manual (bukan dari kode):
// modal -> PO -> terima (ongkir) -> faktur -> retur ke supplier -> jual -> kirim -> terima bayar -> bayar supplier.
import 'package:flutter_test/flutter_test.dart';
import 'package:gudangku/core/pembelian.dart';
import 'package:gudangku/core/retur_supplier.dart';
import 'package:gudangku/main.dart';

void main() {
  late IndopackRepository r;
  const po = PurchaseOrderEntity(
      id: 'PO-1', nomorPO: 'PO/IPL/2611/001', supplierId: 'S-1', tanggalPesan: '2026-11-01', status: 'Dikirim Supplier', totalHarga: 1000000);
  const item = PurchaseOrderItemEntity(
      id: 'PO-1-0', poId: 'PO-1', kodeBarang: 'PET12', namaBarang: 'PET 12 oz', qty: 1000, hargaSatuan: 1000, subtotal: 1000000);
  const inv = InvoiceEntity(
      id: 'INV-1', nomorInvoice: 'INV-1', tanggal: '2026-11-05', customerId: 'C1', subtotal: 750000, diskonPersen: 0,
      diskonNominal: 0, downPayment: 0, totalAkhir: 750000, statusPesanan: 'Diproses', createdAt: 1);

  setUp(() async {
    FirestoreSyncManager.disableCloudForTesting = true;
    r = IndopackRepository(AppDatabase());
    await r.saveProduct(const ProductEntity(kodeBarang: 'PET12', namaBarang: 'PET 12 oz', hargaBeli: 1000), isNew: true);
    await r.saveSupplier(const SupplierEntity(id: 'S-1', nama: 'CV Plastik Jaya', alamat: '-', terminHari: 30));
    r.db.store.customers['C1'] = const CustomerEntity(id: 'C1', namaCustomer: 'Kopi A');
    await r.recordManualCashflow(const CashflowTransactionEntity(
        id: 'MODAL', tanggal: '2026-11-01', nominal: 10000000, kategori: 'Setoran Modal', tipe: 'MASUK',
        metodePembayaran: 'Transfer Bank', keterangan: 'Modal awal'));
    await r.createPurchaseOrder(po, [item]);
    // 1000 pcs x Rp1.000, ongkir Rp50.000 -> modal Rp1.050/pcs.
    await terimaPo(r, po: po, supplier: 'CV Plastik Jaya', baris: [const BarisTerima(item, 1000)], ongkir: 50000, tanggal: '2026-11-02');
  });

  Future<Map<String, double>> saldo() async {
    await r.postingJurnal('2026-11-30');
    final lap = (await r.laporanJurnal('2026-01-01', '2026-12-31'))!;
    final m = <String, double>{};
    for (final s in lap.laporan.neracaSaldo) {
      m[s.akun] = (m[s.akun] ?? 0) + s.saldo;
    }
    return m;
  }

  HutangPiutangEntity hutangPo() => r.db.store.hutangPiutangs.values.firstWhere((h) => h.poId == 'PO-1' && h.nominal > 0);

  Future<void> jualKirimBayar() async {
    await r.createInvoiceAtomic(inv, [
      const InvoiceItemEntity(
          id: 'INV-1-1', invoiceId: 'INV-1', no: 1, kodeBarang: 'PET12', namaBarang: 'PET 12 oz', qty: 500, hargaSatuan: 1500,
          subtotal: 750000, printSablon: 'Polos'),
    ]);
    await r.approveInvoice('INV-1');
    // Polos tanpa izin tanpa-DP: bayar dulu, baru boleh dikirim (aturan owner).
    await r.recordInvoicePaymentWithProof(
        invoiceId: 'INV-1', jumlah: 750000, tanggal: '2026-11-06', metode: 'Transfer Bank BCA', buktiPath: 'bukti.jpg');
    await r.kirimPesanan(invoiceId: 'INV-1', namaKurir: 'Kurir', fotoKurir: 'sj.jpg', tanggal: '2026-11-07');
  }

  test('alur.faktur_dulu: retur sesudah faktur, angka akhir sama dengan hitungan manual', () async {
    await r.completeSupplierInvoice(hutangPo().id, 'FK-1', '2026-11-03');
    await r.returKeSupplier(kodeBarang: 'PET12', qty: 100, supplier: 'CV Plastik Jaya', alasan: 'Cacat');
    await jualKirimBayar();
    await r.recordHutangPiutangPayment(
        id: hutangPo().id, jumlah: r.sisaHutangPiutang(hutangPo()), tanggal: '2026-11-08', metode: 'Transfer Bank', sumberDana: 'BCA');

    final s = await saldo();
    double a(String akun) => s[akun] ?? 0;
    // Hitungan manual:
    // Kas      = 10.000.000 - 50.000 ongkir + 750.000 bayar customer - 900.000 bayar supplier = 9.800.000
    // Persediaan = 1.050.000 - 105.000 retur (100 x 1.050) - 525.000 HPP (500 x 1.050) = 420.000
    // Utang    = 1.000.000 - 100.000 nota kredit (harga beli 100 x 1.000) - 900.000 = 0
    // Ongkir retur 100 x 50 = 5.000 tidak dikembalikan supplier -> beban 5300 Kerugian Persediaan, bukan potongan hutang.
    expect(a(Akun.KERUGIAN_PERSEDIAAN), closeTo(5000, 0.5), reason: 'ongkir barang retur jadi kerugian');
    expect(a(Akun.KAS), closeTo(9800000, 0.5), reason: 'kas');
    expect(a(Akun.PERSEDIAAN), closeTo(420000, 0.5), reason: 'persediaan 400 pcs x 1.050');
    expect(a(Akun.UTANG_USAHA), closeTo(0, 0.5), reason: 'utang usaha lunas');
    expect(a(Akun.PEMBELIAN_BELUM_DITAGIH), closeTo(0, 0.5), reason: 'kliring pembelian nol');
    expect(a(Akun.PIUTANG_USAHA), closeTo(0, 0.5), reason: 'piutang lunas');
    expect(-a(Akun.PENJUALAN), closeTo(750000, 0.5), reason: 'penjualan');
    expect(a(Akun.HPP), closeTo(525000, 0.5), reason: 'HPP 500 x 1.050');
    // Neraca seimbang: aset = kewajiban + ekuitas (modal 10.000.000 + laba 220.000).
    final aset = a(Akun.KAS) + a(Akun.PERSEDIAAN) + a(Akun.PIUTANG_USAHA);
    expect(aset, closeTo(10220000, 0.5), reason: 'aset = modal + laba (750.000 - 525.000 - 5.000)');
  });

  test('alur.retur_dulu: retur sebelum faktur memotong hutang sebesar harga beli, bukan modal + ongkir', () async {
    await r.returKeSupplier(kodeBarang: 'PET12', qty: 100, supplier: 'CV Plastik Jaya', alasan: 'Cacat');
    expect(r.sisaHutangPiutang(hutangPo()), closeTo(900000, 0.5), reason: 'supplier hanya mengembalikan 100 x Rp1.000');
    final s = await saldo();
    expect(s[Akun.UTANG_USAHA] ?? 0, closeTo(-900000, 0.5));
    expect(s[Akun.PEMBELIAN_BELUM_DITAGIH] ?? 0, closeTo(0, 0.5));
    expect(s[Akun.PERSEDIAAN] ?? 0, closeTo(945000, 0.5), reason: '900 pcs x 1.050');
  });

  test('alur.cek: semua cek konsistensi laporan lulus di akhir alur', () async {
    await r.completeSupplierInvoice(hutangPo().id, 'FK-1', '2026-11-03');
    await r.returKeSupplier(kodeBarang: 'PET12', qty: 100, supplier: 'CV Plastik Jaya', alasan: 'Cacat');
    await jualKirimBayar();
    await r.postingJurnal('2026-11-30');
    final cek = (await r.laporanJurnal('2026-01-01', '2026-12-31'))!.cek;
    for (final c in cek) {
      expect(c.menurutJurnal, closeTo(c.menurutData, 0.5), reason: c.nama);
    }
  });

  test('alur.emas: PO -> terima -> faktur -> jual -> kirim sebagian -> bayar -> retur -> tutup buku', () async {
    // 1. Faktur supplier
    await r.completeSupplierInvoice(hutangPo().id, 'FK-EMAS-1', '2026-11-03');

    // 2. Jual
    const invEmas = InvoiceEntity(
      id: 'INV-EMAS',
      nomorInvoice: 'INV-EMAS',
      tanggal: '2026-11-04',
      customerId: 'C1',
      subtotal: 900000,
      diskonPersen: 0,
      diskonNominal: 0,
      downPayment: 0,
      totalAkhir: 900000,
      statusPesanan: 'Diproses',
      createdAt: 2,
    );
    await r.createInvoiceAtomic(invEmas, [
      const InvoiceItemEntity(
        id: 'INV-EMAS-1',
        invoiceId: 'INV-EMAS',
        no: 1,
        kodeBarang: 'PET12',
        namaBarang: 'PET 12 oz',
        qty: 600,
        hargaSatuan: 1500,
        subtotal: 900000,
        printSablon: 'Polos',
      ),
    ]);
    await r.approveInvoice('INV-EMAS');
    r.db.store.invoices['INV-EMAS'] = r.db.store.invoices['INV-EMAS']!.copyWith(produksiTanpaDp: true);

    // 3. Kirim sebagian: 400 dari 600 pcs
    await r.kirimSebagian(
      invoiceId: 'INV-EMAS',
      qty: {'INV-EMAS-1': 400},
      namaKurir: 'Budi',
      fotoKurir: 'sj1.jpg',
      tanggal: '2026-11-05',
    );

    // 4. Bayar sebagian: Rp500.000
    await r.recordInvoicePaymentWithProof(
      invoiceId: 'INV-EMAS',
      jumlah: 500000,
      tanggal: '2026-11-06',
      metode: 'Transfer Bank BCA',
      buktiPath: 'bukti.jpg',
    );

    // 5. Retur ke supplier: 100 pcs cacat
    await r.returKeSupplier(kodeBarang: 'PET12', qty: 100, supplier: 'CV Plastik Jaya', alasan: 'Cacat');

    // 6. Bayar sisa hutang supplier
    await r.recordHutangPiutangPayment(
      id: hutangPo().id,
      jumlah: r.sisaHutangPiutang(hutangPo()),
      tanggal: '2026-11-08',
      metode: 'Transfer Bank',
      sumberDana: 'BCA',
    );

    // 7. Tutup buku
    await r.tutupBuku('2026-11-30', '2026-12-01');

    // 8. Assertions
    final lap = (await r.laporanJurnal('2026-01-01', '2026-12-31'))!;
    final s = await saldo();
    double a(String akun) => s[akun] ?? 0;

    // Neraca seimbang
    final totalDebet = lap.laporan.neracaSaldo.where((ns) => ns.saldo > 0).fold(0.0, (sum, ns) => sum + ns.saldo);
    final totalKredit = lap.laporan.neracaSaldo.where((ns) => ns.saldo < 0).fold(0.0, (sum, ns) => sum - ns.saldo);
    expect(totalDebet, closeTo(totalKredit, 0.5), reason: 'neraca saldo seimbang');

    // Piutang = 600.000 (nilai terkirim) - 500.000 (bayar) = 100.000
    expect(a(Akun.PIUTANG_USAHA), closeTo(100000, 0.5), reason: 'piutang di jurnal sesuai sisa nilai kirim');

    // Hutang lunas
    expect(a(Akun.UTANG_USAHA), closeTo(0, 0.5), reason: 'utang usaha lunas');

    // Sisa batch dan persediaan
    final sisaPcs = r.db.stockBatches.fold<int>(0, (sum, b) => sum + b.qtyTersisa);
    expect(sisaPcs, equals(500), reason: 'sisa fisik 500 pcs');
    expect(a(Akun.PERSEDIAAN), closeTo(525000, 0.5), reason: 'persediaan 500 pcs x 1.050');

    // Cek konsistensi
    for (final c in lap.cek) {
      expect(c.menurutJurnal, closeTo(c.menurutData, 0.5), reason: c.nama);
    }

    // Posting kedua kali idempoten
    final postingUlang = await r.postingJurnal('2026-12-01');
    expect(postingUlang, equals(0), reason: 'posting kedua kali idempoten (0 jurnal baru)');
  });
}
