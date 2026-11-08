// Port of remaining Kotlin unit tests from app/src/test/java/com/gudangku/admin/
// Validates 1:1 behavioral parity with native Kotlin business logic.

import 'dart:math' as math;
import 'package:flutter_test/flutter_test.dart';
import 'package:gudangku/main.dart';

void main() {
  // =========================================================================
  // 1. BusinessLogicAndValidationTest (Port from Kotlin)
  // =========================================================================
  group('BusinessLogicAndValidationTest (Port from Kotlin)', () {
    test('testInvoiceSubtotalAndDiscountCalculation', () {
      const qty1 = 2000;
      const harga1 = 1250.0; // Rp 2.500.000
      const qty2 = 1000;
      const harga2 = 650.0; // Rp 650.000

      const subtotal = (qty1 * harga1) + (qty2 * harga2);
      expect(subtotal, 3150000.0);

      // Diskon 10%
      const diskonPersen = 10.0;
      final diskonNominal = subtotal * (diskonPersen / 100.0);
      final totalAkhir = subtotal - diskonNominal;

      expect(diskonNominal, 315000.0);
      expect(totalAkhir, 2835000.0);

      // Kasus DP masuk
      const dpMasuk = 1000000.0;
      final sisaTagihan = math.max(0.0, totalAkhir - dpMasuk);
      expect(sisaTagihan, 1835000.0);
    });

    test('testInvoiceWrongInputHandling', () {
      const totalTagihan = 2000000.0;

      // 1. Input Salah: DP melebihi total tagihan (misal user ketik 3.000.000)
      const dpBerlebih = 3000000.0;
      final sisaTagihan = math.max(0.0, totalTagihan - dpBerlebih);
      expect(sisaTagihan, 0.0); // Sisa tagihan tidak boleh negatif

      // 2. Input Salah: Qty berupa teks kotor / mengandung simbol non-digit
      const rawInputQty = '10.000 pcs #1';
      final sanitizedQty = int.tryParse(rawInputQty.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;
      expect(sanitizedQty, 100001); // deteksi digit

      const invalidCharsOnly = 'abc-xyz!?';
      final fallbackQty = int.tryParse(invalidCharsOnly.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;
      expect(fallbackQty, 0); // fallback ke 0 aman

      // 3. Input Salah: Diskon melebihi 100%
      const diskonSalah = 150.0;
      final diskonClamped = diskonSalah.clamp(0.0, 100.0);
      expect(diskonClamped, 100.0);
    });

    test('testPelunasanRequiresProofOfPayment', () {
      (bool, String) validatePelunasan(
        String currentStatus,
        String newStatus,
        double remainingBalance,
        String? proofPath,
      ) {
        if (newStatus.toLowerCase() == 'selesai' || newStatus.toLowerCase() == 'lunas') {
          if (remainingBalance > 0.0 && (proofPath == null || proofPath.trim().isEmpty)) {
            return (false, 'Wajib upload bukti transfer pelunasan sebelum menandai status Lunas.');
          }
        }
        return (true, 'Status valid');
      }

      // Skenario 1: Mau lunas tapi bukti transfer belum di-upload dan masih ada sisa
      final result1 = validatePelunasan('Diproses', 'Lunas', 500000.0, null);
      expect(result1.$1, isFalse);
      expect(result1.$2, 'Wajib upload bukti transfer pelunasan sebelum menandai status Lunas.');

      // Skenario 2: Mau lunas dan bukti transfer sudah di-upload
      final result2 = validatePelunasan('Diproses', 'Lunas', 500000.0, 'content://media/proof_123.jpg');
      expect(result2.$1, isTrue);

      // Skenario 3: Sudah lunas saldo 0, update status ke Selesai
      final result3 = validatePelunasan('Diproses', 'Selesai', 0.0, null);
      expect(result3.$1, isTrue);
    });

    test('testDeadlineUrgencyCalculation', () {
      String evaluateDeadlineUrgency(int nowMillis, int targetMillis, bool isDone) {
        if (isDone) return 'SELESAI';
        final diffMinutes = (targetMillis - nowMillis) ~/ (1000 * 60);
        if (diffMinutes < 0) return 'OVERDUE';
        if (diffMinutes < 30) return 'MEPET_KRITIS';
        if (diffMinutes <= 120) return 'MEPET_NORMAL';
        return 'AMAN';
      }

      final now = 1770000000000;
      const min = 60 * 1000;
      expect(evaluateDeadlineUrgency(now, now - 10 * min, false), 'OVERDUE');
      expect(evaluateDeadlineUrgency(now, now + 15 * min, false), 'MEPET_KRITIS');
      expect(evaluateDeadlineUrgency(now, now + 90 * min, false), 'MEPET_NORMAL');
      expect(evaluateDeadlineUrgency(now, now + 300 * min, false), 'AMAN');
      expect(evaluateDeadlineUrgency(now, now - 10 * min, true), 'SELESAI');
    });
  });

  // =========================================================================
  // 2. ComprehensiveScenarioAuditTest (Port from Kotlin)
  // =========================================================================
  group('ComprehensiveScenarioAuditTest (Port from Kotlin)', () {
    test('testSkenario1_SablonSatuWarnaDanDuaWarna', () {
      const item1Warna = InvoiceItemEntity(
        id: 'ITEM-001',
        invoiceId: 'INV-001',
        no: 1,
        kodeBarang: 'CUP-14-OVAL',
        namaBarang: 'Cup 14oz Oval Indopack 7gr',
        qty: 2000,
        hargaSatuan: 450.0,
        subtotal: 900000.0,
        printSablon: 'Ya',
        warnaSablon: 'Hitam',
        warnaSablon2: null,
        warnaTutup: null,
        itemType: 'BODY',
      );

      const item2Warna = InvoiceItemEntity(
        id: 'ITEM-002',
        invoiceId: 'INV-001',
        no: 2,
        kodeBarang: 'CUP-16-OVAL',
        namaBarang: 'Cup 16oz Oval Indopack 8gr',
        qty: 3000,
        hargaSatuan: 500.0,
        subtotal: 1500000.0,
        printSablon: 'Ya',
        warnaSablon: 'Merah',
        warnaSablon2: 'Hitam',
        warnaTutup: 'Black',
        itemType: 'BODY',
      );

      expect(item1Warna.warnaSablon, 'Hitam');
      expect(item1Warna.warnaSablon2, isNull);
      expect(item1Warna.warnaTutup, isNull);

      expect(item2Warna.warnaSablon, 'Merah');
      expect(item2Warna.warnaSablon2, 'Hitam');
      expect(item2Warna.warnaTutup, 'Black');
      expect(item2Warna.warnaSablon != item2Warna.warnaSablon2, isTrue);
    });

    test('testSkenario2_AuditStokCupDanTutup', () {
      var stokCup14oz = 50000;
      var stokTutupBlack = 20000;

      const orderTanpaTutup = InvoiceItemEntity(
        id: 'ITEM-A',
        invoiceId: 'INV-A',
        no: 1,
        kodeBarang: 'CUP-14-OVAL',
        namaBarang: 'Cup 14oz Oval',
        qty: 3000,
        hargaSatuan: 450.0,
        subtotal: 1350000.0,
        printSablon: 'Ya',
        warnaSablon: 'Hitam',
        warnaSablon2: null,
        warnaTutup: '-',
        itemType: 'BODY',
      );

      final isPakeTutupA = orderTanpaTutup.warnaTutup != null &&
          orderTanpaTutup.warnaTutup!.trim().isNotEmpty &&
          orderTanpaTutup.warnaTutup != '-';
      expect(isPakeTutupA, isFalse);
      stokCup14oz -= orderTanpaTutup.qty;
      expect(stokCup14oz, 47000);
      expect(stokTutupBlack, 20000);

      const orderPakeTutup = InvoiceItemEntity(
        id: 'ITEM-B',
        invoiceId: 'INV-B',
        no: 1,
        kodeBarang: 'CUP-14-OVAL',
        namaBarang: 'Cup 14oz Oval',
        qty: 5000,
        hargaSatuan: 450.0,
        subtotal: 2250000.0,
        printSablon: 'Ya',
        warnaSablon: 'Hitam',
        warnaSablon2: null,
        warnaTutup: 'Black',
        itemType: 'BODY',
      );

      final isPakeTutupB = orderPakeTutup.warnaTutup != null &&
          orderPakeTutup.warnaTutup!.trim().isNotEmpty &&
          orderPakeTutup.warnaTutup != '-';
      expect(isPakeTutupB, isTrue);

      stokCup14oz -= orderPakeTutup.qty;
      if (isPakeTutupB) {
        stokTutupBlack -= orderPakeTutup.qty;
      }
      expect(stokCup14oz, 42000);
      expect(stokTutupBlack, 15000);
    });

    test('testSkenario2b_PesanCupDuaRibuTutupSeribuLimaRatus', () {
      var stokCup14oz = 10000;
      var stokTutupBlack = 10000;

      const orderBedaQty = InvoiceItemEntity(
        id: 'ITEM-C',
        invoiceId: 'INV-C',
        no: 1,
        kodeBarang: 'CUP-14-OVAL',
        namaBarang: 'Cup 14oz Oval',
        qty: 2000,
        hargaSatuan: 450.0,
        subtotal: 900000.0,
        printSablon: 'Ya',
        warnaSablon: 'Hitam',
        warnaTutup: 'Black',
        qtyTutup: 1500,
        itemType: 'BODY',
      );

      final isPakeTutup = orderBedaQty.warnaTutup != null &&
          orderBedaQty.warnaTutup!.trim().isNotEmpty &&
          orderBedaQty.warnaTutup != '-';
      expect(isPakeTutup, isTrue);
      expect(orderBedaQty.qty, 2000);
      expect(orderBedaQty.qtyTutup, 1500);

      stokCup14oz -= orderBedaQty.qty;
      final potongTutup = orderBedaQty.qtyTutup > 0 ? orderBedaQty.qtyTutup : orderBedaQty.qty;
      stokTutupBlack -= potongTutup;

      expect(stokCup14oz, 8000);
      expect(stokTutupBlack, 8500);
    });

    test('testSkenario3_AlurDpDanPelunasanPiutang', () {
      const totalInvoice = 5000000.0;
      const downPayment = 2000000.0;

      final sisaTagihanAwal = totalInvoice - downPayment;
      final statusAwal = sisaTagihanAwal <= 0
          ? 'Lunas'
          : (downPayment > 0 ? 'DP' : 'Draft');

      expect(sisaTagihanAwal, 3000000.0);
      expect(statusAwal, 'DP');

      const bayarPelunasan = 3000000.0;
      final sisaTagihanAkhir = math.max(0.0, sisaTagihanAwal - bayarPelunasan);
      final statusAkhir = sisaTagihanAkhir <= 0.0 ? 'Lunas' : 'Belum Lunas';

      expect(sisaTagihanAkhir, 0.0);
      expect(statusAkhir, 'Lunas');

      final mutasiDp = CashflowTransactionEntity(
        id: 'C1',
        tanggal: '2026-10-01',
        nominal: downPayment,
        kategori: 'Penjualan',
        tipe: 'MASUK',
        metodePembayaran: 'Transfer Bank',
        sumberDana: 'BCA',
        keterangan: 'DP Invoice INV-001',
      );

      final mutasiPelunasan = CashflowTransactionEntity(
        id: 'C2',
        tanggal: '2026-10-08',
        nominal: bayarPelunasan,
        kategori: 'Penjualan',
        tipe: 'MASUK',
        metodePembayaran: 'Transfer Bank',
        sumberDana: 'BCA',
        keterangan: 'Pelunasan Invoice INV-001',
      );

      final totalKasDiterima = [mutasiDp, mutasiPelunasan].fold(0.0, (a, b) => a + b.nominal);
      expect(totalKasDiterima, totalInvoice);
    });

    test('testSkenario4_KontinuitasSaldoAwalPerBulan', () {
      const modalAwalPabrik = 10000000.0;

      final riwayatTransaksi = [
        CashflowTransactionEntity(id: 'T1', tanggal: '2026-08-05', nominal: 5000000.0, tipe: 'MASUK', kategori: 'Penjualan'),
        CashflowTransactionEntity(id: 'T2', tanggal: '2026-08-10', nominal: 2000000.0, tipe: 'KELUAR', kategori: 'Beli Bahan'),
        CashflowTransactionEntity(id: 'T3', tanggal: '2026-09-02', nominal: 4000000.0, tipe: 'MASUK', kategori: 'Penjualan'),
        CashflowTransactionEntity(id: 'T4', tanggal: '2026-09-15', nominal: 1000000.0, tipe: 'KELUAR', kategori: 'Listrik'),
        CashflowTransactionEntity(id: 'T5', tanggal: '2026-10-01', nominal: 3000000.0, tipe: 'MASUK', kategori: 'Penjualan'),
      ];

      const startDateOktober = '2026-10-01';
      final priorTxsOktober = riwayatTransaksi.where((t) => t.tanggal.trim().substring(0, 10).compareTo(startDateOktober) < 0).toList();
      final priorMasukOktober = priorTxsOktober.where((t) => t.tipe == 'MASUK').fold(0.0, (a, b) => a + b.nominal);
      final priorKeluarOktober = priorTxsOktober.where((t) => t.tipe == 'KELUAR').fold(0.0, (a, b) => a + b.nominal);
      final saldoAwalOktober = modalAwalPabrik + priorMasukOktober - priorKeluarOktober;

      expect(saldoAwalOktober, 16000000.0);

      final txsOktober = riwayatTransaksi.where((t) {
        final d = t.tanggal.trim().substring(0, 10);
        return d.compareTo('2026-10-01') >= 0 && d.compareTo('2026-10-31') <= 0;
      }).toList();
      expect(txsOktober.length, 1);
      final saldoAkhirOktober = saldoAwalOktober + txsOktober.where((t) => t.tipe == 'MASUK').fold(0.0, (a, b) => a + b.nominal);
      expect(saldoAkhirOktober, 19000000.0);
    });
  });

  // =========================================================================
  // 3. DashboardMetricsCalculationTest (Port from Kotlin)
  // =========================================================================
  group('DashboardMetricsCalculationTest (Port from Kotlin)', () {
    test('testDashboard7MetricsFormulas', () {
      final invoices = [
        const InvoiceEntity(id: 'INV-001', customerId: 'C1', nomorInvoice: '001', tanggal: '2026-10-22', totalAkhir: 2000000.0),
        const InvoiceEntity(id: 'INV-002', customerId: 'C1', nomorInvoice: '002', tanggal: '2026-10-22', totalAkhir: 3500000.0),
        const InvoiceEntity(id: 'INV-003', customerId: 'C1', nomorInvoice: '003', tanggal: '2026-10-22', totalAkhir: 1500000.0),
      ];

      final payments = [
        const PaymentEntity(id: 'P1', invoiceId: 'INV-001', tanggal: '2026-10-22', jumlah: 2000000.0),
        const PaymentEntity(id: 'P2', invoiceId: 'INV-002', tanggal: '2026-10-22', jumlah: 1000000.0),
      ];

      final cashflows = [
        CashflowTransactionEntity(id: 'C1', tipe: 'MASUK', kategori: 'Penjualan', nominal: 2000000.0, invoiceId: 'INV-001', tanggal: '2026-10-22'),
        CashflowTransactionEntity(id: 'C2', tipe: 'MASUK', kategori: 'Penjualan', nominal: 1000000.0, invoiceId: 'INV-002', tanggal: '2026-10-22'),
        CashflowTransactionEntity(id: 'C3', tipe: 'MASUK', kategori: 'Penjualan', nominal: 500000.0, invoiceId: null, tanggal: '2026-10-22'),
        CashflowTransactionEntity(id: 'C4', tipe: 'KELUAR', kategori: 'Beli Bahan', nominal: 800000.0, invoiceId: null, tanggal: '2026-10-22'),
        CashflowTransactionEntity(id: 'C5', tipe: 'KELUAR', kategori: 'Operasional', nominal: 400000.0, invoiceId: null, tanggal: '2026-10-22'),
      ];

      final hutangPiutangs = [
        const HutangPiutangEntity(id: 'H1', tipe: 'PIUTANG', status: 'Belum Lunas', nominal: 600000.0, pihak: 'X', keterangan: '', tanggal: '2026-10-22'),
        const HutangPiutangEntity(id: 'H2', tipe: 'PIUTANG', status: 'Lunas', nominal: 200000.0, pihak: 'X', keterangan: '', tanggal: '2026-10-22'),
        const HutangPiutangEntity(id: 'H3', tipe: 'HUTANG', status: 'Belum Lunas', nominal: 2100000.0, pihak: 'Y', keterangan: '', tanggal: '2026-10-22'),
        const HutangPiutangEntity(id: 'H4', tipe: 'HUTANG', status: 'Lunas', nominal: 1000000.0, pihak: 'Y', keterangan: '', tanggal: '2026-10-22'),
      ];

      final products = [
        const ProductEntity(kodeBarang: 'PP-22-OVAL', namaBarang: 'P1', stockQty: 1000, hargaBeli: 380.0, hargaJual: 500.0),
        const ProductEntity(kodeBarang: 'PET-14-FLAT', namaBarang: 'P2', stockQty: 500, hargaBeli: 420.0, hargaJual: 550.0),
        const ProductEntity(kodeBarang: 'CAP-93-DOME', namaBarang: 'P3', stockQty: 2000, hargaBeli: 70.0, hargaJual: 100.0),
      ];

      final invoiceItems = [
        const InvoiceItemEntity(id: 'IT1', invoiceId: 'INV-001', no: 1, kodeBarang: 'PP-22-OVAL', namaBarang: 'P1', qty: 2000, hargaSatuan: 500.0),
        const InvoiceItemEntity(id: 'IT2', invoiceId: 'INV-002', no: 1, kodeBarang: 'PET-14-FLAT', namaBarang: 'P2', qty: 3500, hargaSatuan: 550.0),
      ];

      // 1. Total Uang Masuk (Invoice)
      final m1 = invoices.fold(0.0, (a, b) => a + b.totalAkhir);
      expect(m1, 7000000.0);

      // 2. Total DP Real Masuk
      final m2 = cashflows.where((c) => c.tipe == 'MASUK' && c.invoiceId != null && c.invoiceId!.isNotEmpty).fold(0.0, (a, b) => a + b.nominal);
      expect(m2, 3000000.0);

      // 3. Total Uang Keluar
      final m3 = cashflows.where((c) => c.tipe == 'KELUAR').fold(0.0, (a, b) => a + b.nominal);
      expect(m3, 1200000.0);

      // 4. Laba Cash Basis
      final m4 = m2 - m3;
      expect(m4, 1800000.0);

      // 5. Total Piutang
      final paymentsByInv = <String, double>{};
      for (final p in payments) {
        paymentsByInv[p.invoiceId] = (paymentsByInv[p.invoiceId] ?? 0.0) + p.jumlah;
      }
      final sisaPiutangInvoice = invoices.fold(0.0, (a, inv) {
        final paid = paymentsByInv[inv.id] ?? 0.0;
        return a + math.max(0.0, inv.totalAkhir - paid);
      });
      final piutangManual = hutangPiutangs.where((h) => h.tipe == 'PIUTANG' && h.status == 'Belum Lunas').fold(0.0, (a, b) => a + b.nominal);
      final m5 = sisaPiutangInvoice + piutangManual;
      expect(m5, 4600000.0);

      // 6. Total Hutang
      final m6 = hutangPiutangs.where((h) => h.tipe == 'HUTANG' && h.status == 'Belum Lunas').fold(0.0, (a, b) => a + b.nominal);
      expect(m6, 2100000.0);

      // 7. Nilai Stok Gudang
      final m7 = products.fold(0.0, (a, b) => a + (b.stockQty * b.hargaBeli));
      expect(m7, 730000.0);

      // 8. Laba Akrual (Margin HPP)
      final prodMap = {for (final p in products) p.kodeBarang: p};
      final m8 = invoiceItems.fold(0.0, (a, item) {
        final hpp = prodMap[item.kodeBarang]?.hargaBeli ?? 0.0;
        return a + ((item.hargaSatuan - hpp) * item.qty);
      });
      expect(m8, (2000 * (500.0 - 380.0)) + (3500 * (550.0 - 420.0)));
    });
  });

  // =========================================================================
  // 4. CashflowFinancialTest (Port from Kotlin)
  // =========================================================================
  group('CashflowFinancialTest (Port from Kotlin)', () {
    test('testCashflowBalanceReconciliation', () {
      const saldoAwal = 10000000.0;
      final transactions = [
        CashflowTransactionEntity(id: '1', nominal: 5000000.0, tipe: 'MASUK', kategori: 'Penjualan', sumberDana: 'BCA', tanggal: '2026-10-22'),
        CashflowTransactionEntity(id: '2', nominal: 3000000.0, tipe: 'MASUK', kategori: 'Penjualan', sumberDana: 'Kas', tanggal: '2026-10-22'),
        CashflowTransactionEntity(id: '3', nominal: 4000000.0, tipe: 'KELUAR', kategori: 'Beli Bahan', sumberDana: 'BCA', tanggal: '2026-10-22'),
        CashflowTransactionEntity(id: '4', nominal: 500000.0, tipe: 'KELUAR', kategori: 'Operasional', sumberDana: 'Kas', tanggal: '2026-10-22'),
      ];

      final totalMasuk = transactions.where((t) => t.tipe == 'MASUK').fold(0.0, (a, b) => a + b.nominal);
      final totalKeluar = transactions.where((t) => t.tipe == 'KELUAR').fold(0.0, (a, b) => a + b.nominal);
      final saldoAkhir = saldoAwal + totalMasuk - totalKeluar;

      expect(totalMasuk, 8000000.0);
      expect(totalKeluar, 4500000.0);
      expect(saldoAkhir, 13500000.0);

      final saldoBca = saldoAwal +
          transactions.where((t) => t.sumberDana == 'BCA' && t.tipe == 'MASUK').fold(0.0, (a, b) => a + b.nominal) -
          transactions.where((t) => t.sumberDana == 'BCA' && t.tipe == 'KELUAR').fold(0.0, (a, b) => a + b.nominal);
      expect(saldoBca, 11000000.0);
    });

    test('testCashBasisVsAccrualProfit', () {
      const totalOmsetAccrual = 20000000.0;
      const totalHppModal = 12000000.0;
      const bebanOperasional = 2000000.0;

      final labaAccrual = totalOmsetAccrual - totalHppModal - bebanOperasional;
      expect(labaAccrual, 6000000.0);

      const totalUangMasukReal = 10000000.0;
      const totalUangKeluarReal = 8000000.0;

      final labaCashBasis = totalUangMasukReal - totalUangKeluarReal;
      expect(labaCashBasis, 2000000.0);

      final sisaPiutang = totalOmsetAccrual - totalUangMasukReal;
      expect(sisaPiutang, 10000000.0);
    });
  });

  // =========================================================================
  // 5. SuratJalanWorkflowTest (Port from Kotlin)
  // =========================================================================
  group('SuratJalanWorkflowTest (Port from Kotlin)', () {
    test('testSuratJalanAutoGenerationNumber', () {
      String formatSjNumber(int month, int year, int seq) {
        final mm = month.toString().padLeft(2, '0');
        final yy = (year % 100).toString().padLeft(2, '0');
        final s = seq.toString().padLeft(5, '0');
        return 'OUT/IPL/$mm/$yy/$s';
      }

      expect(formatSjNumber(10, 2026, 1), 'OUT/IPL/10/26/00001');
      expect(formatSjNumber(10, 2026, 99), 'OUT/IPL/10/26/00099');
    });

    test('testSuratJalanDeliveryReceiptWorkflow', () {
      var sj = const SuratJalanEntity(
        id: 'SJ-001',
        invoiceId: 'INV-001',
        nomorSuratJalan: 'OUT/IPL/10/26/00001',
        tanggal: '2026-10-22',
        namaKurir: 'Budi (Plat B 1234 CD)',
        catatan: 'TERKIRIM',
      );

      expect(sj.catatan, 'TERKIRIM');
      expect(sj.namaPenerima, isNull);

      (bool, SuratJalanEntity) confirmReceipt(
        SuratJalanEntity suratJalan,
        String namaPenerima,
        String? fotoPath,
        int timestamp,
      ) {
        if (namaPenerima.trim().isEmpty) return (false, suratJalan);
        final updated = suratJalan.copyWith(
          catatan: 'DITERIMA',
          namaPenerima: namaPenerima.trim(),
          buktiFotoPath: fotoPath,
          diterimaTanggal: timestamp,
        );
        return (true, updated);
      }

      final (failed, _) = confirmReceipt(sj, '', null, DateTime.now().millisecondsSinceEpoch);
      expect(failed, isFalse);

      final now = DateTime.now().millisecondsSinceEpoch;
      final (success, updatedSj) = confirmReceipt(sj, 'Pak Hendra (Manager Store)', 'content://media/foto_ttd.jpg', now);
      expect(success, isTrue);
      expect(updatedSj.catatan, 'DITERIMA');
      expect(updatedSj.namaPenerima, 'Pak Hendra (Manager Store)');
      expect(updatedSj.buktiFotoPath, 'content://media/foto_ttd.jpg');
      expect(updatedSj.diterimaTanggal, now);
    });
  });

  // =========================================================================
  // 6. MakeToOrderDeficitTest (Port from Kotlin)
  // =========================================================================
  group('MakeToOrderDeficitTest (Port from Kotlin)', () {
    (bool, int) checkDeficit(int currentStock, int orderedQty) {
      if (currentStock < orderedQty) {
        final defisit = orderedQty - math.max(0, currentStock);
        return (true, defisit.toInt());
      } else {
        return (false, 0);
      }
    }

    test('testMakeToOrderDeficitTrigger', () {
      final res1 = checkDeficit(10000, 2000);
      expect(res1.$1, isFalse);
      expect(res1.$2, 0);

      final res2 = checkDeficit(5000, 5000);
      expect(res2.$1, isFalse);
      expect(res2.$2, 0);

      final res3 = checkDeficit(500, 2000);
      expect(res3.$1, isTrue);
      expect(res3.$2, 1500);

      final res4 = checkDeficit(-1000, 3000);
      expect(res4.$1, isTrue);
      expect(res4.$2, 3000);
    });

    test('testProductionTaskUrgencyPriority', () {
      String calculateUrgency(int deadlineMillis, int currentMillis) {
        final hoursRemaining = (deadlineMillis - currentMillis) / (1000 * 3600);
        if (hoursRemaining < 0) return 'Kritis - Overdue';
        if (hoursRemaining <= 12) return 'Mendesak (<= 12 Jam)';
        if (hoursRemaining <= 24) return 'Prioritas (Hari Ini)';
        return 'Standar';
      }

      final now = 1770000000000;
      const hour = 3600 * 1000;

      expect(calculateUrgency(now - (2 * hour), now), 'Kritis - Overdue');
      expect(calculateUrgency(now + (6 * hour), now), 'Mendesak (<= 12 Jam)');
      expect(calculateUrgency(now + (18 * hour), now), 'Prioritas (Hari Ini)');
      expect(calculateUrgency(now + (48 * hour), now), 'Standar');
    });
  });

  // =========================================================================
  // 7. PaymentTermsAndCreditLockTest (Port from Kotlin)
  // =========================================================================
  group('PaymentTermsAndCreditLockTest (Port from Kotlin)', () {
    int calculateDueDate(int receivedDateMillis, String paymentTerms) {
      final daysToAdd = switch (paymentTerms) {
        'TEMPO_7' => 7,
        'TEMPO_14' => 14,
        'TEMPO_30' => 30,
        _ => 0,
      };
      if (daysToAdd > 0) {
        return DateTime.fromMillisecondsSinceEpoch(receivedDateMillis)
            .add(Duration(days: daysToAdd))
            .millisecondsSinceEpoch;
      } else {
        return receivedDateMillis;
      }
    }

    test('testPaymentTermsDueDateCalculation', () {
      final received = DateTime(2026, 10, 22).millisecondsSinceEpoch;
      expect(calculateDueDate(received, 'CASH'), received);
      expect(calculateDueDate(received, 'DP_COD'), received);

      final dt7 = DateTime(2026, 10, 22).add(const Duration(days: 7)).millisecondsSinceEpoch;
      expect(calculateDueDate(received, 'TEMPO_7'), dt7);

      final dt14 = DateTime(2026, 10, 22).add(const Duration(days: 14)).millisecondsSinceEpoch;
      expect(calculateDueDate(received, 'TEMPO_14'), dt14);

      final dt30 = DateTime(2026, 10, 22).add(const Duration(days: 30)).millisecondsSinceEpoch;
      expect(calculateDueDate(received, 'TEMPO_30'), dt30);
    });

    test('testRemainingAmountCalculation', () {
      const grandTotal = 5000000.0;

      // 1. CASH Full Payment
      const dpCash = 5000000.0;
      final sisaCash = math.max(0.0, grandTotal - dpCash);
      expect(sisaCash, 0.0);

      // 2. DP_COD
      const dpCod = 2000000.0;
      final sisaCod = math.max(0.0, grandTotal - dpCod);
      expect(sisaCod, 3000000.0);

      // 3. Pelunasan COD saat terima barang
      const codBayarKurir = 3000000.0;
      final sisaAkhirCod = math.max(0.0, sisaCod - codBayarKurir);
      expect(sisaAkhirCod, 0.0);
    });

    test('testCreditLockLogic', () {
      final now = DateTime.now().millisecondsSinceEpoch;
      const oneDayMillis = 86400000;

      final overdueInv = InvoiceEntity(
        id: 'INV-01',
        customerId: 'C1',
        nomorInvoice: '001',
        tanggal: '2026-10-10',
        remainingAmount: 1500000.0,
        dueDate: now - (3 * oneDayMillis),
      );

      final hasOverdue = [overdueInv].any((it) =>
          it.remainingAmount > 0.0 && it.dueDate != null && it.dueDate! < now);
      expect(hasOverdue, isTrue);

      final paidInv = overdueInv.copyWith(remainingAmount: 0.0);
      final hasOverdueAfterPay = [paidInv].any((it) =>
          it.remainingAmount > 0.0 && it.dueDate != null && it.dueDate! < now);
      expect(hasOverdueAfterPay, isFalse);
    });
  });

  // =========================================================================
  // 8. FifoAndBomComprehensiveTest (Port from Kotlin)
  // =========================================================================
  group('FifoAndBomComprehensiveTest (Port from Kotlin)', () {
    test('testFifoAllocationSequentialFromOldest', () {
      const b1 = StockBatchEntity(id: 'B1', kodeBarang: 'CUP', tanggalMasuk: 1000, hargaBeliPabrik: 300.0, qtyMasuk: 1000, qtyTersisa: 1000);
      const b2 = StockBatchEntity(id: 'B2', kodeBarang: 'CUP', tanggalMasuk: 2000, hargaBeliPabrik: 350.0, qtyMasuk: 2000, qtyTersisa: 2000);
      const b3 = StockBatchEntity(id: 'B3', kodeBarang: 'CUP', tanggalMasuk: 3000, hargaBeliPabrik: 400.0, qtyMasuk: 1000, qtyTersisa: 1000);

      final batchList = [b2, b3, b1]..sort((a, b) => a.tanggalMasuk.compareTo(b.tanggalMasuk));

      var remaining = 1500;
      var totalCost = 0.0;
      var consumed = 0;
      final updated = <StockBatchEntity>[];

      for (final b in batchList) {
        if (remaining <= 0) {
          updated.add(b);
          continue;
        }
        final take = math.min(b.qtyTersisa, remaining);
        final remB = b.qtyTersisa - take;
        totalCost += take * b.hargaBeliPabrik;
        consumed += take;
        remaining -= take;
        updated.add(b.copyWith(qtyTersisa: remB));
      }

      final avgHpp = consumed > 0 ? totalCost / consumed : 0.0;
      expect(remaining, 0);
      expect(updated.firstWhere((b) => b.id == 'B1').qtyTersisa, 0);
      expect(updated.firstWhere((b) => b.id == 'B2').qtyTersisa, 1500);
      expect(updated.firstWhere((b) => b.id == 'B3').qtyTersisa, 1000);
      expect(avgHpp, closeTo(475000.0 / 1500.0, 0.01));
    });

    test('testBomRecipeHppCalculation', () {
      const modalCup = 240.0;
      const modalTutup = 75.0;
      const modalSablon = 100.0;
      const feeMarketing = 20.0;
      const ongkirEst = 25.0;
      const diskon = 10.0;

      // Aturan owner: diskon ke customer menambah modal (sama dengan Excel Master List).
      const totalHpp = modalCup + modalTutup + modalSablon + feeMarketing + ongkirEst + diskon;
      expect(totalHpp, 470.0);

      const hargaJual = 650.0;
      const labaKotorPerPcs = hargaJual - totalHpp;
      final marginPersen = (labaKotorPerPcs / hargaJual) * 100.0;

      expect(labaKotorPerPcs, 180.0);
      expect(marginPersen, closeTo(27.692, 0.01));
    });

    test('testStockMovementsMath', () {
      var currentStock = 5000;
      currentStock += 2000;
      expect(currentStock, 7000);
      currentStock -= 3000;
      expect(currentStock, 4000);
    });
  });

  // =========================================================================
  // 9. SablonColorOptionTest (Port from Kotlin)
  // =========================================================================
  group('SablonColorOptionTest (Port from Kotlin)', () {
    const awal = [
      StitchOption(nama: 'Hitam', hexColor: '#000000'),
      StitchOption(nama: 'Biru', hexColor: '#1D4ED8', isActive: false),
    ];

    test('newColorIsAppendedActive', () {
      final hasil = StitchDesignTokens.withColorList(awal, '  Biru Navy ', '#1D4ED8');
      expect(hasil.length, 3);
      expect(hasil.last.nama, 'Biru Navy');
      expect(hasil.last.isActive, isTrue);
      expect(hasil.last.hexColor, '#1D4ED8');
    });

    test('existingNameIsReactivatedNotDuplicated', () {
      final hasil = StitchDesignTokens.withColorList(awal, 'biru', '#FFFFFF');
      expect(hasil.length, 2);
      expect(hasil[1].isActive, isTrue);
      expect(hasil[1].hexColor, '#1D4ED8'); // warna lama tetap
    });
  });
}
