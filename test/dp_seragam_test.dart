import 'package:flutter_test/flutter_test.dart';
import 'package:gudangku/main.dart';

/// H2 (P2-2): Penyeragaman alur DP saat buat invoice vs jalur bayar biasa.
/// DP yang dicatat saat invoice baru dibuat harus menghasilkan status pesanan,
/// pembayaran, dan cashflow log yang identik dengan pencatatan via
/// recordInvoicePaymentWithProof sesudah simpan.
void main() {
  test('DP via form awal vs via dialog pembayaran menghasilkan record identik', () async {
    final r = IndopackRepository(AppDatabase());

    // Setup: produk & customer
    await r.saveProduct(
      const ProductEntity(
        kodeBarang: 'CUP-H2',
        namaBarang: 'Cup H2',
        stockQty: 10000,
        hargaBeli: 200,
      ),
      isNew: true,
    );
    r.db.store.customers['CUST-H2'] = const CustomerEntity(
      id: 'CUST-H2',
      namaCustomer: 'PT Tester H2',
    );

    // ── Invoice A: DP dicatat via form pembuatan invoice ──
    final invoiceA = InvoiceEntity(
      id: 'INV-H2-A',
      nomorInvoice: 'INV/H2/A',
      customerId: 'CUST-H2',
      tanggal: '2026-11-15',
      subtotal: 5000000,
      diskonPersen: 0,
      diskonNominal: 0,
      downPayment: 1000000,
      totalAkhir: 5000000,
      statusApproval: 'Draft',
      statusPesanan: 'Diproses',
    );
    final itemA = const InvoiceItemEntity(
      id: 'IT-H2-A',
      invoiceId: 'INV-H2-A',
      no: 1,
      kodeBarang: 'CUP-H2',
      namaBarang: 'Cup H2',
      qty: 1000,
      hargaSatuan: 5000,
      subtotal: 5000000,
      totalModalPerPcs: 200,
    );
    await r.createInvoiceAtomic(
      invoiceA,
      [itemA],
      catatKeCashflow: true,
      rekeningSumber: 'Kas Tunai',
    );

    // ── Invoice B: simpan dulu tanpa DP, lalu DP dicatat via recordInvoicePaymentWithProof ──
    final invoiceB = InvoiceEntity(
      id: 'INV-H2-B',
      nomorInvoice: 'INV/H2/B',
      customerId: 'CUST-H2',
      tanggal: '2026-11-15',
      subtotal: 5000000,
      diskonPersen: 0,
      diskonNominal: 0,
      downPayment: 0,
      totalAkhir: 5000000,
      statusApproval: 'Draft',
      statusPesanan: 'Diproses',
    );
    final itemB = const InvoiceItemEntity(
      id: 'IT-H2-B',
      invoiceId: 'INV-H2-B',
      no: 1,
      kodeBarang: 'CUP-H2',
      namaBarang: 'Cup H2',
      qty: 1000,
      hargaSatuan: 5000,
      subtotal: 5000000,
      totalModalPerPcs: 200,
    );
    await r.createInvoiceAtomic(
      invoiceB,
      [itemB],
      catatKeCashflow: false,
      rekeningSumber: 'Kas Tunai',
    );
    // Sekarang bayar DP lewat dialog pembayaran
    await r.recordInvoicePaymentWithProof(
      invoiceId: 'INV-H2-B',
      jumlah: 1000000,
      tanggal: '2026-11-15',
      metode: 'Kas Tunai',
      catatan: 'Down Payment (DP) Invoice INV/H2/B',
      requestId: 'DP',
    );

    // ── Assert: statusPesanan identik ──
    final invA = r.db.store.invoices['INV-H2-A']!;
    final invB = r.db.store.invoices['INV-H2-B']!;
    expect(invA.statusPesanan, invB.statusPesanan,
        reason: 'statusPesanan harus identik (keduanya DP)');
    expect(invA.statusPesanan, 'DP',
        reason: 'invoice ber-DP statusnya harus DP');

    // ── Assert: remainingAmount identik ──
    expect(invA.remainingAmount, invB.remainingAmount,
        reason: 'sisa tagihan harus identik');
    expect(invA.remainingAmount, 4000000,
        reason: 'totalAkhir 5.000.000 - DP 1.000.000 = 4.000.000');

    // ── Assert: jumlah record Payment identik ──
    final payA = r.db.store.payments.values
        .where((p) => p.invoiceId == 'INV-H2-A')
        .toList();
    final payB = r.db.store.payments.values
        .where((p) => p.invoiceId == 'INV-H2-B')
        .toList();
    expect(payA.length, payB.length,
        reason: 'jumlah record pembayaran harus sama');
    expect(payA.length, 1, reason: 'harus ada tepat 1 payment untuk DP');
    expect(payA.first.jumlah, payB.first.jumlah,
        reason: 'nominal payment identik');

    // ── Assert: jumlah cashflow identik ──
    final cshA = r.db.store.cashflowTransactions.values
        .where((c) => c.invoiceId == 'INV-H2-A')
        .toList();
    final cshB = r.db.store.cashflowTransactions.values
        .where((c) => c.invoiceId == 'INV-H2-B')
        .toList();
    expect(cshA.length, cshB.length,
        reason: 'jumlah record cashflow harus sama');
    expect(cshA.length, 1, reason: 'harus ada tepat 1 cashflow untuk DP');
    expect(cshA.first.nominal, cshB.first.nominal,
        reason: 'nominal cashflow identik');
    expect(cshA.first.metodePembayaran, cshB.first.metodePembayaran,
        reason: 'metode pembayaran cashflow harus identik');

    // ── Assert: metode payment identik (termasuk format string) ──
    expect(payA.first.metode, payB.first.metode,
        reason: 'format metode pembayaran di payment harus identik');
  });

  test('DP via form awal: transfer bank harus melalui validasi bukti dan _cekPeriode', () async {
    final r = IndopackRepository(AppDatabase());

    await r.saveProduct(
      const ProductEntity(
        kodeBarang: 'CUP-H2B',
        namaBarang: 'Cup H2B',
        stockQty: 10000,
        hargaBeli: 200,
      ),
      isNew: true,
    );
    r.db.store.customers['CUST-H2B'] = const CustomerEntity(
      id: 'CUST-H2B',
      namaCustomer: 'PT Tester H2B',
    );

    // DP transfer bank TANPA bukti → harus ditolak (sama seperti recordInvoicePaymentWithProof)
    final invoiceNoBukti = InvoiceEntity(
      id: 'INV-H2B-NB',
      nomorInvoice: 'INV/H2B/NB',
      customerId: 'CUST-H2B',
      tanggal: '2026-11-15',
      subtotal: 5000000,
      diskonPersen: 0,
      diskonNominal: 0,
      downPayment: 1000000,
      totalAkhir: 5000000,
      statusApproval: 'Draft',
      statusPesanan: 'Diproses',
    );
    final itemNB = const InvoiceItemEntity(
      id: 'IT-H2B-NB',
      invoiceId: 'INV-H2B-NB',
      no: 1,
      kodeBarang: 'CUP-H2B',
      namaBarang: 'Cup H2B',
      qty: 1000,
      hargaSatuan: 5000,
      subtotal: 5000000,
      totalModalPerPcs: 200,
    );

    // Transfer BCA tanpa buktiDpPath → harus lempar ArgumentError
    await expectLater(
      r.createInvoiceAtomic(
        invoiceNoBukti,
        [itemNB],
        catatKeCashflow: true,
        rekeningSumber: 'BCA',
      ),
      throwsArgumentError,
    );
  });

  test('DP via form awal: statusPesanan harus konsisten dengan statusSetelahBayar', () async {
    final r = IndopackRepository(AppDatabase());

    await r.saveProduct(
      const ProductEntity(
        kodeBarang: 'CUP-H2C',
        namaBarang: 'Cup H2C',
        stockQty: 10000,
        hargaBeli: 200,
      ),
      isNew: true,
    );
    r.db.store.customers['CUST-H2C'] = const CustomerEntity(
      id: 'CUST-H2C',
      namaCustomer: 'PT Tester H2C',
    );

    // DP = totalAkhir (lunas langsung saat buat)
    final invoiceLunas = InvoiceEntity(
      id: 'INV-H2C-L',
      nomorInvoice: 'INV/H2C/L',
      customerId: 'CUST-H2C',
      tanggal: '2026-11-15',
      subtotal: 5000000,
      diskonPersen: 0,
      diskonNominal: 0,
      downPayment: 5000000,
      totalAkhir: 5000000,
      statusApproval: 'Draft',
      statusPesanan: 'Diproses',
    );
    final itemL = const InvoiceItemEntity(
      id: 'IT-H2C-L',
      invoiceId: 'INV-H2C-L',
      no: 1,
      kodeBarang: 'CUP-H2C',
      namaBarang: 'Cup H2C',
      qty: 1000,
      hargaSatuan: 5000,
      subtotal: 5000000,
      totalModalPerPcs: 200,
    );
    await r.createInvoiceAtomic(
      invoiceLunas,
      [itemL],
      catatKeCashflow: true,
      rekeningSumber: 'Kas Tunai',
    );

    final inv = r.db.store.invoices['INV-H2C-L']!;
    // statusSetelahBayar(_, sisa: 0, dibayar: 5000000) → 'Lunas'
    expect(inv.statusPesanan, 'Lunas',
        reason: 'DP = totalAkhir harus menghasilkan Lunas');
    expect(inv.remainingAmount, 0.0,
        reason: 'sisa tagihan harus 0');

    // Sekarang simulasi: jika invoice sudah Siap Kirim, DP tidak boleh timpa status
    final invoiceSiap = InvoiceEntity(
      id: 'INV-H2C-SK',
      nomorInvoice: 'INV/H2C/SK',
      customerId: 'CUST-H2C',
      tanggal: '2026-11-15',
      subtotal: 5000000,
      diskonPersen: 0,
      diskonNominal: 0,
      downPayment: 1000000,
      totalAkhir: 5000000,
      statusApproval: 'Draft',
      statusPesanan: 'Siap Kirim',
    );
    final itemSK = const InvoiceItemEntity(
      id: 'IT-H2C-SK',
      invoiceId: 'INV-H2C-SK',
      no: 1,
      kodeBarang: 'CUP-H2C',
      namaBarang: 'Cup H2C',
      qty: 1000,
      hargaSatuan: 5000,
      subtotal: 5000000,
      totalModalPerPcs: 200,
    );
    await r.createInvoiceAtomic(
      invoiceSiap,
      [itemSK],
      catatKeCashflow: true,
      rekeningSumber: 'Kas Tunai',
    );

    final invSK = r.db.store.invoices['INV-H2C-SK']!;
    // statusSetelahBayar mengembalikan 'Siap Kirim' tanpa timpa ke 'DP'
    expect(invSK.statusPesanan, 'Siap Kirim',
        reason: 'status Siap Kirim tidak boleh ditimpa menjadi DP oleh pembayaran');
  });

  test('DP via form awal: tanggal di periode tertutup ditolak oleh _cekPeriode', () async {
    final r = IndopackRepository(AppDatabase());

    // Tutup buku sampai 2026-10-31
    r.db.store.jurnals['TUTUP-2026-10-31'] = JurnalEntity(
      id: 'TUTUP-2026-10-31',
      kunci: KUNCI_TUTUP_BUKU,
      versi: 1,
      tanggal: '2026-10-31',
      referensi: 'Tutup Buku',
      keterangan: 'Periode sampai 2026-10-31 dikunci',
      sidikJari: '',
    );

    await r.saveProduct(
      const ProductEntity(
        kodeBarang: 'CUP-H2D',
        namaBarang: 'Cup H2D',
        stockQty: 10000,
        hargaBeli: 200,
      ),
      isNew: true,
    );
    r.db.store.customers['CUST-H2D'] = const CustomerEntity(
      id: 'CUST-H2D',
      namaCustomer: 'PT Tester H2D',
    );

    final invoiceTutup = InvoiceEntity(
      id: 'INV-H2D-CL',
      nomorInvoice: 'INV/H2D/CL',
      customerId: 'CUST-H2D',
      tanggal: '2026-10-15', // Tanggal sebelum tanggalKunci
      subtotal: 5000000,
      diskonPersen: 0,
      diskonNominal: 0,
      downPayment: 1000000,
      totalAkhir: 5000000,
      statusApproval: 'Draft',
      statusPesanan: 'Diproses',
    );
    final itemCL = const InvoiceItemEntity(
      id: 'IT-H2D-CL',
      invoiceId: 'INV-H2D-CL',
      no: 1,
      kodeBarang: 'CUP-H2D',
      namaBarang: 'Cup H2D',
      qty: 1000,
      hargaSatuan: 5000,
      subtotal: 5000000,
      totalModalPerPcs: 200,
    );

    await expectLater(
      r.createInvoiceAtomic(
        invoiceTutup,
        [itemCL],
        catatKeCashflow: true,
        rekeningSumber: 'Kas Tunai',
      ),
      throwsA(isA<StateError>()),
      reason: 'DP pada tanggal periode tertutup harus ditolak',
    );
  });
}
