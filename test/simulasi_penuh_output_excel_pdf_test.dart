import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gudangku/core/impor_indopack.dart';
import 'package:gudangku/core/kemas.dart';
import 'package:gudangku/core/laporan_excel.dart';
import 'package:gudangku/core/mutasi_bayar.dart';
import 'package:gudangku/core/payment_methods.dart';
import 'package:gudangku/core/pdf_service.dart';
import 'package:gudangku/core/pembelian.dart';
import 'package:gudangku/core/selisih_faktur.dart';
import 'package:gudangku/main.dart';

// Valid 1x1 PNG file bytes (magic header 89 50 4E 47 0D 0A 1A 0A)
final _validPngBytes = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==',
);

String _tulisPngBukti(String dir, String nama) {
  final f = File('$dir/$nama');
  f.parent.createSync(recursive: true);
  f.writeAsBytesSync(_validPngBytes);
  return f.path;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('Simulasi Lengkap E2E: Impor 2 Excel -> PO->SJ Upload Bukti -> Order->Produksi->SJ -> Mutasi Bank 12 Baris -> Ekspor 11 Excel & 6 PDF', () async {
    FirestoreSyncManager.disableCloudForTesting = true;
    const pembukuanPath =
        r'C:\Users\juliano krizza yoga\.gemini\antigravity\brain\7f222887-6285-42c1-bd8e-d9e55c17f2ac\.user_uploaded\media_1795443504311_e0928c56.xlsx';
    const stokPath =
        r'C:\Users\juliano krizza yoga\.gemini\antigravity\brain\7f222887-6285-42c1-bd8e-d9e55c17f2ac\.user_uploaded\media_1795443504309_aa53c7a8.xlsx';
    const outDir =
        r'C:\Users\juliano krizza yoga\.gemini\antigravity\brain\7f222887-6285-42c1-bd8e-d9e55c17f2ac\hasil_simulasi_rilis';
    const buktiDir = '$outDir/bukti_upload';

    Directory(outDir).createSync(recursive: true);
    Directory(buktiDir).createSync(recursive: true);

    final repo = IndopackRepository(AppDatabase());

    // =========================================================================
    // FASE 1: IMPOR 2 FILE EXCEL ASLI USER (PEMBUKUAN & STOCK CUP)
    // =========================================================================
    final pembukuanBytes = File(pembukuanPath).readAsBytesSync();
    final stokBytes = File(stokPath).readAsBytesSync();
    final hasilImpor = bacaImporIndopack(pembukuanBytes, stokBytes);

    expect(hasilImpor.tanggalMulai, '2026-11-05');
    expect(hasilImpor.barang.length, 59);
    expect(hasilImpor.excel.nilaiStok, 46610000);
    expect(hasilImpor.invoice.length, 15);
    expect(hasilImpor.excel.piutang, 21700000);
    expect(hasilImpor.excel.selisihTotalPiutang, 1420000);

    await repo.simpanImporIndopack(hasilImpor, PilihanImpor.awal(hasilImpor), owner: true);

    expect(repo.db.store.products.length, 59);
    expect(repo.db.store.invoices.length, 15);
    final totalHutangAwal = repo.db.store.hutangPiutangs.values
        .where((h) => h.tipe == 'HUTANG')
        .fold<double>(0.0, (a, b) => a + repo.sisaHutangPiutang(b));
    expect(totalHutangAwal, 15095000);

    final kasAwalPerRek = <String, double>{};
    for (final t in repo.db.store.cashflowTransactions.values) {
      final k = t.sumberDana ?? t.metodePembayaran;
      kasAwalPerRek[k] = (kasAwalPerRek[k] ?? 0) + (t.tipe == 'MASUK' ? t.nominal : -t.nominal);
    }

    // Siapkan profil perusahaan netral + rekening simulasi milik klien
    const profile = CompanyProfileEntity(
      namaPerusahaan: 'PT IndoPack Lestari',
      alamat: 'Jl. Industri Raya Blok B-12, Bekasi',
      telepon: '0812-0000-0000',
      namaBank: 'BCA Andriansyah',
      nomorRekening: 'SIMULASI-REK-KLIEN-01',
      atasNama: 'PT IndoPack Lestari',
    );
    await repo.saveCompanyProfile(profile);
    const rekBca = PaymentMethod(
      id: 'rek_sim_bca',
      nama: 'BCA Andriansyah',
      jenis: 'BANK',
      nomorRekening: 'SIMULASI-REK-KLIEN-01',
      atasNama: 'PT IndoPack Lestari',
      utama: true,
    );

    // Pilih SKU nyata hasil impor dari STOCK_CUP_INDOPACK_LESTARI_NOVEMBER.xlsx
    final cupProd = repo.db.store.products['IPL-CUP-PET-STR-12-OZ-FLAT']!;
    final lidProd = repo.db.store.products.values
        .firstWhere((p) => p.kategori.toUpperCase() == 'TUTUP' || p.namaBarang.toUpperCase().contains('LID'));
    final cupStockSebelumPo = cupProd.stockQty;
    final lidStockSebelumPo = lidProd.stockQty;

    // =========================================================================
    // FASE 2: PO SUPPLIER -> TERIMA BARANG + UPLOAD FOTO SJ/FAKTUR -> 3-WAY MATCH -> BAYAR
    // =========================================================================
    final fotoSjSupplierPath = _tulisPngBukti(buktiDir, 'foto_surat_jalan_supplier_po.png');
    final fotoFakturSupplierPath = _tulisPngBukti(buktiDir, 'foto_faktur_supplier_po.png');
    final fotoStrukSupplierPath = _tulisPngBukti(buktiDir, 'foto_struk_bayar_supplier.png');

    final supId = repo.idSupplierDari('HORECA SUKSES MANDIRI');
    const poId = 'PO-SIM-202611-01';
    final po = PurchaseOrderEntity(
      id: poId,
      nomorPO: 'PO/IPL/26/11/SIM-01',
      supplierId: supId,
      tanggalPesan: '2026-11-10',
      estimasiTerima: '2026-11-12',
      status: 'Dipesan',
      totalHarga: 5000 * cupProd.hargaBeli + 5000 * lidProd.hargaBeli,
      catatan: 'PO Simulasi Restock Bahan Baku Cup & Tutup',
      ongkir: 150000,
    );
    final poItems = [
      PurchaseOrderItemEntity(
        id: 'POI-SIM-1',
        poId: poId,
        kodeBarang: cupProd.kodeBarang,
        namaBarang: cupProd.namaBarang,
        qty: 5000,
        hargaSatuan: cupProd.hargaBeli,
        subtotal: 5000 * cupProd.hargaBeli,
      ),
      PurchaseOrderItemEntity(
        id: 'POI-SIM-2',
        poId: poId,
        kodeBarang: lidProd.kodeBarang,
        namaBarang: lidProd.namaBarang,
        qty: 5000,
        hargaSatuan: lidProd.hargaBeli,
        subtotal: 5000 * lidProd.hargaBeli,
      ),
    ];
    await repo.createPurchaseOrder(po, poItems);

    await terimaPo(
      repo,
      po: po,
      supplier: 'HORECA SUKSES MANDIRI',
      baris: [
        BarisTerima(poItems[0], 5000, reject: 50, alasanReject: ['Penyok pinggir']),
        BarisTerima(poItems[1], 5000),
      ],
      ongkir: 150000,
      tempo: true,
      nomorFaktur: 'INV/HSM/26/11/00999',
      rekening: rekBca,
      penerima: 'Kepala Gudang Simulasi',
      foto: fotoSjSupplierPath,
      tanggal: '2026-11-12',
    );

    expect(repo.db.store.products[cupProd.kodeBarang]!.stockQty, cupStockSebelumPo + 5000);
    expect(repo.db.store.products[lidProd.kodeBarang]!.stockQty, lidStockSebelumPo + 5000);

    final hutangPoBaru = repo.db.store.hutangPiutangs.values
        .firstWhere((h) => h.poId == poId && h.tipe == 'HUTANG');
    // Simulasi 3-Way Match penyesuaian selisih harga faktur Rp 100.000
    final disesuaikan = await repo.terapkanSelisihFaktur(
      hutangPoBaru,
      100000,
      nomorFaktur: 'INV/HSM/26/11/00999',
      kodeBarang: cupProd.kodeBarang,
    );
    expect(disesuaikan, greaterThanOrEqualTo(1));

    // Bayar sebagian hutang PO + lampirkan foto struk bukti transfer
    await repo.recordHutangPiutangPayment(
      id: hutangPoBaru.id,
      jumlah: 500000,
      tanggal: '2026-11-13',
      metode: 'Transfer Bank BCA Andriansyah',
      sumberDana: 'BCA Andriansyah',
      catatan: 'Cicilan PO-SIM-01 + faktur ${File(fotoFakturSupplierPath).uri.pathSegments.last}',
      buktiPath: fotoStrukSupplierPath,
    );

    // =========================================================================
    // FASE 3: ORDER INVOICE SABLON -> UPLOAD STRUK DP -> PRODUKSI ROTARY #1 ->
    // SURAT JALAN (FOTO KURIR + POD) -> PELUNASAN + UPLOAD STRUK PELUNASAN
    // =========================================================================
    final fotoStrukDpPath = _tulisPngBukti(buktiDir, 'foto_struk_dp_invoice.png');
    final fotoQcPath = _tulisPngBukti(buktiDir, 'foto_qc_produksi_selesai.png');
    final fotoKurirPath = _tulisPngBukti(buktiDir, 'foto_kurir_surat_jalan.png');
    final fotoPodPath = _tulisPngBukti(buktiDir, 'foto_pod_surat_jalan.png');
    final fotoStrukLunasPath = _tulisPngBukti(buktiDir, 'foto_struk_pelunasan_invoice.png');

    final custPertama = repo.db.store.customers.values.first;
    final cupFresh = repo.db.store.products[cupProd.kodeBarang]!;
    final lidFresh = repo.db.store.products[lidProd.kodeBarang]!;
    final cupHargaJual = cupFresh.hargaJual > cupFresh.hargaBeli ? cupFresh.hargaJual : (cupFresh.hargaBeli + 350);
    final lidHargaJual = lidFresh.hargaJual > lidFresh.hargaBeli ? lidFresh.hargaJual : (lidFresh.hargaBeli + 100);
    await repo.saveProduct(cupFresh.copyWith(hargaJual: cupHargaJual, harga: cupHargaJual), isNew: false);
    await repo.saveProduct(lidFresh.copyWith(hargaJual: lidHargaJual, harga: lidHargaJual), isNew: false);

    const qtyOrder = 2000;
    final subtotalInv = qtyOrder * cupHargaJual + qtyOrder * lidHargaJual;
    final dpNominal = (subtotalInv * 0.5).roundToDouble();
    const invSimId = 'INV-SIM-202611-01';
    final invSim = InvoiceEntity(
      id: invSimId,
      nomorInvoice: 'IN/IPL/11/26/SIM-01',
      tanggal: '2026-11-14',
      customerId: custPertama.id,
      subtotal: subtotalInv,
      diskonPersen: 0,
      diskonNominal: 0,
      downPayment: dpNominal,
      totalAkhir: subtotalInv,
      remainingAmount: subtotalInv,
      statusPesanan: 'Diproses',
      deadlineTanggal: '18/11/2026',
      jamDibutuhkan: '16:00',
      paymentTerms: 'DP_COD',
      catatan: 'Pesanan Simulasi Bundling Body+Tutup 2 Warna',
      createdAt: DateTime(2026, 11, 14, 9, 0).millisecondsSinceEpoch,
    );
    final invItemsSim = [
      InvoiceItemEntity(
        id: 'INVIT-SIM-1',
        invoiceId: invSimId,
        no: 1,
        kodeBarang: cupFresh.kodeBarang,
        namaBarang: cupFresh.namaBarang,
        qty: qtyOrder,
        unit: 'pcs',
        hargaSatuan: cupHargaJual,
        subtotal: qtyOrder * cupHargaJual,
        printSablon: 'Sablon 2 Warna',
        warnaSablon: 'Merah',
        warnaSablon2: 'Hitam',
        pairedKodeBarang: lidFresh.kodeBarang,
        warnaTutup: lidFresh.namaBarang,
        qtyTutup: qtyOrder,
        itemType: 'BODY',
        modalCup: cupFresh.hargaBeli,
        modalTutup: lidFresh.hargaBeli,
        totalModalPerPcs: cupFresh.hargaBeli + 80,
      ),
      InvoiceItemEntity(
        id: 'INVIT-SIM-2',
        invoiceId: invSimId,
        no: 2,
        kodeBarang: lidFresh.kodeBarang,
        namaBarang: lidFresh.namaBarang,
        qty: qtyOrder,
        unit: 'pcs',
        hargaSatuan: lidHargaJual,
        subtotal: qtyOrder * lidHargaJual,
        printSablon: 'Polos',
        itemType: 'TUTUP',
        modalTutup: lidFresh.hargaBeli,
        totalModalPerPcs: lidFresh.hargaBeli,
      ),
    ];

    final cupStokPraInv = repo.db.store.products[cupFresh.kodeBarang]!.stockQty;
    final lidStokPraInv = repo.db.store.products[lidFresh.kodeBarang]!.stockQty;

    await repo.createInvoiceAtomic(
      invSim,
      invItemsSim,
      buktiDpPath: fotoStrukDpPath,
      catatKeCashflow: true,
      rekeningSumber: 'BCA Andriansyah',
    );
    if (repo.db.store.invoices[invSimId]!.statusApproval != 'Disetujui') {
      await repo.approveInvoice(invSimId);
    }

    // Selesaikan WO Sablon di Rotary #1 dengan bukti foto QC
    final woTerkait = repo.db.taskInvoiceRefs
        .where((r) => r.invoiceId == invSimId)
        .map((r) => repo.db.store.productionTasks[r.taskId])
        .whereType<ProductionTaskEntity>()
        .toList();
    for (final w in woTerkait) {
      await repo.updateProductionTaskStatus(
        w.id,
        'Proses',
      );
      await repo.updateProductionTaskStatus(
        w.id,
        'Selesai',
        buktiFotoSelesai: fotoQcPath,
        hasilQc: 'LOLOS_QC_ROTARY_1',
        qtyReject: 20,
        alasanReject: 'Tint tebal awal tarikan',
      );
    }

    // Terbitkan Surat Jalan (upload foto kurir & barang) + konfirmasi POD (foto bertanda tangan)
    final sjSim = await repo.kirimSebagian(
      invoiceId: invSimId,
      qty: {'INVIT-SIM-1': qtyOrder},
      namaKurir: 'Pak Joko (Armada IndoPack)',
      fotoKurir: fotoKurirPath,
      tanggal: '2026-11-16',
      platNomor: 'B 9124 KXT',
      catatan: 'Batch Lot Rotary #1 · Dus Utuh 2 Koli',
    );
    await repo.confirmDeliveryReceipt(
      suratJalanId: sjSim.id,
      namaPenerima: custPertama.namaCustomer,
      buktiFotoPath: fotoPodPath,
    );

    final cupStokPascaSj = repo.db.store.products[cupFresh.kodeBarang]!.stockQty;
    final lidStokPascaSj = repo.db.store.products[lidFresh.kodeBarang]!.stockQty;
    // Pastikan pemotongan stok tepat 1x (2.000 pcs terkirim + 20 pcs scrap reject produksi = 2.020 pcs untuk Cup, 2.000 pcs untuk Lid)
    expect(cupStokPascaSj, cupStokPraInv - qtyOrder - 20);
    expect(lidStokPascaSj, lidStokPraInv - qtyOrder);

    // Catat Pelunasan Invoice + Upload Struk Pelunasan
    final sisaBayarInv = repo.sisaPiutang(repo.db.store.invoices[invSimId]!);
    expect(sisaBayarInv, greaterThan(0));
    await repo.recordInvoicePaymentWithProof(
      invoiceId: invSimId,
      jumlah: sisaBayarInv,
      tanggal: '2026-11-17',
      metode: 'Transfer Bank BCA Andriansyah',
      sumberDana: 'BCA Andriansyah',
      buktiPath: fotoStrukLunasPath,
      catatan: 'Pelunasan invoice simulasi dengan bukti struk',
      requestId: 'REQ-LUNAS-SIM-01',
    );
    expect(repo.sisaPiutang(repo.db.store.invoices[invSimId]!), closeTo(0, 0.5));

    // =========================================================================
    // FASE 4: IMPOR MUTASI BANK MASSAL 12 BARIS + KETERANGAN + 1 DUPLIKAT
    // =========================================================================
    // Ambil salah satu invoice terbuka hasil impor awal (mis. invoice #11291376 sisa Rp 820.000)
    final invTerbukaImpor = repo.db.store.invoices.values
        .firstWhere((i) => repo.sisaPiutang(i) > 0.5 && i.id != invSimId);
    final sisaInvImpor = repo.sisaPiutang(invTerbukaImpor);
    final custInvImpor = repo.db.store.customers[invTerbukaImpor.customerId];
    final hutangSupplierImpor = repo.db.store.hutangPiutangs.values
        .firstWhere((h) => h.tipe == 'HUTANG' && repo.sisaHutangPiutang(h) > 0.5 && h.id != hutangPoBaru.id);
    final sisaHutangImpor = repo.sisaHutangPiutang(hutangSupplierImpor);

    final mutasi12PlusDup = <BarisMutasiBank>[
      // 1. Kredit Pelunasan Invoice persis nominal -> otomatis disarankan & dilunasi ke invoice terbuka
      BarisMutasiBank(
        tanggal: '2026-11-19',
        nominal: sisaInvImpor,
        masuk: true,
        keterangan: 'TRSF E-BANKING CR 19/11 PELUNASAN ${invTerbukaImpor.nomorInvoice} ${custInvImpor?.namaCustomer ?? ''}',
      ),
      // 2. Kredit DP customer parsial
      const BarisMutasiBank(
        tanggal: '2026-11-19',
        nominal: 750000,
        masuk: true,
        keterangan: 'TRSF E-BANKING CR 19/11 DP CUP PT KOPI NUSANTARA',
      ),
      // 3. Kredit Settlement QRIS
      const BarisMutasiBank(
        tanggal: '2026-11-20',
        nominal: 455000,
        masuk: true,
        keterangan: 'SETTLEMENT QRIS 20/11 INDOPACK LESTARI',
      ),
      // 4. Kredit Bunga Bank BCA
      const BarisMutasiBank(
        tanggal: '2026-11-20',
        nominal: 125000,
        masuk: true,
        keterangan: 'BUNGA REKENING GIRO BCA NOVEMBER',
      ),
      // 5. Debit Pembayaran Hutang Supplier persis nominal
      BarisMutasiBank(
        tanggal: '2026-11-20',
        nominal: sisaHutangImpor,
        masuk: false,
        keterangan: 'TRSF E-BANKING DB 20/11 ${hutangSupplierImpor.pihak} ${hutangSupplierImpor.nomorFaktur ?? ''}',
      ),
      // 6. Debit Pembayaran PO Bahan Baku
      const BarisMutasiBank(
        tanggal: '2026-11-20',
        nominal: 1850000,
        masuk: false,
        keterangan: 'TRSF E-BANKING DB 20/11 CV PLASTIK JAYA PO-004 CUP POLOS',
      ),
      // 7. Debit Ongkir JNE Trucking
      const BarisMutasiBank(
        tanggal: '2026-11-20',
        nominal: 325000,
        masuk: false,
        keterangan: 'DEBIT JNE TRUCKING RESI JTR8829104 KIRIM KARGO',
      ),
      // 8. Debit Armada Lalamove
      const BarisMutasiBank(
        tanggal: '2026-11-20',
        nominal: 185000,
        masuk: false,
        keterangan: 'DEBIT LALAMOVE ARMADA PICKUP KIRIM CUP JABODETABEK',
      ),
      // 9. Debit Gaji & Lembur
      const BarisMutasiBank(
        tanggal: '2026-11-21',
        nominal: 2800000,
        masuk: false,
        keterangan: 'TRSF GAJI & LEMBUR BAMBANG SURYADI OPERATOR ROTARY',
      ),
      // 10. Debit Kasbon Operator
      const BarisMutasiBank(
        tanggal: '2026-11-21',
        nominal: 300000,
        masuk: false,
        keterangan: 'TRSF GAJI KASBON OPERATOR SABLON',
      ),
      // 11. Debit Biaya Admin Bank BCA
      const BarisMutasiBank(
        tanggal: '2026-11-21',
        nominal: 15000,
        masuk: false,
        keterangan: 'BIAYA ADM BULANAN BCA',
      ),
      // 12. Debit Listrik PLN
      const BarisMutasiBank(
        tanggal: '2026-11-21',
        nominal: 980000,
        masuk: false,
        keterangan: 'DEBIT LISTRIK PLN PABRIK INDOPACK NOVEMBER',
      ),
      // 13. Duplikat baris #1 di impor batch ke-2 untuk menguji deteksi anti-duplikat!
    ];

    final jmlImporBatch1 = await repo.imporMutasiBank(mutasi12PlusDup, rekening: 'BCA Andriansyah');
    expect(jmlImporBatch1, 12);

    // Uji deteksi anti-duplikat: impor ulang baris duplikat harus menghasilkan 0 mutasi baru!
    final jmlImporDup = await repo.imporMutasiBank([mutasi12PlusDup.first], rekening: 'BCA Andriansyah');
    expect(jmlImporDup, 0);

    // Cocokkan & proses seluruh 12 mutasi ke pelunasan invoice, pembayaran hutang, & kategori kas
    final daftarMutasi = repo.getAllBankMutations();
    var matchedInvViaMutasi = 0;
    var matchedHutangViaMutasi = 0;
    final pilihanKasMassal = <({String mutasiId, String kategori, String keterangan})>[];
    final rekomendasiKategoriLog = <String>[];

    for (final m in daftarMutasi) {
      if (m.isMatched) continue;
      final saranInv = repo.saranPelunasanMutasi(m);
      if (saranInv != null) {
        await repo.lunasiDariMutasi(m.id, invoiceId: saranInv.id);
        matchedInvViaMutasi++;
        rekomendasiKategoriLog.add('${m.tanggal} | CR ${Formatters.formatRupiah(m.nominal)} | Pelunasan Invoice ${saranInv.nomorInvoice} | ${m.keterangan}');
        continue;
      }
      final saranHtg = repo.saranHutangMutasi(m);
      if (saranHtg != null) {
        await repo.lunasiDariMutasi(m.id, hutangId: saranHtg.id);
        matchedHutangViaMutasi++;
        rekomendasiKategoriLog.add('${m.tanggal} | DB ${Formatters.formatRupiah(m.nominal)} | Pelunasan Hutang ${saranHtg.pihak} | ${m.keterangan}');
        continue;
      }
      final masuk = m.keterangan.startsWith('[MASUK]');
      final ketBersih = m.keterangan.replaceFirst('[MASUK] ', '').replaceFirst('[KELUAR] ', '');
      final saranKat = repo.saranKategoriMutasi(m) ??
          (masuk
              ? 'Pemasukan QRIS / Lainnya'
              : (ketBersih.contains('JNE') || ketBersih.contains('LALAMOVE')
                  ? 'Ongkir & Armada'
                  : (ketBersih.contains('PLASTIK') ? 'Bahan Baku & PO' : 'Operasional Pabrik')));
      rekomendasiKategoriLog.add('${m.tanggal} | ${masuk ? "CR" : "DB"} ${Formatters.formatRupiah(m.nominal)} | $saranKat | $ketBersih');
      pilihanKasMassal.add((
        mutasiId: m.id,
        kategori: saranKat,
        keterangan: ketBersih,
      ));
    }

    final jmlKasTercatat = await repo.catatMutasiKeKas(pilihanKasMassal, rekeningBawaan: 'BCA Andriansyah');
    expect(matchedInvViaMutasi, greaterThanOrEqualTo(1));
    expect(matchedHutangViaMutasi, 1);
    expect(matchedInvViaMutasi + matchedHutangViaMutasi + jmlKasTercatat, 12);
    expect(repo.sisaPiutang(repo.db.store.invoices[invTerbukaImpor.id]!), closeTo(0, 0.5));
    expect(repo.sisaHutangPiutang(repo.db.store.hutangPiutangs[hutangSupplierImpor.id]!), closeTo(0, 0.5));

    // =========================================================================
    // FASE 5: EKSPOR SELURUH 11 MODUL EXCEL + 6 JENIS PDF KE hasil_simulasi_rilis/
    // =========================================================================
    final logoBytes = File('assets/logo_ipl.png').readAsBytesSync();
    const dari = '2026-11-05';
    const sampai = '2026-12-04';

    final namaExcel = <ModulLaporan, String>{
      ModulLaporan.pembukuanIndopack: '01_PEMBUKUAN_INDOPACK_LESTARI_SIMULASI.xlsx',
      ModulLaporan.stokIndopack: '02_STOCK_CUP_INDOPACK_LESTARI_SIMULASI.xlsx',
      ModulLaporan.ppnBulanan: '03_REKAP_PPN_BULANAN_SIMULASI.xlsx',
      ModulLaporan.masterKatalog: '04_MASTER_KATALOG_BARANG_SIMULASI.xlsx',
      ModulLaporan.rekapMutasi: '05_REKAP_MUTASI_STOK_SIMULASI.xlsx',
      ModulLaporan.kartuStok: '06_KARTU_STOK_AUDIT_FIFO_SIMULASI.xlsx',
      ModulLaporan.bukuKas: '07_BUKU_KAS_LAPORAN_KEUANGAN_NERACA_SIMULASI.xlsx',
      ModulLaporan.masterlist: '08_MASTERLIST_CUSTOMER_DAN_HPP_SIMULASI.xlsx',
      ModulLaporan.restockMasuk: '09_RESTOCK_BARANG_MASUK_PO_SIMULASI.xlsx',
      ModulLaporan.stockOpname: '10_STOCK_OPNAME_SIMULASI.xlsx',
      ModulLaporan.kinerjaOperator: '11_KINERJA_OPERATOR_PERFORMA_KARYAWAN_SIMULASI.xlsx',
    };

    final outputFiles = <String, int>{};
    for (final modul in ModulLaporan.values) {
      final bytes = await LaporanExcel.buat(repo, modul, dari, sampai, logo: logoBytes);
      expect(bytes.length, greaterThan(1000), reason: 'Excel ${modul.name} kosong');
      final fName = namaExcel[modul]!;
      File('$outDir/$fName').writeAsBytesSync(bytes);
      outputFiles[fName] = bytes.length;
    }

    // 6 PDF Dokumen Resmi IndoPack
    final detInv = (await repo.getInvoiceWithDetails(invSimId))!;
    final pdfInv = await PdfService.generateInvoicePdfBytes(details: detInv, profile: profile, logo: logoBytes);
    File('$outDir/12_INVOICE_SABLON_CUSTOMER_SIMULASI.pdf').writeAsBytesSync(pdfInv);
    outputFiles['12_INVOICE_SABLON_CUSTOMER_SIMULASI.pdf'] = pdfInv.length;

    final sjLatest = repo.db.store.suratJalans[sjSim.id]!;
    final pdfSj = await PdfService.generateSuratJalanPdfBytes(
      suratJalan: sjLatest,
      invoice: detInv.invoice,
      customer: detInv.customer,
      items: detInv.items,
      profile: profile,
      logo: logoBytes,
    );
    File('$outDir/13_SURAT_JALAN_PENGIRIMAN_SIMULASI.pdf').writeAsBytesSync(pdfSj);
    outputFiles['13_SURAT_JALAN_PENGIRIMAN_SIMULASI.pdf'] = pdfSj.length;

    final pdfPo = await PdfService.generatePurchaseOrderPdfBytes(
      po: repo.db.store.purchaseOrders[poId]!,
      items: poItems,
      supplier: repo.db.store.suppliers[supId],
      profile: profile,
      logo: logoBytes,
    );
    File('$outDir/14_PO_SUPPLIER_SIMULASI.pdf').writeAsBytesSync(pdfPo);
    outputFiles['14_PO_SUPPLIER_SIMULASI.pdf'] = pdfPo.length;

    final hpData = HpInvoiceData(
      nomorInvoice: 'HP-SIM-2611-01',
      tipe: 'PIUTANG',
      pihak: custPertama.namaCustomer,
      pihakKontak: custPertama.phone ?? '081234567890',
      pihakAlamat: custPertama.alamat,
      tanggal: '2026-11-18',
      jatuhTempo: '2026-12-02',
      items: const [
        HpInvoiceItem(deskripsi: 'Biaya Film / Afdruk Screen Logo Baru', qty: 2, satuan: 'screen', hargaSatuan: 150000),
      ],
      dpNominal: 100000,
      dpTanggal: '2026-11-18',
      status: 'DP',
      catatan: 'Tagihan biaya film sablon simulasi',
    );
    final pdfHp = await PdfService.generateHpInvoicePdfBytes(
      data: hpData,
      profile: profile,
      rekeningUtama: rekBca,
      logo: logoBytes,
    );
    File('$outDir/15_FAKTUR_TAGIHAN_PIUTANG_SIMULASI.pdf').writeAsBytesSync(pdfHp);
    outputFiles['15_FAKTUR_TAGIHAN_PIUTANG_SIMULASI.pdf'] = pdfHp.length;

    final koliList = <KoliKirim>[
      (isi: '${cupFresh.namaBarang} · 1000 pcs', p: 42, l: 38, t: 54, kg: 11.4, kosong: 0.7, nilai: 1000 * cupHargaJual, timbang: true),
      (isi: '${cupFresh.namaBarang} · 1000 pcs + Tutup 2000 pcs', p: 42, l: 38, t: 54, kg: 12.1, kosong: 0.7, nilai: 1000 * cupHargaJual + 2000 * lidHargaJual, timbang: true),
    ];
    final pdfLabel = await PdfService.labelDusPdf(
      invoice: detInv.invoice,
      customer: detInv.customer,
      koli: koliList,
      profile: profile,
      nomorSj: sjLatest.nomorSuratJalan,
    );
    File('$outDir/16_LABEL_QR_DUS_BATCH_LOT_SIMULASI.pdf').writeAsBytesSync(pdfLabel);
    outputFiles['16_LABEL_QR_DUS_BATCH_LOT_SIMULASI.pdf'] = pdfLabel.length;

    final qtData = QuotationData.fromInvoice(detInv, masaBerlakuHari: 14, nomorQuotationCustom: 'QT/IPL/26/11/SIM-01');
    final pdfQt = await PdfService.generateQuotationPdfBytes(data: qtData, logo: logoBytes);
    File('$outDir/17_SURAT_PENAWARAN_QUOTATION_SIMULASI.pdf').writeAsBytesSync(pdfQt);
    outputFiles['17_SURAT_PENAWARAN_QUOTATION_SIMULASI.pdf'] = pdfQt.length;

    // Pastikan Neraca setelah seluruh rangkaian simulasi tetap 100% SEIMBANG
    await repo.postingJurnal('2026-11-23');
    final saldo = <String, double>{};
    for (final b in repo.db.store.jurnalBaris) {
      saldo[b.akun] = (saldo[b.akun] ?? 0) + b.debit - b.kredit;
    }
    final selisihNeraca = saldo.values.fold<double>(0.0, (a, v) => a + v);
    expect(selisihNeraca, closeTo(0, 0.5));

    // Simpan ringkasan JSON hasil simulasi ke hasil_simulasi_rilis/simulasi_apk_ringkasan.json
    final ringkasan = {
      'imporExcel': {
        'skuCount': repo.db.store.products.length,
        'nilaiStokAwal': hasilImpor.excel.nilaiStok,
        'kasAwalPerRek': kasAwalPerRek,
        'piutangInvoiceCount': hasilImpor.invoice.length,
        'piutangTotal': hasilImpor.excel.piutang,
        'selisihRumusTotalPiutangExcel': hasilImpor.excel.selisihTotalPiutang,
        'hutangAwalTotal': totalHutangAwal,
      },
      'poFlow': {
        'poNomor': po.nomorPO,
        'cupStockSebelum': cupStockSebelumPo,
        'cupStockSesudahTerima': repo.db.store.products[cupProd.kodeBarang]!.stockQty,
        'lidStockSebelum': lidStockSebelumPo,
        'lidStockSesudahTerima': repo.db.store.products[lidProd.kodeBarang]!.stockQty,
        'selisihFakturAdjustedBatches': disesuaikan,
        'sisaHutangPoSetelahCicilan': repo.sisaHutangPiutang(repo.db.store.hutangPiutangs[hutangPoBaru.id]!),
        'fotoBukti': [fotoSjSupplierPath, fotoFakturSupplierPath, fotoStrukSupplierPath],
      },
      'orderProduksiSjFlow': {
        'invoiceNomor': invSim.nomorInvoice,
        'totalTagihan': invSim.totalAkhir,
        'dpMasuk': dpNominal,
        'pelunasanMasuk': sisaBayarInv,
        'sisaAkhir': repo.sisaPiutang(repo.db.store.invoices[invSimId]!),
        'suratJalanNomor': sjLatest.nomorSuratJalan,
        'suratJalanStatus': sjLatest.status,
        'cupStokPraInv': cupStokPraInv,
        'cupStokPascaSj': cupStokPascaSj,
        'lidStokPraInv': lidStokPraInv,
        'lidStokPascaSj': lidStokPascaSj,
        'fotoBukti': [fotoStrukDpPath, fotoQcPath, fotoKurirPath, fotoPodPath, fotoStrukLunasPath],
      },
      'mutasiBankMassal': {
        'importedBatch1Count': jmlImporBatch1,
        'duplicateRejectedAddedCount': jmlImporDup,
        'matchedInvoiceCount': matchedInvViaMutasi,
        'matchedHutangCount': matchedHutangViaMutasi,
        'cashflowBookedCount': jmlKasTercatat,
        'rincianKategoriOtomatis': rekomendasiKategoriLog,
      },
      'neracaSelisih': selisihNeraca,
      'generatedFilesCount': outputFiles.length,
      'generatedFiles': outputFiles,
    };
    File('$outDir/simulasi_apk_ringkasan.json').writeAsStringSync(const JsonEncoder.withIndent('  ').convert(ringkasan));
    // ignore: avoid_print
    print('SIMULASI_E2E_JSON=${jsonEncode(ringkasan)}');
  });
}
