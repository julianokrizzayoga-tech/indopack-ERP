package com.gudangku.admin

import android.app.Application
import androidx.room.Room
import androidx.test.core.app.ApplicationProvider
import com.gudangku.admin.data.local.AppDatabase
import com.gudangku.admin.data.local.entities.*
import com.gudangku.admin.data.repository.IndopackRepository
import com.gudangku.admin.data.repository.urutanTerbesar
import com.gudangku.admin.data.repository.Akun
import com.gudangku.admin.data.repository.jurnalDua
import com.gudangku.admin.data.repository.rencanaPosting
import com.gudangku.admin.data.repository.gabungTutupKeCup
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.runBlocking
import org.junit.After
import org.junit.Assert.*
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

/**
 * Menguji IndopackRepository ASLI terhadap Room in-memory (bukan salinan logika).
 * Firestore tidak tersedia di JVM; semua panggilan sync di repo sudah dibungkus try/catch.
 */
@RunWith(RobolectricTestRunner::class)
@Config(application = Application::class, sdk = [34])
class RepositoryIntegrationTest {

    private lateinit var db: AppDatabase
    private lateinit var repo: IndopackRepository

    @Before
    fun setUp() {
        db = Room.inMemoryDatabaseBuilder(ApplicationProvider.getApplicationContext(), AppDatabase::class.java)
            .allowMainThreadQueries()
            .build()
        repo = IndopackRepository(db)
        runBlocking {
            // C1 diizinkan produksi tanpa DP supaya skenario produksi lama tetap teruji; alur tunggu DP diuji terpisah
            db.customerDao().insertCustomer(CustomerEntity(id = "C1", namaCustomer = "Toko A", bolehTanpaDp = true))
            db.productDao().insertProduct(ProductEntity(kodeBarang = "CUP", namaBarang = "Cup 16oz", stockQty = 5000, hargaBeli = 100.0))
            db.productDao().insertProduct(ProductEntity(kodeBarang = "LID-BENING", namaBarang = "Tutup Bening", kategori = "TUTUP", warna = "BENING", stockQty = 5000, hargaBeli = 50.0))
        }
    }

    @After
    fun tearDown() = db.close()

    private fun invoice(id: String, total: Double = 1_000_000.0, dp: Double = 0.0, diskon: Double = 0.0, terms: String = "TEMPO_7") = InvoiceEntity(
        id = id, nomorInvoice = "INV/TEST/$id", tanggal = "01/10/2026", customerId = "C1",
        subtotal = total, totalAkhir = total, downPayment = dp, diskonPersen = diskon, paymentTerms = terms
    )

    private fun item(invId: String, qty: Int, kode: String = "CUP", warnaTutup: String? = null, qtyTutup: Int = 0) = InvoiceItemEntity(
        id = "$invId-$kode", invoiceId = invId, no = 1, kodeBarang = kode, namaBarang = kode,
        qty = qty, hargaSatuan = 1000.0, subtotal = qty * 1000.0, warnaTutup = warnaTutup, qtyTutup = qtyTutup
    )

    private suspend fun stock(kode: String) = db.productDao().getProductByKode(kode)!!.stockQty

    /** Odoo: stok keluar & penjualan diakui saat surat jalan berangkat (kurir diisi), diproses mesin. */
    private suspend fun kirim(id: String, tanggal: String = "2026-10-01") {
        val sj = db.suratJalanDao().getSuratJalanByInvoiceId(id)
            ?: SuratJalanEntity(id = "SJ-$id", nomorSuratJalan = "SJ/$id", invoiceId = id, tanggal = tanggal).also { repo.createSuratJalan(it) }
        repo.updateSuratJalanKurir(sj.id, "Kurir Test")
        repo.keluarkanStokTerkirim(tanggal)
    }

    @Test
    fun updatingProductKeepsItsStockHistory() = runBlocking {
        repo.recordManualStockMovement("CUP", 1000, "MASUK", "PO-1")
        assertEquals(1, db.stockMovementDao().getMovementsByProduct("CUP").let { it.first() }.size)

        // Sama seperti listener Firestore / edit produk: upsert produk yang sudah ada
        db.productDao().insertProduct(db.productDao().getProductByKode("CUP")!!.copy(namaBarang = "Cup 16oz baru"))

        assertEquals(1, db.stockMovementDao().getMovementsByProduct("CUP").first().size)
        assertEquals(1, db.stockBatchDao().getAvailableBatchesFifo("CUP").size)
    }

    @Test
    fun updatingInvoiceKeepsItemsPaymentsAndSuratJalan() = runBlocking {
        repo.createInvoiceAtomic(invoice("I1", dp = 100_000.0), listOf(item("I1", 1000)), buktiDpPath = "bukti.jpg", catatKeCashflow = true)
        db.invoiceDao().insertInvoice(db.invoiceDao().getInvoiceById("I1")!!.copy(catatan = "edit dari device lain"))

        assertEquals(1, db.invoiceItemDao().getItemsForInvoice("I1").size)
        assertEquals(1, db.paymentDao().getPaymentsForInvoice("I1").size)
        assertNotNull(db.suratJalanDao().getSuratJalanByInvoiceId("I1"))
    }

    @Test
    fun sufficientStockIsNotFlaggedAsDeficit() = runBlocking {
        // Stok 5000, pesan 3000 -> cukup, tidak boleh Urgent/MTO
        repo.createInvoiceAtomic(invoice("I1"), listOf(item("I1", 3000)))
        kirim("I1")
        val task = db.productionTaskDao().getActiveTasks().single()
        assertFalse(task.isAutoMTO)
        assertEquals(2000, stock("CUP"))
    }

    @Test
    fun pairedLidLineDeductsStockButIsNotAProductionTask() = runBlocking {
        // Kartu barang baru: tutup jadi baris sendiri, body menunjuk ke kodenya
        val body = item("I1", 1000).copy(pairedKodeBarang = "LID-BENING")
        val lid = item("I1", 1000, kode = "LID-BENING").copy(no = 2, itemType = "TUTUP")
        repo.createInvoiceAtomic(invoice("I1"), listOf(body, lid))
        kirim("I1")

        assertEquals("CUP", db.productionTaskDao().getActiveTasks().single().kodeBarang)
        assertEquals(4000, stock("CUP"))
        assertEquals(4000, stock("LID-BENING"))
    }

    @Test
    fun lowMarginWaitsForOwnerThenStoresActualFifoCost() = runBlocking {
        // Batch lama Rp 100, batch baru Rp 150 (harga naik)
        db.stockBatchDao().insertBatch(StockBatchEntity(id = "B1", kodeBarang = "CUP", noPoPabrik = "PO-1", tanggalMasuk = 1, qtyMasuk = 1000, qtyTersisa = 1000, hargaBeliPabrik = 100.0))
        db.stockBatchDao().insertBatch(StockBatchEntity(id = "B2", kodeBarang = "CUP", noPoPabrik = "PO-2", tanggalMasuk = 2, qtyMasuk = 4000, qtyTersisa = 4000, hargaBeliPabrik = 150.0))

        // Jual Rp 105, modal (harga beli terakhir) Rp 100 -> margin 4,8% < 10%
        val murah = item("I1", 2000).copy(hargaSatuan = 105.0, subtotal = 2000 * 105.0)
        repo.createInvoiceAtomic(invoice("I1", total = murah.subtotal), listOf(murah))
        assertEquals("Menunggu Persetujuan", db.invoiceDao().getInvoiceById("I1")!!.statusApproval)
        assertEquals(5000, stock("CUP")) // stok belum dipotong sebelum ACC

        repo.approveInvoice("I1")
        kirim("I1")
        val saved = db.invoiceItemDao().getItemsForInvoice("I1").single()
        assertEquals(3000, stock("CUP"))
        assertEquals(100.0, saved.totalModalPerPcs, 0.001) // estimasi saat jual
        assertEquals(125.0, saved.hppFifoPerPcs, 0.001)    // aktual FIFO: 1000 x 100 + 1000 x 150
        assertEquals(125.0, saved.modalAktualPerPcs(), 0.001)
    }

    @Test
    fun healthyMarginIsApprovedImmediately() = runBlocking {
        repo.createInvoiceAtomic(invoice("I1"), listOf(item("I1", 1000))) // jual 1000, modal 100
        assertEquals("Disetujui", db.invoiceDao().getInvoiceById("I1")!!.statusApproval)
    }

    @Test
    fun transferWithoutProofIsRejectedButCashIsNot() = runBlocking {
        repo.createInvoiceAtomic(invoice("I1"), listOf(item("I1", 1000)))
        assertThrows(IllegalArgumentException::class.java) {
            runBlocking { repo.recordPayment("I1", 100_000.0, "05/10/2026", "Transfer Bank BCA", null) }
        }
        repo.recordPayment("I1", 100_000.0, "05/10/2026", "Kas Tunai", null)
        assertEquals(1, db.paymentDao().getPaymentsForInvoice("I1").size)
    }

    @Test
    fun invoiceAcceptsAtMostThreePaymentsAndTheThirdMustSettle() = runBlocking {
        repo.createInvoiceAtomic(invoice("I1"), listOf(item("I1", 1000))) // total 1.000.000
        repo.recordPayment("I1", 300_000.0, "05/10/2026", "Kas Tunai", "DP")
        repo.recordPayment("I1", 300_000.0, "06/10/2026", "Kas Tunai", "Cicilan")
        assertThrows(IllegalStateException::class.java) {
            runBlocking { repo.recordPayment("I1", 100_000.0, "07/10/2026", "Kas Tunai", null) } // sisa 400.000
        }
        repo.recordPayment("I1", 400_000.0, "07/10/2026", "Kas Tunai", "Pelunasan")
        assertEquals(0.0, db.invoiceDao().getInvoiceById("I1")!!.remainingAmount, 0.01)
    }

    @Test
    fun cancelAfterSablonScrapsPrintedCupsAndCountsTheLoss() = runBlocking {
        repo.createInvoiceAtomic(invoice("I1"), listOf(item("I1", 1000))) // modal Rp 100 (harga beli)
        kirim("I1")
        assertEquals(4000, stock("CUP"))

        repo.cancelInvoice("I1", qtyDisablon = mapOf("CUP" to 300))

        assertEquals(4700, stock("CUP")) // hanya 700 yang belum disablon kembali
        val scrap = db.stockMovementDao().getMovementsByInvoice("I1").single { it.tipe == "SCRAP" }
        assertEquals(300, scrap.qty)
        assertEquals(100.0, scrap.hargaSatuan, 0.001)
        // Invoice batal tidak dihitung; kerugian scrap 300 x 100 mengurangi laba
        assertEquals(-30_000.0, repo.getDashboardMetrics().totalProfitAccrual, 0.01)
    }

    @Test
    fun rejectOnCompletingTaskCutsStockOnceAndCountsTheLoss() = runBlocking {
        repo.createInvoiceAtomic(invoice("I1"), listOf(item("I1", 1000)))
        kirim("I1")
        val task = db.productionTaskDao().getActiveTasks().single()

        repo.updateProductionTaskStatus(task.id, "Selesai", qtyReject = 50)
        repo.updateProductionTaskStatus(task.id, "Selesai", qtyReject = 50) // simpan ulang tidak memotong lagi

        assertEquals(3950, stock("CUP"))
        val reject = db.stockMovementDao().getMovementsByProduct("CUP").first().single { it.tipe == "REJECT" }
        assertEquals(50, reject.qty)
        // laba: 1000 x (1000 - 100) - 50 x 100 (FIFO fallback harga beli)
        assertEquals(895_000.0, repo.getDashboardMetrics().totalProfitAccrual, 0.01)
    }

    @Test
    fun lastPurchasePricePerItemShowsPreviousPriceForTrend() {
        fun po(id: String, tgl: String) = PurchaseOrderEntity(id = id, nomorPO = id, supplierId = "S1", tanggalPesan = tgl)
        fun itm(po: String, kode: String, harga: Double) = PurchaseOrderItemEntity(id = "$po-$kode", poId = po, kodeBarang = kode, namaBarang = kode, qty = 1000, hargaSatuan = harga)
        val hasil = com.gudangku.admin.data.repository.hargaTerakhirPerBarang(
            listOf( // terbaru dulu
                po("PO3", "2026-10-10") to listOf(itm("PO3", "CUP", 120.0)),
                po("PO2", "2026-09-10") to listOf(itm("PO2", "CUP", 100.0), itm("PO2", "LID", 50.0)),
                po("PO1", "2026-08-10") to listOf(itm("PO1", "CUP", 90.0))
            )
        )
        val cup = hasil.single { it.kodeBarang == "CUP" }
        assertEquals(120.0, cup.hargaTerakhir, 0.0)
        assertEquals(100.0, cup.hargaSebelumnya!!, 0.0)
        assertEquals("2026-10-10", cup.tanggal)
        assertNull(hasil.single { it.kodeBarang == "LID" }.hargaSebelumnya)
    }

    @Test
    fun extraDeliveryAddressIsSavedOnceAndUsedByTheOrder() = runBlocking {
        db.customerDao().insertCustomer(CustomerEntity(id = "C2", namaCustomer = "Toko B", alamat = "Jl. Utama 1"))
        repo.addCustomerAddress("C2", "  Gudang Cabang, Jl. Dua 2 ")
        repo.addCustomerAddress("C2", "Gudang Cabang, Jl. Dua 2") // duplikat diabaikan
        repo.addCustomerAddress("C2", "Jl. Utama 1") // sama dengan alamat utama
        val cust = db.customerDao().getCustomerById("C2")!!
        assertEquals(listOf("Jl. Utama 1", "Gudang Cabang, Jl. Dua 2"), cust.semuaAlamat())

        val inv = invoice("I1").copy(customerId = "C2", alamatKirim = "Gudang Cabang, Jl. Dua 2")
        assertEquals("Gudang Cabang, Jl. Dua 2", inv.alamatTujuan(cust))
        assertEquals("Jl. Utama 1", inv.copy(alamatKirim = null).alamatTujuan(cust))
    }

    @Test
    fun belowMoqNeedsOwnerApprovalButLidWithoutMoqDoesNot() = runBlocking {
        db.productDao().insertProduct(db.productDao().getProductByKode("LID-BENING")!!.copy(moq = 0))

        // Cup 1000 (MOQ 1000) + tutup 500 (tanpa MOQ) -> langsung disetujui
        val body = item("I1", 1000).copy(pairedKodeBarang = "LID-BENING")
        val lid = item("I1", 500, kode = "LID-BENING").copy(no = 2, itemType = "TUTUP")
        repo.createInvoiceAtomic(invoice("I1", total = 1_500_000.0), listOf(body, lid))
        assertEquals("Disetujui", db.invoiceDao().getInvoiceById("I1")!!.statusApproval)

        // Cup 500 < MOQ 1000 -> tidak ditolak, tapi menunggu ACC Owner dan alasannya jelas
        repo.createInvoiceAtomic(invoice("I2", total = 500_000.0), listOf(item("I2", 500)))
        assertEquals("Menunggu Persetujuan", db.invoiceDao().getInvoiceById("I2")!!.statusApproval)
        assertTrue(repo.alasanPerluApproval("I2").single().contains("MOQ 1.000"))
    }

    @Test
    fun productionWaitsForDpUnlessOwnerAllowsTheCustomer() = runBlocking {
        db.customerDao().insertCustomer(CustomerEntity(id = "C3", namaCustomer = "Toko Baru"))
        repo.createInvoiceAtomic(invoice("I1").copy(customerId = "C3"), listOf(item("I1", 1000)))
        assertEquals(5000, stock("CUP")) // Odoo: konfirmasi hanya memesan stok
        assertEquals(1000, repo.stokDipesan()["CUP"])
        assertTrue(db.productionTaskDao().getActiveTasks().isEmpty()) // produksi menunggu DP

        repo.recordPayment("I1", 500_000.0, "05/10/2026", "Kas Tunai", "DP")
        assertEquals(1, db.productionTaskDao().getActiveTasks().size) // DP masuk -> antre produksi
        repo.recordPayment("I1", 500_000.0, "06/10/2026", "Kas Tunai", "Pelunasan")
        assertEquals(1, db.productionTaskDao().getActiveTasks().size) // tidak dobel

        // Izin Owner: pesanan customer ini yang masih menunggu langsung masuk antrean
        repo.createInvoiceAtomic(invoice("I2").copy(customerId = "C3"), listOf(item("I2", 1000)))
        assertEquals(1, db.productionTaskDao().getActiveTasks().size)
        repo.setBolehTanpaDp("C3", true)
        assertEquals(2, db.productionTaskDao().getActiveTasks().size)
    }

    @Test
    fun supplierCompareRanksBySameTypeLandedCost() = runBlocking {
        // Jenis sama (PP, 16oz, Flat, BENING, BODY), beda vendor/kode
        val cupA = db.productDao().getProductByKode("CUP")!!
        db.productDao().insertProduct(cupA.copy(kodeBarang = "CUP-B", namaBarang = "Cup 16oz Pabrik B", merk = "Pabrik B"))
        db.supplierDao().insertSupplier(SupplierEntity(id = "SA", nama = "Pabrik A"))
        db.supplierDao().insertSupplier(SupplierEntity(id = "SB", nama = "Pabrik B"))
        // A: Rp 900 + ongkir 100.000 / 5.000 pcs = Rp 920 ; B: Rp 880 + ongkir 300.000 / 5.000 = Rp 940
        db.purchaseOrderDao().insertPO(PurchaseOrderEntity(id = "PA", nomorPO = "PO-A", supplierId = "SA", tanggalPesan = "2026-10-01", status = "Diterima", ongkir = 100_000.0))
        db.purchaseOrderDao().insertPOItems(listOf(PurchaseOrderItemEntity(id = "PA1", poId = "PA", kodeBarang = "CUP", namaBarang = "Cup 16oz", qty = 5000, hargaSatuan = 900.0)))
        db.purchaseOrderDao().insertPO(PurchaseOrderEntity(id = "PB", nomorPO = "PO-B", supplierId = "SB", tanggalPesan = "2026-10-02", status = "Diterima", ongkir = 300_000.0))
        db.purchaseOrderDao().insertPOItems(listOf(PurchaseOrderItemEntity(id = "PB1", poId = "PB", kodeBarang = "CUP-B", namaBarang = "Cup 16oz Pabrik B", qty = 5000, hargaSatuan = 880.0)))

        val banding = repo.bandingHargaSupplier("CUP-B")
        assertEquals(listOf("Pabrik A", "Pabrik B"), banding.map { it.supplier })
        assertEquals(920.0, banding.first().hargaSampaiGudang, 0.001)
        assertEquals(940.0, banding.last().hargaSampaiGudang, 0.001)
        assertTrue(repo.bandingHargaSupplier("LID-BENING").none { it.kodeBarang.startsWith("CUP") }) // tutup bukan jenis yang sama

        // PO dari dialog Buat PO menyimpan NAMA supplier di supplierId: tetap muncul di Detail Vendor
        db.purchaseOrderDao().insertPO(PurchaseOrderEntity(id = "PA2", nomorPO = "PO-A2", supplierId = "Pabrik A", tanggalPesan = "2026-10-05"))
        assertEquals(2, repo.getVendorSummary(db.supplierDao().getAllSuppliers().single { it.id == "SA" }).pos.size)
    }

    @Test
    fun finishedTaskCreatesSablonDebtOnceAndReopenCancelsIt() = runBlocking {
        db.supplierDao().insertSupplier(SupplierEntity(id = "IQ", nama = "Iqbal", tarifSablonPerPcs = 35.0, terminHari = 7))
        repo.createInvoiceAtomic(invoice("I1"), listOf(item("I1", 1000)))
        val task = db.productionTaskDao().getActiveTasks().single()

        repo.updateProductionTaskStatus(task.id, "Selesai", qtyReject = 20)
        repo.updateProductionTaskStatus(task.id, "Selesai") // simpan ulang tidak dobel
        val utang = db.hutangPiutangDao().getHutangPiutangById("HTG-SABLON-${task.id}")!!
        assertEquals("Iqbal", utang.pihak)
        assertEquals(1020 * 35.0, utang.nominal, 0.01) // reject ikut dicetak

        repo.updateProductionTaskStatus(task.id, "Proses") // dibuka lagi, belum dibayar -> batal
        assertNull(db.hutangPiutangDao().getHutangPiutangById("HTG-SABLON-${task.id}"))
    }

    @Test
    fun marketingFeeIsRecordedOnceWhenInvoiceIsPaidInFull() = runBlocking {
        // Harga jual Rp 4 jt -> tingkat 2,5-5 jt = 5% = Rp 200.000
        val inv = invoice("I1", total = 4_000_000.0).copy(marketing = "Muslim")
        repo.createInvoiceAtomic(inv, listOf(item("I1", 4000)))
        assertNull(db.hutangPiutangDao().getHutangPiutangById("HTG-FEE-I1")) // belum lunas

        repo.recordPayment("I1", 2_000_000.0, "05/10/2026", "Kas Tunai", "DP")
        assertNull(db.hutangPiutangDao().getHutangPiutangById("HTG-FEE-I1"))
        repo.recordPayment("I1", 2_000_000.0, "06/10/2026", "Kas Tunai", "Pelunasan")
        val fee = db.hutangPiutangDao().getHutangPiutangById("HTG-FEE-I1")!!
        assertEquals("Muslim", fee.pihak)
        assertEquals(200_000.0, fee.nominal, 0.01)
    }

    @Test
    fun marketingFeeTiersFollowTheSheet() {
        assertEquals(6.0, com.gudangku.admin.utils.Formatters.feeMarketingPersen(2_000_000.0), 0.0)
        assertEquals(5.0, com.gudangku.admin.utils.Formatters.feeMarketingPersen(2_500_000.0), 0.0)
        assertEquals(4.0, com.gudangku.admin.utils.Formatters.feeMarketingPersen(5_000_001.0), 0.0)
        assertEquals(3.0, com.gudangku.admin.utils.Formatters.feeMarketingPersen(25_000_000.0), 0.0)
        assertEquals(2.0, com.gudangku.admin.utils.Formatters.feeMarketingPersen(30_000_000.0), 0.0)
    }

    @Test
    fun ownerCapitalIsNotCountedAsProfit() = runBlocking {
        val sebelum = repo.getDashboardMetrics()
        repo.recordManualCashflow(CashflowTransactionEntity(id = "M1", tanggal = "2026-10-01", nominal = 5_000_000.0, kategori = "Setoran Modal", tipe = "MASUK", keterangan = "Modal Andre", metodePembayaran = "Transfer Bank"))
        repo.recordManualCashflow(CashflowTransactionEntity(id = "M2", tanggal = "2026-10-02", nominal = 1_000_000.0, kategori = "Pengembalian Modal / Dividen", tipe = "KELUAR", keterangan = "Bagi hasil Andre", metodePembayaran = "Transfer Bank"))
        repo.recordManualCashflow(CashflowTransactionEntity(id = "B1", tanggal = "2026-10-03", nominal = 100_000.0, kategori = "Biaya Operasional", tipe = "KELUAR", keterangan = "Listrik", metodePembayaran = "Kas Tunai"))
        // Hanya biaya operasional yang mengurangi laba kas; modal masuk/keluar tidak
        assertEquals(sebelum.labaCashBasis - 100_000.0, repo.getDashboardMetrics().labaCashBasis, 0.01)
    }

    @Test
    fun dueSummaryCountsDebtsDueSoonAndOverdueReceivables() = runBlocking {
        db.hutangPiutangDao().insertHutangPiutang(HutangPiutangEntity(id = "H1", tipe = "HUTANG", pihak = "Pabrik A", nominal = 1_000_000.0, tanggal = "2026-10-01", jatuhTempo = "2026-10-17"))
        db.hutangPiutangDao().insertHutangPiutang(HutangPiutangEntity(id = "H2", tipe = "HUTANG", pihak = "Pabrik B", nominal = 500_000.0, tanggal = "2026-10-01", jatuhTempo = "2026-11-30")) // masih lama
        db.hutangPiutangDao().insertHutangPiutang(HutangPiutangEntity(id = "P1", tipe = "PIUTANG", pihak = "Toko X", nominal = 300_000.0, tanggal = "2026-09-01", jatuhTempo = "2026-10-10"))
        repo.createInvoiceAtomic(invoice("I1").copy(dueDate = 1L), listOf(item("I1", 1000))) // tempo sudah lewat, belum bayar

        val jt = repo.ringkasanJatuhTempo(hariIni = "2026-10-16", nowMillis = 2L)
        assertEquals(1, jt.hutangJumlah)
        assertEquals(1_000_000.0, jt.hutangTotal, 0.01)
        assertEquals(2, jt.piutangJumlah)
        assertEquals(1_300_000.0, jt.piutangTotal, 0.01)
    }

    @Test
    fun returnCreditCanPayTheNextOrderWithoutCash() = runBlocking {
        // Kredit retur Rp 300.000 untuk customer Toko A
        db.hutangPiutangDao().insertHutangPiutang(HutangPiutangEntity(id = "HTG-RETUR-R1", tipe = "HUTANG", pihak = "Toko A", nominal = 300_000.0, tanggal = "2026-10-01"))
        repo.createInvoiceAtomic(invoice("I2"), listOf(item("I2", 1000))) // tagihan Rp 1.000.000
        val kasSebelum = db.cashflowTransactionDao().getAllTransactions().size

        assertEquals(300_000.0, repo.kreditReturCustomer("C1"), 0.01)
        assertEquals(300_000.0, repo.pakaiKreditRetur("I2"), 0.01)

        assertEquals(700_000.0, db.invoiceDao().getInvoiceById("I2")!!.remainingAmount, 0.01)
        assertEquals(0.0, repo.kreditReturCustomer("C1"), 0.01)
        assertEquals("Lunas", db.hutangPiutangDao().getHutangPiutangById("HTG-RETUR-R1")!!.status)
        assertEquals(kasSebelum, db.cashflowTransactionDao().getAllTransactions().size) // tidak ada uang masuk/keluar
        // Kredit tidak memakan jatah 3 kali bayar
        repo.recordPayment("I2", 200_000.0, "05/10/2026", "Kas Tunai", null)
        repo.recordPayment("I2", 200_000.0, "06/10/2026", "Kas Tunai", null)
        repo.recordPayment("I2", 300_000.0, "07/10/2026", "Kas Tunai", null)
        assertEquals(0.0, db.invoiceDao().getInvoiceById("I2")!!.remainingAmount, 0.01)
    }

    @Test
    fun stockChangeIsMarkedSentAsADeltaOnce() = runBlocking {
        db.productDao().insertProduct(db.productDao().getProductByKode("CUP")!!.copy(stokTersinkron = 5000))
        repo.createInvoiceAtomic(invoice("I1"), listOf(item("I1", 1000)))
        kirim("I1")
        val cup = db.productDao().getProductByKode("CUP")!!
        assertEquals(4000, cup.stockQty)
        assertEquals(4000, cup.stokTersinkron) // selisih -1.000 sudah dikirim, tidak akan dikirim ulang
    }

    @Test
    fun overpaymentBecomesCustomerCredit() = runBlocking {
        repo.createInvoiceAtomic(invoice("I1"), listOf(item("I1", 1000))) // tagihan Rp 1.000.000
        repo.recordPayment("I1", 1_200_000.0, "05/10/2026", "Kas Tunai", null)
        assertEquals(0.0, db.invoiceDao().getInvoiceById("I1")!!.remainingAmount, 0.01)
        assertEquals(1_000_000.0, db.paymentDao().getPaymentsForInvoice("I1").sumOf { it.jumlah }, 0.01)
        assertEquals(200_000.0, repo.kreditReturCustomer("C1"), 0.01) // kelebihan jadi kredit, kas tetap 1,2 jt
        assertEquals(1_200_000.0, db.cashflowTransactionDao().getAllTransactions().filter { it.invoiceId == "I1" }.sumOf { it.nominal }, 0.01)
    }

    @Test
    fun dpForPendingOrderIsCashAndBecomesCreditWhenRejected() = runBlocking {
        // Diskon 20% >= batas 15% -> menunggu ACC; DP 300 rb transfer dengan bukti
        repo.createInvoiceAtomic(invoice("I1", dp = 300_000.0, diskon = 20.0), listOf(item("I1", 1000)), buktiDpPath = "b.jpg", catatKeCashflow = true)
        assertEquals(300_000.0, db.cashflowTransactionDao().getAllTransactions().filter { it.invoiceId == "I1" }.sumOf { it.nominal }, 0.01)
        repo.rejectInvoice("I1", "Harga tidak masuk")
        assertEquals(300_000.0, repo.kreditReturCustomer("C1"), 0.01) // bisa di-refund atau dipotong ke pesanan lain
    }

    @Test
    fun stockCountShortageConsumesFifoAndIsALoss() = runBlocking {
        db.stockBatchDao().insertBatch(StockBatchEntity(id = "B1", kodeBarang = "CUP", noPoPabrik = "PO-1", tanggalMasuk = 1, qtyMasuk = 5000, qtyTersisa = 5000, hargaBeliPabrik = 120.0))
        val labaSebelum = repo.getDashboardMetrics().totalProfitAccrual
        repo.performStockOpname("CUP", 4900) // hilang 100 pcs
        assertEquals(4900, db.stockBatchDao().getAvailableBatchesFifo("CUP").sumOf { it.qtyTersisa })
        assertEquals(labaSebelum - 100 * 120.0, repo.getDashboardMetrics().totalProfitAccrual, 0.01)
    }

    @Test
    fun printedReturnIsScrapNotStock() = runBlocking {
        repo.createInvoiceAtomic(invoice("I1"), listOf(item("I1", 1000)))
        kirim("I1")
        repo.saveReturBarang(ReturBarangEntity(id = "R9", kodeBarang = "CUP", qty = 100, tanggal = "2026-10-03", alasan = "Cetakan miring", invoiceIdAsal = "I1", status = "Selesai", bisaDijual = false))
        assertEquals(4000, stock("CUP")) // tidak kembali ke stok jual
        assertEquals(100, db.stockMovementDao().getMovementsByInvoice("I1").single { it.tipe == "SCRAP" }.qty)
    }

    @Test
    fun cancelledStockReturnsAtItsOriginalFifoCost() = runBlocking {
        db.stockBatchDao().insertBatch(StockBatchEntity(id = "B1", kodeBarang = "CUP", noPoPabrik = "PO-1", tanggalMasuk = 1, qtyMasuk = 5000, qtyTersisa = 5000, hargaBeliPabrik = 90.0))
        repo.createInvoiceAtomic(invoice("I1"), listOf(item("I1", 1000))) // keluar @ Rp 90 FIFO, harga beli master Rp 100
        kirim("I1")
        repo.cancelInvoice("I1")
        val kembali = db.stockBatchDao().getAvailableBatchesFifo("CUP").single { it.noPoPabrik == "BATAL INV/TEST/I1" }
        assertEquals(90.0, kembali.hargaBeliPabrik, 0.001)
    }

    @Test
    fun returnReducesUnpaidMarketingFee() = runBlocking {
        val inv = invoice("I1", total = 4_000_000.0).copy(marketing = "Muslim")
        repo.createInvoiceAtomic(inv, listOf(item("I1", 4000)))
        kirim("I1")
        repo.recordPayment("I1", 4_000_000.0, "05/10/2026", "Kas Tunai", null) // lunas -> fee 5% = 200.000
        repo.saveReturBarang(ReturBarangEntity(id = "R2", kodeBarang = "CUP", qty = 1000, tanggal = "2026-10-06", alasan = "Rusak", invoiceIdAsal = "I1", status = "Selesai", bisaDijual = false))
        // retur 1.000 x Rp 1.000 = Rp 1 jt -> fee berkurang 5% x 1 jt = 50.000
        assertEquals(150_000.0, db.hutangPiutangDao().getHutangPiutangById("HTG-FEE-I1")!!.nominal, 0.01)
    }

    @Test
    fun deliveryCostIsLinkedToTheOrder() = runBlocking {
        repo.createInvoiceAtomic(invoice("I1"), listOf(item("I1", 1000)))
        repo.catatOngkirPesanan("I1", 75_000.0, "BCA")
        repo.catatOngkirPesanan("I1", 25_000.0, "Kas Tunai")
        assertEquals(100_000.0, repo.totalOngkirPesanan("I1"), 0.01)
    }

    @Test
    fun orderProfitUsesRealCosts() = runBlocking {
        repo.createInvoiceAtomic(invoice("I1"), listOf(item("I1", 1000)))
        repo.catatOngkirPesanan("I1", 75_000.0, "BCA")
        val l = repo.labaPesanan("I1")!!
        assertEquals(1_000_000.0, l.pendapatan, 0.01)
        assertEquals(100_000.0, l.hppBarang, 0.01) // 1.000 x Rp 100
        assertEquals(75_000.0, l.ongkirKirim, 0.01)
        assertEquals(825_000.0, l.laba, 0.01)
    }

    @Test
    fun balanceSheetBalances() = runBlocking {
        repo.recordManualCashflow(CashflowTransactionEntity(id = "M1", tanggal = "2026-10-01", nominal = 5_000_000.0, kategori = "Setoran Modal", tipe = "MASUK", keterangan = "Modal", metodePembayaran = "Transfer Bank"))
        repo.createInvoiceAtomic(invoice("I1"), listOf(item("I1", 1000)))
        repo.recordPayment("I1", 400_000.0, "05/10/2026", "Kas Tunai", null)
        val n = repo.neraca()
        assertEquals(5_400_000.0, n.kas, 0.01)
        assertEquals(600_000.0, n.piutang, 0.01)
        assertEquals(5_000_000.0, n.modalDisetor, 0.01)
        assertEquals(n.totalAset, n.utang + n.modalDisetor + n.labaDitahan, 0.01)
    }

    @Test
    fun openingBalanceMovesToCloudTransactionAsEquity() = runBlocking {
        // Data lama: saldo awal hanya di Room HP ini
        db.initialBalanceDao().setInitialBalance(InitialBalanceEntity(id = 1, tanggal = "2026-10-01", jumlah = 2_000_000.0))
        repo.pindahkanSaldoAwalKeCloud()
        repo.pindahkanSaldoAwalKeCloud() // jalan lagi: tidak dobel
        val tx = db.cashflowTransactionDao().getAllTransactions().filter { it.kategori == com.gudangku.admin.data.repository.KATEGORI_SALDO_AWAL }
        assertEquals(1, tx.size)
        assertEquals(com.gudangku.admin.data.repository.ID_SALDO_AWAL_KAS_TUNAI, tx.single().id)
        assertEquals(2_000_000.0, tx.single().nominal, 0.01)
        assertEquals(0.0, db.initialBalanceDao().getInitialBalance()!!.jumlah, 0.01)
        assertFalse(com.gudangku.admin.data.repository.dihitungDiLaba(com.gudangku.admin.data.repository.KATEGORI_SALDO_AWAL))
        val j = com.gudangku.admin.data.repository.jurnalKas(tx.single(), null)!!
        assertEquals(Akun.EKUITAS_SALDO_AWAL, j.baris.single { it.kredit > 0 }.akun)
        val n = repo.neraca()
        assertEquals(2_000_000.0, n.kas, 0.01)
        assertEquals(0.0, n.labaDitahan, 0.01)
    }

    private suspend fun saldoJurnal(): Map<String, Double> =
        db.jurnalDao().getAllBaris().groupBy { it.akun }.mapValues { e -> e.value.sumOf { it.debit - it.kredit } }

    @Test
    fun journalsBalanceAndFollowTheOrder() = runBlocking {
        repo.createInvoiceAtomic(invoice("I1"), listOf(item("I1", 1000)))
        kirim("I1")
        repo.recordPayment("I1", 400_000.0, "05/10/2026", "Kas Tunai", null)
        assertTrue(repo.postingJurnal("2026-10-06") > 0)
        val s = saldoJurnal()
        assertEquals(0.0, s.values.sum(), 0.01) // debit = kredit
        assertEquals(400_000.0, s[Akun.KAS] ?: 0.0, 0.01)
        assertEquals(600_000.0, s[Akun.PIUTANG_USAHA] ?: 0.0, 0.01)
        assertEquals(-1_000_000.0, s[Akun.PENJUALAN] ?: 0.0, 0.01)
        assertEquals(100_000.0, s[Akun.HPP] ?: 0.0, 0.01) // 1.000 x Rp 100
        assertEquals(0, repo.postingJurnal("2026-10-06")) // tidak dobel
    }

    @Test
    fun bundledLidCostIsPartOfCostOfGoods() = runBlocking {
        repo.createInvoiceAtomic(invoice("I1"), listOf(item("I1", 1000, warnaTutup = "BENING", qtyTutup = 1000)))
        kirim("I1")
        repo.postingJurnal("2026-10-06")
        // cup 1.000 x Rp 100 + tutup 1.000 x Rp 50
        assertEquals(150_000.0, saldoJurnal()[Akun.HPP] ?: 0.0, 0.01)
        assertEquals(150_000.0, repo.labaPesanan("I1")!!.hppBarang, 0.01)
    }

    @Test
    fun masterListRowsUseRealCostsFromOrderJournals() = runBlocking {
        val cup = item("I1", 1000).copy(pairedKodeBarang = "LID-BENING")
        val lid = item("I1", 1000, kode = "LID-BENING").copy(itemType = "TUTUP", hargaSatuan = 150.0, subtotal = 150_000.0)
        repo.createInvoiceAtomic(invoice("I1", total = 1_150_000.0), listOf(cup, lid))
        kirim("I1")
        repo.catatOngkirPesanan("I1", 50_000.0, "Kas Tunai")
        repo.postingJurnal("2026-10-06")

        val baris = gabungTutupKeCup(db.invoiceItemDao().getItemsForInvoice("I1"))
        assertEquals(1, baris.size) // tutup digabung ke baris cup
        assertEquals(1150.0, baris.single().hargaSatuan, 0.01)
        val b = repo.biayaNyataPerBaris(listOf("I1"))[cup.id]!!
        assertEquals(100.0, b.cup!!, 0.01)
        assertEquals(50.0, b.tutup!!, 0.01)
        assertEquals(50.0, b.ongkir!!, 0.01) // 50.000 / 1.000 pcs dari jurnal bertanda pesanan
        assertEquals(null, b.sablon) // belum ada jasa sablon -> laporan pakai estimasi
    }

    @Test
    fun financialReportsComeFromJournals() = runBlocking {
        repo.createInvoiceAtomic(invoice("I1"), listOf(item("I1", 1000)))
        kirim("I1")
        repo.recordPayment("I1", 400_000.0, "05/10/2026", "Kas Tunai", null)
        repo.postingJurnal("2026-10-06")
        val lj = repo.laporanJurnal("2026-10-01", "2026-10-31")!!
        val l = lj.laporan
        assertEquals(900_000.0, l.labaPeriode, 0.01) // 1 jt - HPP 100 rb
        assertEquals(l.aset, l.kewajiban + l.ekuitas + l.labaDitahan, 0.01)
        assertTrue(lj.cek[0].cocok) // debit = kredit
        assertTrue(lj.cek[1].cocok) // kas jurnal = cashflow
        assertEquals(null, repo.laporanJurnal("2026-11-01", "2026-11-30")!!.jurnal.firstOrNull())
    }

    @Test
    fun closedPeriodKeepsItsReports() = runBlocking {
        repo.createInvoiceAtomic(invoice("I1"), listOf(item("I1", 1000)))
        kirim("I1")
        repo.tutupBuku("2026-10-31", hariIni = "2026-11-05")
        val oktober = repo.laporanJurnal("2026-10-01", "2026-10-31")!!.laporan.labaPeriode
        // Kas bertanggal Oktober dicatat setelah tutup buku -> jurnalnya masuk 1 November
        repo.recordManualCashflow(CashflowTransactionEntity(id = "M9", tanggal = "2026-10-20", nominal = 50_000.0, kategori = "Listrik", tipe = "KELUAR", keterangan = "PLN", metodePembayaran = "Tunai"))
        repo.postingJurnal("2026-11-05")
        assertEquals(oktober, repo.laporanJurnal("2026-10-01", "2026-10-31")!!.laporan.labaPeriode, 0.01)
        assertEquals("2026-11-01", db.jurnalDao().getAllJurnal().single { it.kunci == "KAS-M9" }.tanggal)
        try {
            repo.tutupBuku("2026-10-15", hariIni = "2026-11-05")
            fail("Tidak boleh mundur ke periode yang sudah ditutup")
        } catch (e: IllegalArgumentException) { }
    }

    @Test
    fun assetsAreDepreciatedMonthly() = runBlocking {
        fun aset(id: String, nominal: Double, ket: String) = CashflowTransactionEntity(id = id, tanggal = "2026-01-10", nominal = nominal, kategori = "Biaya Aset", tipe = "KELUAR", keterangan = ket, metodePembayaran = "Tunai")
        repo.recordManualCashflow(aset("A1", 1_200_000.0, "Mesin press"))
        repo.recordManualCashflow(aset("A2", 600_000.0, "Screen sablon 2 pcs"))
        repo.recordManualCashflow(aset("A3", 157_000.0, "Kalkir"))
        repo.postingJurnal("2026-03-15")
        val s = saldoJurnal()
        assertEquals(1_800_000.0, s[Akun.ASET_TETAP] ?: 0.0, 0.01) // kalkir di bawah batas -> biaya
        assertEquals(157_000.0, s[Akun.BIAYA_OPERASIONAL] ?: 0.0, 0.01)
        // Jan + Feb: mesin 1,2 jt / 48 = 25 rb, screen 600 rb / 12 = 50 rb
        assertEquals(150_000.0, s[Akun.PENYUSUTAN] ?: 0.0, 0.01)
        assertEquals(-150_000.0, s[Akun.AKUMULASI_PENYUSUTAN] ?: 0.0, 0.01)
    }

    @Test
    fun homeListsOrdersWaitingForDp() = runBlocking {
        db.customerDao().insertCustomer(CustomerEntity(id = "C2", namaCustomer = "Toko B"))
        repo.createInvoiceAtomic(invoice("I2").copy(customerId = "C2"), listOf(item("I2", 1000)))
        assertEquals(1, repo.perluTindakan("2026-10-02").single { it.judul == "Pesanan menunggu DP" }.jumlah)
        repo.recordPayment("I2", 500_000.0, "02/10/2026", "Kas Tunai", null)
        assertTrue(repo.perluTindakan("2026-10-02").none { it.judul == "Pesanan menunggu DP" })
    }

    @Test
    fun restockSuggestionCountsOpenPurchaseOrders() = runBlocking {
        assertEquals(0, com.gudangku.admin.data.repository.qtyRestock(1500, 1000, 3000, 1000))
        assertEquals(3000, com.gudangku.admin.data.repository.qtyRestock(800, 1000, 3000, 1000)) // 2.200 -> 3 dus
        assertEquals(1500, com.gudangku.admin.data.repository.qtyRestock(500, 1000, 0, 500)) // maks = 2x min

        db.productDao().insertProduct(db.productDao().getProductByKode("CUP")!!.copy(stockQty = 500, reorderPoint = 1000, stokMaks = 3000))
        val saran = repo.saranRestock().single { it.kodeBarang == "CUP" }
        assertEquals(3000, saran.qtySaran)
        repo.buatPoDariSaran("CV Plastik", listOf(saran))
        assertTrue(repo.saranRestock().none { it.kodeBarang == "CUP" }) // PO berjalan dihitung
    }

    @Test
    fun finishingTaskStoresQcResult() = runBlocking {
        repo.createInvoiceAtomic(invoice("I1"), listOf(item("I1", 1000)))
        val taskId = db.productionTaskDao().getTasksForInvoice("I1").single()
        repo.updateProductionTaskStatus(taskId, "Selesai", hasilQc = "QC lulus (4/4)")
        assertTrue(db.productionTaskDao().getTaskById(taskId)!!.catatan!!.endsWith("QC lulus (4/4)"))
    }

    @Test
    fun designGalleryKeepsNewestCopyOfEachFile() {
        val a = invoice("A").copy(desainPath = "logo.png", createdAt = 1)
        val b = invoice("B").copy(desainPath = "logo.png", createdAt = 2)
        val c = invoice("C").copy(desainPath = null, createdAt = 3)
        assertEquals(listOf("B"), com.gudangku.admin.ui.components.galeriDesain(listOf(a, b, c)).map { it.id })
    }

    @Test
    fun logoBiggerThanPrintAreaIsFlagged() {
        assertEquals(6.5 to 4.0, com.gudangku.admin.data.repository.parseUkuranCm("6,5 x 4"))
        assertEquals(null, com.gudangku.admin.data.repository.parseUkuranCm("besar"))
        assertEquals(null, com.gudangku.admin.data.repository.cekAreaCetak("6x4", "8x6"))
        assertTrue(com.gudangku.admin.data.repository.cekAreaCetak("9x4", "8x6")!!.contains("lebih besar"))
        assertEquals(null, com.gudangku.admin.data.repository.cekAreaCetak("9x4", null)) // area cup belum diisi
    }

    @Test
    fun monthlyOrderProfitListSkipsCancelledOrders() = runBlocking {
        repo.createInvoiceAtomic(invoice("I1").copy(tanggal = "2026-10-05"), listOf(item("I1", 1000)))
        repo.createInvoiceAtomic(invoice("I2").copy(tanggal = "2026-10-06"), listOf(item("I2", 500)))
        repo.cancelInvoice("I2")
        val daftar = repo.labaPesananPeriode("2026-10-01", "2026-10-31")
        assertEquals(listOf("I1"), daftar.map { it.first.id })
        assertEquals(900_000.0, daftar.single().second.laba, 0.01)
    }

    @Test
    fun prospectBecomesCustomerAndShowsFollowUp() = runBlocking {
        val p = ProspekEntity(id = "P1", nama = "Kopi Senja", wa = "0812", lokasi = "Bekasi", followUp = "2026-10-01")
        repo.simpanProspek(p)
        assertEquals(1, repo.perluTindakan("2026-10-02").single { it.judul == "Follow-up prospek" }.jumlah)
        val custId = repo.jadikanCustomer(db.prospekDao().getAll().single())
        assertEquals("Kopi Senja", db.customerDao().getCustomerById(custId)!!.namaCustomer)
        assertEquals("Deal", db.prospekDao().getAll().single().tahap)
        assertTrue(repo.perluTindakan("2026-10-02").none { it.judul == "Follow-up prospek" })
    }

    @Test
    fun oldMasterListImportsOnlyNewCustomers() = runBlocking {
        val out = java.io.ByteArrayOutputStream()
        org.apache.poi.xssf.usermodel.XSSFWorkbook().use { wb ->
            val sh = wb.createSheet("Master List of Customer")
            sh.createRow(0).createCell(0).setCellValue("Judul laporan")
            sh.createRow(1).apply { createCell(0).setCellValue("Nomor Order"); createCell(1).setCellValue("Customer"); createCell(2).setCellValue("Lokasi") }
            sh.createRow(2).apply { createCell(0).setCellValue("IN/1"); createCell(1).setCellValue("Empat Coffee"); createCell(2).setCellValue("Cilegon") }
            sh.createRow(3).apply { createCell(0).setCellValue("IN/2"); createCell(1).setCellValue("empat coffee"); createCell(2).setCellValue("Cilegon") }
            sh.createRow(4).apply { createCell(0).setCellValue("IN/3"); createCell(1).setCellValue("Toko A"); createCell(2).setCellValue("") }
            wb.write(out)
        }
        val daftar = com.gudangku.admin.utils.ImporMasterList.bacaCustomer(java.io.ByteArrayInputStream(out.toByteArray()))
        assertEquals(listOf("Empat Coffee", "Toko A"), daftar.map { it.nama })
        assertEquals(1, repo.imporCustomerLama(daftar)) // Toko A sudah ada (C1)
        assertEquals("Cilegon", db.customerDao().getAllCustomers().single { it.namaCustomer == "Empat Coffee" }.lokasi)
    }

    @Test
    fun countSessionAdjustsOnlyChangedProducts() = runBlocking {
        assertEquals(1, repo.terapkanSesiOpname(mapOf("CUP" to 4900, "LID-BENING" to 5000), "Sesi opname"))
        assertEquals(4900, stock("CUP"))
        assertEquals(5000, stock("LID-BENING"))
    }

    @Test
    fun bukuKasExportHasAccountantStatements() = runBlocking {
        repo.createInvoiceAtomic(invoice("I1"), listOf(item("I1", 1000)))
        kirim("I1")
        repo.recordPayment("I1", 400_000.0, "05/10/2026", "Kas Tunai", null)
        repo.postingJurnal("2026-10-06")
        val lj = repo.laporanJurnal("2026-10-01", "2026-10-31")!!
        val out = java.io.ByteArrayOutputStream()
        // Neraca sederhana ikut dikirim: tidak boleh bentrok nama sheet dengan neraca dari jurnal
        com.gudangku.admin.export.ExcelReportExporter.exportBukuKas(emptyMap(), out, repo.neraca(), lj, "Indopack Lestari")
        java.io.File("build/contoh_laporan_keuangan.xlsx").writeBytes(out.toByteArray()) // contoh untuk dilihat manual
        org.apache.poi.xssf.usermodel.XSSFWorkbook(java.io.ByteArrayInputStream(out.toByteArray())).use { wb ->
            for (s in listOf("Laba Rugi", "Neraca", "Neraca Saldo", "Jurnal Umum", "Buku Besar", "Cek Konsistensi")) assertTrue(s, wb.getSheet(s) != null)
            val lr = wb.getSheet("Laba Rugi")
            val laba = lr.last { row -> row.getCell(1)?.stringCellValue == "LABA (RUGI) BERSIH" }.getCell(2).numericCellValue
            assertEquals(900_000.0, laba, 0.01)
            assertEquals("INDOPACK LESTARI", lr.getRow(0).getCell(0).stringCellValue)
            val neraca = wb.getSheet("Neraca")
            assertTrue(neraca.any { row -> row.getCell(1)?.stringCellValue?.startsWith("Neraca seimbang") == true })
        }
    }

    @Test
    fun cancelledOrderIsReversedNotDeleted() = runBlocking {
        repo.createInvoiceAtomic(invoice("I1"), listOf(item("I1", 1000)))
        kirim("I1")
        repo.postingJurnal("2026-10-06")
        val sebelum = db.jurnalDao().getAllJurnal().size
        repo.cancelInvoice("I1")
        repo.postingJurnal("2026-10-07")
        val jurnal = db.jurnalDao().getAllJurnal()
        assertTrue(jurnal.size > sebelum) // jurnal lama tetap ada, ditambah jurnal balik
        assertTrue(jurnal.any { it.dibalikDari != null && it.tanggal == "2026-10-07" })
        val s = saldoJurnal()
        assertEquals(0.0, s[Akun.PIUTANG_USAHA] ?: 0.0, 0.01)
        assertEquals(0.0, s[Akun.PENJUALAN] ?: 0.0, 0.01)
        assertEquals(0.0, s[Akun.HPP] ?: 0.0, 0.01)
    }

    @Test
    fun changedSourcePostsReversalAndNewVersion() {
        val v1 = jurnalDua("KAS-1", "05/10/2026", "R", "k", Akun.KAS, Akun.PENDAPATAN_LAIN, 100.0)!!
        val pertama = rencanaPosting(listOf(v1), emptyList(), emptyMap(), "2026-10-06")
        assertEquals("2026-10-05", pertama.single().jurnal.tanggal)
        val v2 = v1.copy(baris = jurnalDua("KAS-1", "05/10/2026", "R", "k", Akun.KAS, Akun.PENDAPATAN_LAIN, 150.0)!!.baris)
        val kedua = rencanaPosting(listOf(v2), pertama.map { it.jurnal }, pertama.associate { it.jurnal.id to it.baris }, "2026-10-08")
        assertEquals(2, kedua.size)
        assertEquals(pertama.single().jurnal.id, kedua[0].jurnal.dibalikDari)
        assertTrue(kedua.all { it.jurnal.tanggal == "2026-10-08" })
        assertEquals(2, kedua[1].jurnal.versi)
    }

    @Test
    fun deficitQtyUsesStockBeforeTheSale() = runBlocking {
        // Stok 5000, pesan 7000 -> defisit 2000
        repo.createInvoiceAtomic(invoice("I1"), listOf(item("I1", 7000)))
        val task = db.productionTaskDao().getActiveTasks().single()
        assertTrue(task.isAutoMTO)
        assertEquals(2000, db.productionTaskDao().getTaskInvoiceRefs(task.id).single().qtyDefisit)
    }

    @Test
    fun cancelTwiceRestoresStockOnceIncludingLid() = runBlocking {
        repo.createInvoiceAtomic(invoice("I1"), listOf(item("I1", 1000, warnaTutup = "BENING", qtyTutup = 1000)))
        kirim("I1")
        assertEquals(4000, stock("CUP"))
        assertEquals(4000, stock("LID-BENING"))

        repo.cancelInvoice("I1")
        repo.cancelInvoice("I1")

        assertEquals(5000, stock("CUP"))
        assertEquals(5000, stock("LID-BENING"))
        // Riwayat penjualan tetap ada + entri pembalik (audit trail)
        assertTrue(db.stockMovementDao().getMovementsByInvoice("I1").size >= 2)
    }

    @Test
    fun cancellingPendingInvoiceDoesNotCreatePhantomStock() = runBlocking {
        // Diskon >= 15% -> Menunggu Persetujuan -> stok belum dipotong
        repo.createInvoiceAtomic(invoice("I1", diskon = 20.0), listOf(item("I1", 1000)))
        assertEquals(5000, stock("CUP"))
        repo.cancelInvoice("I1")
        assertEquals(5000, stock("CUP"))
    }

    @Test
    fun cancelIsBlockedWhileInvoiceHasNetPayment() = runBlocking {
        repo.createInvoiceAtomic(invoice("I1", dp = 200_000.0), listOf(item("I1", 1000)), buktiDpPath = "bukti.jpg", catatKeCashflow = true)
        kirim("I1")
        try {
            repo.cancelInvoice("I1")
            fail("Cancel harus ditolak selama ada pembayaran")
        } catch (e: IllegalStateException) {
            assertTrue(e.message!!.contains("refund", ignoreCase = true))
        }
        assertEquals(4000, stock("CUP"))

        repo.recordInvoiceRefund("I1", 200_000.0, "05/10/2026", "Transfer Bank", "BCA", "Batal order")
        val keluar = db.cashflowTransactionDao().getAllTransactions().filter { it.tipe == "KELUAR" && it.invoiceId == "I1" }
        assertEquals(200_000.0, keluar.sumOf { it.nominal }, 0.001)

        repo.cancelInvoice("I1")
        assertEquals(5000, stock("CUP"))
        assertEquals("Batal", db.invoiceDao().getInvoiceById("I1")!!.statusPesanan)
    }

    @Test
    fun approvingInvoiceAlsoDeductsLidAndFifo() = runBlocking {
        repo.recordManualStockMovement("CUP", 1000, "MASUK", "PO-1", hargaSatuan = 120.0)
        repo.createInvoiceAtomic(invoice("I1", diskon = 20.0), listOf(item("I1", 1000, warnaTutup = "BENING", qtyTutup = 1000)))
        repo.approveInvoice("I1")
        kirim("I1")
        assertEquals(5000, stock("CUP"))
        assertEquals(4000, stock("LID-BENING"))
        assertEquals(0, db.stockBatchDao().getAvailableBatchesFifo("CUP").sumOf { it.qtyTersisa })
    }

    @Test
    fun paidOverdueInvoiceReleasesCreditLock() = runBlocking {
        repo.createInvoiceAtomic(invoice("I1"), listOf(item("I1", 1000)))
        // jatuh tempo kemarin
        db.invoiceDao().updateDeliveryAndDueDate("I1", 0L, System.currentTimeMillis() - 86_400_000L, "Dikirim")
        assertTrue(repo.checkCustomerCreditLock("C1"))

        repo.recordInvoicePaymentWithProof("I1", 1_000_000.0, "05/10/2026", "Transfer Bank", "bukti.jpg")
        assertFalse(repo.checkCustomerCreditLock("C1"))
    }

    @Test
    fun offlineNumbersWithUserCodeKeepTheSequence() {
        val prefix = "PO/IPL/2610/"
        assertEquals(15, urutanTerbesar(listOf("PO/IPL/2610/014", "PO/IPL/2610/015-J", "PO/IPL/2609/099"), prefix))
        assertEquals(0, urutanTerbesar(listOf("PO/IPL/2609/099"), prefix))
    }

    @Test
    fun officialNumberFallsBackToLocalWhenServerUnavailable() = runBlocking {
        db.invoiceDao().insertInvoice(invoice("OLD").copy(nomorInvoice = repo.generateNextInvoiceNumber()))
        assertTrue(repo.ambilNomorInvoiceResmi().endsWith("/0002"))
    }

    @Test
    fun invoiceNumberRestartsEachMonth() = runBlocking {
        db.invoiceDao().insertInvoice(invoice("OLD").copy(nomorInvoice = "INV/IPL/01/20/0042"))
        val next = repo.generateNextInvoiceNumber()
        assertTrue("dapat $next", next.endsWith("/0001"))
    }

    @Test
    fun finishingMtoTaskAddsDeficitToStock() = runBlocking {
        repo.createInvoiceAtomic(invoice("I1"), listOf(item("I1", 7000)))
        kirim("I1")
        assertEquals(-2000, stock("CUP"))
        val task = db.productionTaskDao().getActiveTasks().single()

        repo.updateProductionTaskStatus(task.id, "Selesai")
        repo.updateProductionTaskStatus(task.id, "Selesai")
        assertEquals(0, stock("CUP"))

        // dibuka lagi -> dibalik, supaya selesai ulang tidak dobel
        repo.updateProductionTaskStatus(task.id, "Proses")
        assertEquals(-2000, stock("CUP"))
    }

    // ---------------- Fase 0: uang tersambung & draft ----------------

    @Test
    fun draftHasNoSideEffectsUntilConfirmed() = runBlocking {
        repo.saveDraftInvoice(invoice("D1"), listOf(item("D1", 1000)))
        assertEquals(5000, stock("CUP"))
        assertTrue(db.productionTaskDao().getActiveTasks().isEmpty())
        assertNull(db.suratJalanDao().getSuratJalanByInvoiceId("D1"))
        assertEquals("Draft", db.invoiceDao().getInvoiceById("D1")!!.statusApproval)

        repo.confirmDraftInvoice("D1", dpDiterima = false)
        assertEquals(5000, stock("CUP")) // stok baru keluar saat dikirim
        assertEquals(1000, repo.stokDipesan()["CUP"])
        assertNotNull(db.suratJalanDao().getSuratJalanByInvoiceId("D1"))
        assertEquals("Disetujui", db.invoiceDao().getInvoiceById("D1")!!.statusApproval)

        try {
            repo.confirmDraftInvoice("D1", dpDiterima = false)
            fail("Konfirmasi kedua harus ditolak")
        } catch (e: IllegalStateException) { }
        assertEquals(5000, stock("CUP")) // stok baru keluar saat dikirim
        assertEquals(1000, repo.stokDipesan()["CUP"])
    }

    @Test
    fun draftCanBeDeletedButConfirmedOrderCannot() = runBlocking {
        repo.saveDraftInvoice(invoice("D1"), listOf(item("D1", 1000)))
        repo.deleteDraftInvoice("D1")
        assertNull(db.invoiceDao().getInvoiceById("D1"))

        repo.createInvoiceAtomic(invoice("I1"), listOf(item("I1", 1000)))
        try {
            repo.deleteDraftInvoice("I1")
            fail("Pesanan yang sudah dikonfirmasi tidak boleh dihapus")
        } catch (e: IllegalStateException) { }
    }

    @Test
    fun unconfirmedDpIsNotCountedAsPaid() = runBlocking {
        repo.createInvoiceAtomic(invoice("I1", dp = 300_000.0), listOf(item("I1", 1000)), catatKeCashflow = false)
        assertTrue(db.paymentDao().getPaymentsForInvoice("I1").isEmpty())
        assertEquals(1_000_000.0, db.invoiceDao().getInvoiceById("I1")!!.remainingAmount, 0.01)
    }

    @Test
    fun paymentOnDiscountedInvoiceCountsAsCashImmediately() = runBlocking {
        repo.createInvoiceAtomic(invoice("I1", diskon = 20.0), listOf(item("I1", 1000)))
        repo.approveInvoice("I1")
        repo.recordInvoicePaymentWithProof("I1", 400_000.0, "05/10/2026", "Transfer Bank Mandiri", "bukti.jpg", "Mandiri")

        val cash = db.cashflowTransactionDao().getAllTransactions().single { it.invoiceId == "I1" }
        assertEquals("Disetujui", cash.statusApproval)
        assertEquals("Mandiri", cash.sumberDana)
        assertEquals(600_000.0, db.invoiceDao().getInvoiceById("I1")!!.remainingAmount, 0.01)
    }

    @Test
    fun paymentOnDraftIsRejected() = runBlocking {
        repo.saveDraftInvoice(invoice("D1"), listOf(item("D1", 1000)))
        try {
            repo.recordPayment("D1", 100_000.0, "05/10/2026", "Kas Tunai", null)
            fail("Draft tidak boleh menerima pembayaran")
        } catch (e: IllegalStateException) { }
        assertTrue(db.cashflowTransactionDao().getAllTransactions().isEmpty())
    }

    private suspend fun hutang(id: String, nominal: Double) {
        repo.saveHutangPiutang(HutangPiutangEntity(id = id, tipe = "HUTANG", pihak = "PT Plastik", nominal = nominal, tanggal = "2026-10-01"))
    }

    @Test
    fun payingDebtInInstallmentsRecordsCashAndClosesIt() = runBlocking {
        hutang("H1", 1_000_000.0)
        repo.recordHutangPiutangPayment("H1", 400_000.0, "2026-10-02", "Transfer Bank BCA", "BCA")
        assertEquals("Belum Lunas", db.hutangPiutangDao().getHutangPiutangById("H1")!!.status)
        val keluar = db.cashflowTransactionDao().getAllTransactions().single()
        assertEquals("KELUAR", keluar.tipe)
        assertEquals("H1", keluar.hutangPiutangId)

        try {
            repo.recordHutangPiutangPayment("H1", 700_000.0, "2026-10-03", "Transfer Bank BCA", "BCA")
            fail("Bayar melebihi sisa harus ditolak")
        } catch (e: IllegalArgumentException) { }

        repo.recordHutangPiutangPayment("H1", 600_000.0, "2026-10-03", "Kas Tunai", null)
        assertEquals("Lunas", db.hutangPiutangDao().getHutangPiutangById("H1")!!.status)
        assertEquals(1_000_000.0, db.cashflowTransactionDao().getPaidForHutangPiutang("H1"), 0.01)
    }

    @Test
    fun debtCannotBeMarkedPaidOrDeletedWithoutCashTrail() = runBlocking {
        hutang("H1", 500_000.0)
        try {
            repo.setHutangPiutangLunas("H1", true)
            fail("Tandai lunas tanpa pembayaran harus ditolak")
        } catch (e: IllegalStateException) { }

        repo.recordHutangPiutangPayment("H1", 100_000.0, "2026-10-02", "Kas Tunai", null)
        try {
            repo.deleteHutangPiutang("H1")
            fail("Catatan berpembayaran tidak boleh dihapus")
        } catch (e: IllegalStateException) { }

        // Menghapus transaksi pembayarannya membuka kembali sisa utang
        repo.recordHutangPiutangPayment("H1", 400_000.0, "2026-10-03", "Kas Tunai", null)
        assertEquals("Lunas", db.hutangPiutangDao().getHutangPiutangById("H1")!!.status)
        repo.deleteManualCashflow(db.cashflowTransactionDao().getAllTransactions().first { it.nominal == 400_000.0 })
        assertEquals("Belum Lunas", db.hutangPiutangDao().getHutangPiutangById("H1")!!.status)
    }

    @Test
    fun internalTransferMovesBalanceWithoutCountingAsExpense() = runBlocking {
        repo.recordInternalTransfer("BCA", "Mandiri", 2_000_000.0, "2026-10-05")
        val txs = db.cashflowTransactionDao().getAllTransactions()
        assertEquals(2, txs.size)
        assertEquals("BCA", txs.single { it.tipe == "KELUAR" }.sumberDana)
        assertEquals("Mandiri", txs.single { it.tipe == "MASUK" }.sumberDana)
        assertEquals(0.0, repo.getDashboardMetrics().totalUangKeluar, 0.01)
    }

    @Test
    fun dashboardIgnoresCancelledAndDraftOrders() = runBlocking {
        repo.createInvoiceAtomic(invoice("I1", total = 1_000_000.0), listOf(item("I1", 1000)))
        repo.cancelInvoice("I1")
        repo.saveDraftInvoice(invoice("D1", total = 2_000_000.0), listOf(item("D1", 1000)))
        repo.createInvoiceAtomic(invoice("I3", total = 3_000_000.0), listOf(item("I3", 1000)))

        val m = repo.getDashboardMetrics()
        assertEquals(3_000_000.0, m.totalOmset, 0.01)
        assertEquals(3_000_000.0, m.totalPiutang, 0.01)
    }

    // ---------------- Master barang & stok ----------------

    @Test
    fun editingProductCannotChangeStock() = runBlocking {
        val cup = db.productDao().getProductByKode("CUP")!!
        repo.saveProduct(cup.copy(namaBarang = "Cup 16oz Baru", stockQty = 99_999), isNew = false)
        val after = db.productDao().getProductByKode("CUP")!!
        assertEquals("Cup 16oz Baru", after.namaBarang)
        assertEquals(5000, after.stockQty)
    }

    @Test
    fun newProductWithUsedCodeIsRejected() = runBlocking {
        try {
            repo.saveProduct(ProductEntity(kodeBarang = "CUP", namaBarang = "Barang lain", stockQty = 1), isNew = true)
            fail("Kode yang sudah dipakai harus ditolak")
        } catch (e: IllegalStateException) {
            assertTrue(e.message!!.contains("sudah dipakai"))
        }
        assertEquals("Cup 16oz", db.productDao().getProductByKode("CUP")!!.namaBarang)
        assertEquals(5000, stock("CUP"))
    }

    @Test
    fun newProductOpeningStockGetsFifoBatchAndOwnType() = runBlocking {
        repo.saveProduct(ProductEntity(kodeBarang = "NEW", namaBarang = "Cup 22oz", stockQty = 2000, hargaBeli = 120.0), isNew = true)
        assertEquals("STOK_AWAL", db.stockMovementDao().getMovementsByProduct("NEW").first().single().tipe)
        val batch = db.stockBatchDao().getAvailableBatchesFifo("NEW").single()
        assertEquals(2000, batch.qtyTersisa)
        assertEquals(120.0, batch.hargaBeliPabrik, 0.001)
    }

    @Test
    fun productWithHistoryIsArchivedNotDeleted() = runBlocking {
        repo.createInvoiceAtomic(invoice("I1"), listOf(item("I1", 1000, kode = "LID-BENING")))
        kirim("I1")
        // stok masih ada -> harus dinolkan dulu
        try {
            repo.deleteProduct(db.productDao().getProductByKode("LID-BENING")!!)
            fail("Barang berstok tidak boleh diarsip")
        } catch (e: IllegalStateException) { }

        repo.performStockOpname("LID-BENING", 0)
        assertTrue(repo.deleteProduct(db.productDao().getProductByKode("LID-BENING")!!))
        val archived = db.productDao().getProductByKode("LID-BENING")!!
        assertTrue(archived.isArchived)
        assertTrue(db.stockMovementDao().getMovementsByInvoice("I1").isNotEmpty())
        assertFalse(db.productDao().getAllProductsFlow().first().any { it.kodeBarang == "LID-BENING" })

        repo.restoreProduct("LID-BENING")
        assertFalse(db.productDao().getProductByKode("LID-BENING")!!.isArchived)
    }

    @Test
    fun productWithoutHistoryIsReallyDeleted() = runBlocking {
        repo.saveProduct(ProductEntity(kodeBarang = "TYPO", namaBarang = "Salah input"), isNew = true)
        assertFalse(repo.deleteProduct(db.productDao().getProductByKode("TYPO")!!))
        assertNull(db.productDao().getProductByKode("TYPO"))
    }

    @Test
    fun customerReturnOnPaidOrderBecomesCustomerCredit() = runBlocking {
        // Pesanan 1000 pcs x Rp1000 diskon 10% = Rp900.000, lunas
        repo.createInvoiceAtomic(invoice("I1", total = 900_000.0, diskon = 10.0), listOf(item("I1", 1000)))
        kirim("I1")
        repo.recordInvoicePaymentWithProof("I1", 900_000.0, "2026-10-02", "Transfer Bank BCA", "bukti.jpg")

        repo.saveReturBarang(ReturBarangEntity(id = "R1", kodeBarang = "CUP", qty = 100, tanggal = "2026-10-03", alasan = "Penyok", invoiceIdAsal = "I1", status = "Selesai", bisaDijual = true))

        assertEquals(4100, stock("CUP"))
        assertEquals("RETUR_MASUK", db.stockMovementDao().getMovementsByProduct("CUP").first().first { it.referensi.startsWith("Retur") }.tipe)
        // Kredit = 100 x 1000 x 90% = 90.000 -> tagihan turun, kelebihan bayar jadi utang ke customer
        assertEquals(810_000.0, db.invoiceDao().getInvoiceById("I1")!!.totalAkhir, 0.01)
        val kredit = db.hutangPiutangDao().getHutangPiutangById("HTG-RETUR-R1")!!
        assertEquals("HUTANG", kredit.tipe)
        assertEquals(90_000.0, kredit.nominal, 0.01)
    }

    @Test
    fun returnFinishedLaterHasSameEffectAndIsFinal() = runBlocking {
        repo.createInvoiceAtomic(invoice("I1"), listOf(item("I1", 1000)))
        kirim("I1")
        repo.saveReturBarang(ReturBarangEntity(id = "R1", kodeBarang = "CUP", qty = 100, tanggal = "2026-10-03", alasan = "Salah warna", invoiceIdAsal = "I1", status = "Diproses", bisaDijual = true))
        assertEquals(4000, stock("CUP"))

        repo.updateReturStatus("R1", "Selesai")
        assertEquals(4100, stock("CUP"))
        assertEquals(900_000.0, db.invoiceDao().getInvoiceById("I1")!!.totalAkhir, 0.01)

        try {
            repo.updateReturStatus("R1", "Diproses")
            fail("Retur selesai tidak boleh diubah lagi")
        } catch (e: IllegalStateException) { }
        try {
            repo.deleteReturBarang(db.returBarangDao().getReturById("R1")!!)
            fail("Retur selesai tidak boleh dihapus")
        } catch (e: IllegalStateException) { }
    }

    @Test
    fun receivingGoodsFromPoCountsStockAndDebtOnce() = runBlocking {
        val po = PurchaseOrderEntity(id = "PO1", nomorPO = "PO/IPL/2610/001", supplierId = "SUP1", tanggalPesan = "2026-10-01", totalHarga = 1_000_000.0)
        repo.createPurchaseOrder(po, listOf(PurchaseOrderItemEntity(id = "POI1", poId = "PO1", kodeBarang = "CUP", namaBarang = "Cup", qty = 10_000, hargaSatuan = 100.0, subtotal = 1_000_000.0)))
        // PO saja belum boleh membuat utang
        assertTrue(db.hutangPiutangDao().getAllHutangPiutangFlow().first().isEmpty())

        // Barang Masuk menarik PO: stok +9.500 (500 reject QC), lalu PO ditutup
        repo.restockManual("CUP", 9_500, "2026-10-05", "Tarik PO", hargaSatuan = 100.0)
        repo.markPOReceived("PO1")

        assertEquals(5000 + 9_500, stock("CUP"))
        assertEquals("Diterima", db.purchaseOrderDao().getPOById("PO1")!!.status)
    }

    @Test
    fun receivingLegacyPoRemovesItsUnpaidOrderTimeDebt() = runBlocking {
        db.purchaseOrderDao().insertPO(PurchaseOrderEntity(id = "PO2", nomorPO = "PO/IPL/2610/002", supplierId = "SUP1", tanggalPesan = "2026-09-01", totalHarga = 500_000.0))
        repo.saveHutangPiutang(HutangPiutangEntity(id = "HTG-PO-PO2", tipe = "HUTANG", pihak = "Pabrik", nominal = 500_000.0, tanggal = "2026-09-01"))
        repo.markPOReceived("PO2")
        assertNull(db.hutangPiutangDao().getHutangPiutangById("HTG-PO-PO2"))
    }

    @Test
    fun supplierDebtWaitsForInvoiceThenUsesInvoiceDateAndTerms() = runBlocking {
        repo.saveSupplier(SupplierEntity(id = "S1", nama = "CV Plastik Jaya", terminHari = 30))
        val h = repo.recordSupplierDebtOnReceipt("CV Plastik Jaya", 2_850_000.0, "2026-10-15", "PO/IPL/2610/004", "PO1")
        val saved = db.hutangPiutangDao().getHutangPiutangById(h.id)!!
        assertEquals("MENUNGGU", saved.statusFaktur)
        assertEquals("2026-11-14", saved.jatuhTempo)

        repo.completeSupplierInvoice(h.id, "INV-PJ/118", "2026-10-18", biayaTambahan = 75_000.0)
        val done = db.hutangPiutangDao().getHutangPiutangById(h.id)!!
        assertEquals("TERBIT", done.statusFaktur)
        assertEquals(2_925_000.0, done.nominal, 0.01)
        assertEquals("2026-11-17", done.jatuhTempo)

        try {
            repo.completeSupplierInvoice(h.id, "X", "2026-10-19")
            fail("Faktur yang sudah lengkap tidak boleh diisi ulang")
        } catch (e: IllegalArgumentException) { }
    }

    @Test
    fun stockLeavesOnlyWhenTheDeliveryDepartsLikeOdoo() = runBlocking {
        repo.createInvoiceAtomic(invoice("I1"), listOf(item("I1", 1000, warnaTutup = "BENING", qtyTutup = 1000)))
        assertEquals(5000, stock("CUP"))
        assertEquals(mapOf("CUP" to 1000, "LID-BENING" to 1000), repo.stokDipesan())
        repo.postingJurnal("2026-10-01")
        assertEquals(0.0, saldoJurnal()[Akun.PENJUALAN] ?: 0.0, 0.01) // belum dikirim: belum ada penjualan

        assertEquals(0, repo.keluarkanStokTerkirim("2026-10-02")) // kurir belum diisi: belum berangkat
        kirim("I1", tanggal = "2026-10-02")
        assertEquals(4000, stock("CUP"))
        assertEquals(4000, stock("LID-BENING"))
        assertTrue(repo.stokDipesan().isEmpty())
        assertEquals("2026-10-02", db.invoiceDao().getInvoiceById("I1")!!.tanggalKirim)
        assertEquals(0, repo.keluarkanStokTerkirim("2026-10-03")) // tidak dipotong dua kali
        repo.postingJurnal("2026-10-03")
        assertEquals(-1_000_000.0, saldoJurnal()[Akun.PENJUALAN] ?: 0.0, 0.01)
        assertTrue(db.jurnalDao().getAllJurnal().filter { it.kunci.startsWith("INV-") }.all { it.tanggal == "2026-10-02" })
    }

    @Test
    fun cancelBeforeShippingOnlyScrapsPrintedCups() = runBlocking {
        repo.createInvoiceAtomic(invoice("I1"), listOf(item("I1", 1000)))
        repo.cancelInvoice("I1", qtyDisablon = mapOf("CUP" to 300))
        assertEquals(4700, stock("CUP")) // 700 sisanya tidak pernah keluar
        assertEquals(300, db.stockMovementDao().getMovementsByInvoice("I1").single { it.tipe == "SCRAP" }.qty)
        assertTrue(repo.stokDipesan().isEmpty())
    }

    @Test
    fun returnBeforeShippingIsRefused() = runBlocking {
        repo.createInvoiceAtomic(invoice("I1"), listOf(item("I1", 1000)))
        assertThrows(IllegalStateException::class.java) {
            runBlocking {
                repo.saveReturBarang(ReturBarangEntity(id = "R1", kodeBarang = "CUP", qty = 100, tanggal = "2026-10-03", alasan = "Salah", invoiceIdAsal = "I1", status = "Selesai"))
            }
        }
        assertEquals(5000, stock("CUP"))
    }

    @Test
    fun approvedWithoutOwnerApprovalIsFlagged() = runBlocking {
        // Margin aman: disetujui otomatis, tidak perlu tanda ACC
        repo.createInvoiceAtomic(invoice("I1"), listOf(item("I1", 1000)))
        // Margin 4,8% tapi tersimpan "Disetujui" tanpa ACC (misal dari aplikasi lama / dimanipulasi)
        val murah = item("I2", 2000).copy(hargaSatuan = 105.0, subtotal = 2000 * 105.0, totalModalPerPcs = 100.0)
        db.invoiceDao().insertInvoice(invoice("I2", total = murah.subtotal).copy(statusApproval = "Disetujui"))
        db.invoiceItemDao().insertItems(listOf(murah))
        assertEquals(1, repo.perluTindakan("2026-10-01").single { it.judul == "Disetujui tanpa ACC Owner" }.jumlah)

        // Pesanan margin rendah yang lewat ACC Owner tidak ditandai
        val murah3 = item("I3", 2000).copy(hargaSatuan = 105.0, subtotal = 2000 * 105.0)
        repo.createInvoiceAtomic(invoice("I3", total = murah3.subtotal), listOf(murah3))
        repo.approveInvoice("I3")
        assertTrue(db.invoiceDao().getInvoiceById("I3")!!.accOwner)
        assertEquals(1, repo.perluTindakan("2026-10-01").single { it.judul == "Disetujui tanpa ACC Owner" }.jumlah)
    }

    @Test
    fun excelImportCanBeAPurchaseFromASupplier() = runBlocking {
        val baris = listOf(ProductEntity(kodeBarang = "CUP", namaBarang = "Cup 16oz", stockQty = 1000, hargaBeli = 120.0))
        repo.processExcelRestockRows("restock.xlsx", baris, emptyList(), supplier = "Pabrik A")
        repo.processExcelRestockRows("awal.xlsx", baris, emptyList())
        assertEquals(7000, stock("CUP"))
        val utang = db.hutangPiutangDao().getActiveHutang().single()
        assertEquals("Pabrik A", utang.pihak)
        assertEquals(120_000.0, utang.nominal, 0.01)
        assertEquals("MENUNGGU", utang.statusFaktur)

        repo.postingJurnal("2026-10-05")
        val s = saldoJurnal()
        assertEquals(-120_000.0, s[Akun.UTANG_USAHA] ?: 0.0, 0.01)            // pembelian jadi utang supplier
        assertEquals(0.0, s[Akun.PEMBELIAN_BELUM_DITAGIH] ?: 0.0, 0.01)
        assertEquals(-120_000.0, s[Akun.EKUITAS_SALDO_AWAL] ?: 0.0, 0.01)     // stok awal tetap ke ekuitas
    }

    @Test
    fun customerCreditFollowsTheCustomerNotTheName() = runBlocking {
        // Dua toko bernama sama: kredit retur toko C1 tidak boleh dipakai toko C2
        db.customerDao().insertCustomer(CustomerEntity(id = "C2", namaCustomer = "Toko A", bolehTanpaDp = true))
        repo.createInvoiceAtomic(invoice("I1"), listOf(item("I1", 1000)))
        kirim("I1")
        repo.recordInvoicePaymentWithProof("I1", 1_000_000.0, "2026-10-02", "Transfer Bank BCA", "bukti.jpg")
        repo.saveReturBarang(ReturBarangEntity(id = "R1", kodeBarang = "CUP", qty = 100, tanggal = "2026-10-03", alasan = "Penyok", invoiceIdAsal = "I1", status = "Selesai", bisaDijual = true))

        assertEquals(100_000.0, repo.kreditReturCustomer("C1"), 0.01)
        assertEquals(0.0, repo.kreditReturCustomer("C2"), 0.01)
    }

    @Test
    fun agedReceivablesGroupByDaysOverdue() = runBlocking {
        val hari = 24L * 60 * 60 * 1000
        val sekarang = java.time.LocalDate.parse("2026-12-31").atStartOfDay(java.time.ZoneId.systemDefault()).toInstant().toEpochMilli()
        // I1 jatuh tempo 45 hari lalu, I2 10 hari lalu, I3 belum jatuh tempo, I4 belum dikirim (bukan piutang)
        for ((id, mundur) in listOf("I1" to 45, "I2" to 10, "I3" to -5, "I4" to 90)) {
            repo.createInvoiceAtomic(invoice(id).copy(dueDate = sekarang - mundur * hari), listOf(item(id, 1000)))
            if (id != "I4") kirim(id, tanggal = "2026-10-01")
        }
        repo.recordInvoicePaymentWithProof("I2", 400_000.0, "2026-12-01", "Kas Tunai", null)

        val c = repo.umurPiutang("2026-12-31").single()
        assertEquals(45, c.hariTerlamaTelat)
        assertEquals(1_000_000.0, c.telat31sd60, 0.01)
        assertEquals(600_000.0, c.telat1sd30, 0.01)
        assertEquals(1_000_000.0, c.belumJatuhTempo, 0.01)
        assertEquals(0.0, c.telatLebih60, 0.01)
        assertEquals(3, c.tagihan.size)
    }

    @Test
    fun importedBankStatementMatchesTransfersOnceAndSkipsCash() = runBlocking {
        db.cashflowTransactionDao().insertTransaction(CashflowTransactionEntity(id = "T1", tanggal = "01/10/2026", nominal = 1_250_000.0, kategori = "Penjualan", tipe = "MASUK", metodePembayaran = "Transfer Bank", keterangan = "Pelunasan Kopi Senja", statusApproval = "Disetujui"))
        db.cashflowTransactionDao().insertTransaction(CashflowTransactionEntity(id = "T2", tanggal = "2026-10-02", nominal = 15_000.0, kategori = "Operasional", tipe = "KELUAR", metodePembayaran = "Kas Tunai", keterangan = "Parkir", statusApproval = "Disetujui"))
        val baris = listOf(
            com.gudangku.admin.utils.ImporMutasiBank.Baris("2026-10-01", 1_250_000.0, true, "TRSF KOPI SENJA"),
            com.gudangku.admin.utils.ImporMutasiBank.Baris("2026-10-02", 15_000.0, false, "BIAYA ADM")
        )
        assertEquals(2, repo.imporMutasiBank(baris))
        assertEquals(0, repo.imporMutasiBank(baris)) // impor ulang file yang sama tidak dobel
        val m = db.bankMutationDao().getAllMutations().associateBy { it.nominal }
        assertEquals("T1", m[1_250_000.0]!!.matchedTransactionId)  // tanggal beda format tetap cocok
        assertFalse(m[15_000.0]!!.isMatched)                        // kas tunai tidak lewat rekening
    }

    @Test
    fun hppComesFromCustomerThenStandardAndCupCostAlwaysFromStock() = runBlocking {
        // Stok: cup Rp100, tutup Rp50. Resep standar (lama) dengan modal cup ketik Rp400 -> diabaikan, pakai stok
        db.productBomDao().insertOrUpdateBom(ProductBomEntity(kodeBarang = "CUP", modalCup = 400.0, modalSablon = 35.0, feeMarketing = 20.0, totalHpp = 455.0))
        val standar = repo.rincianHpp("C1", "CUP")
        assertEquals("Standar", standar.sumber)
        assertEquals(155.0, standar.total, 0.01) // 100 + 35 + 20

        repo.simpanHppCustomer(HppCustomerEntity(id = "", customerId = "C1", kodeBarang = "CUP", kodeTutup = "LID-BENING", modalSablon = 70.0, ongkirKirim = 10.0, diskon = 5.0, hargaJual = 400.0,
            catatan = com.gudangku.admin.utils.BomPillarHelper.encodeCustomPillars("", listOf(com.gudangku.admin.utils.BomPillarHelper.CustomPillar("Dus master", 15.0)))))
        val khusus = repo.rincianHpp("C1", "CUP")
        assertEquals("Customer", khusus.sumber)
        assertEquals(240.0, khusus.total, 0.01) // 100 cup + 50 tutup + 70 sablon + 10 ongkir + 15 dus - 5 diskon
        assertEquals(40.0, khusus.marginPersen!!, 0.01)
        assertEquals(400.0, repo.getCustomerPriceForProduct("C1", "CUP")!!, 0.01) // harga jual khusus jadi harga default
        assertEquals("Stok", repo.rincianHpp("C9", "LID-BENING").sumber)
        assertEquals(1, repo.salinHppCustomer("C1", "C2"))
        assertEquals("Customer", repo.rincianHpp("C2", "CUP").sumber)
    }

    @Test
    fun recipeNoLongerOverwritesStockCostAndOldDataIsRepaired() = runBlocking {
        repo.simpanHppStandar("CUP", 0.0, 35.0, 20.0, 10.0, 0.0, null)
        assertEquals(100.0, db.productDao().getProductByKode("CUP")!!.hargaBeli, 0.01) // stok tetap harga cup asli

        // Data lama: harga beli tertimpa total HPP 455 dari resep dengan modal cup 400
        db.productBomDao().insertOrUpdateBom(ProductBomEntity(kodeBarang = "CUP", modalCup = 400.0, modalSablon = 35.0, feeMarketing = 20.0, totalHpp = 455.0))
        db.productDao().updatePrices("CUP", hargaBeli = 455.0, hargaJual = 0.0)
        assertEquals(1, repo.perbaikiModalTercampur())
        assertEquals(400.0, db.productDao().getProductByKode("CUP")!!.hargaBeli, 0.01)
        assertEquals(0, repo.perbaikiModalTercampur()) // tidak diulang
    }

    @Test
    fun orderSnapshotsTheCustomersOwnHpp() = runBlocking {
        repo.simpanHppCustomer(HppCustomerEntity(id = "", customerId = "C1", kodeBarang = "CUP", modalSablon = 70.0, hargaJual = 1000.0))
        repo.createInvoiceAtomic(invoice("I1"), listOf(item("I1", 1000)))
        val it1 = db.invoiceItemDao().getItemsForInvoice("I1").single()
        assertEquals(70.0, it1.modalSablon, 0.01)
        assertEquals(170.0, it1.totalModalPerPcs, 0.01)
    }

    @Test
    fun salesAnalysisPerCustomer() = runBlocking {
        db.customerDao().insertCustomer(CustomerEntity(id = "C2", namaCustomer = "Toko B", bolehTanpaDp = true))
        repo.createInvoiceAtomic(invoice("I1").copy(tanggal = "2026-10-01"), listOf(item("I1", 1000)))
        kirim("I1", tanggal = "2026-10-01")
        repo.recordInvoicePaymentWithProof("I1", 1_000_000.0, "2026-10-11", "Kas Tunai", null)
        repo.createInvoiceAtomic(invoice("I2").copy(tanggal = "2026-10-05", customerId = "C2", totalAkhir = 500_000.0, subtotal = 500_000.0), listOf(item("I2", 1000).copy(hargaSatuan = 500.0, subtotal = 500_000.0)))
        val a = repo.analisisCustomer("2026-10-01", "2026-10-31")
        assertEquals(listOf("C1", "C2"), a.map { it.customerId }) // laba terbesar dulu
        val c1 = a.first()
        assertEquals(1_000_000.0, c1.omzet, 0.01)
        assertEquals(10.0, c1.rataHariBayar!!, 0.01) // dikirim 1 Okt, lunas 11 Okt
        assertEquals(0.0, c1.piutang, 0.01)
        assertEquals(500_000.0, a[1].piutang, 0.01)
    }

    @Test
    fun monthlyStockCountReminderClearsAfterASession() = runBlocking {
        val bulanIni = com.gudangku.admin.utils.Formatters.getCurrentDateStr().take(7) // log sesi memakai tanggal hari ini
        assertTrue(repo.perluTindakan("$bulanIni-10").none { it.judul == "Stok opname bulan ini" }) // belum tanggal 25
        assertTrue(repo.perluTindakan("$bulanIni-28").any { it.judul == "Stok opname bulan ini" })
        repo.terapkanSesiOpname(mapOf("CUP" to 5000), "Opname") // semua cocok, tetap tercatat
        assertTrue(repo.perluTindakan("$bulanIni-28").none { it.judul == "Stok opname bulan ini" })
    }

    @Test
    fun productionMaterialUsageGoesToCostOfGoods() = runBlocking {
        db.productDao().insertProduct(ProductEntity(kodeBarang = "CAT-MERAH", namaBarang = "Cat sablon merah", kategori = "Bahan Produksi", unit = "KG", stockQty = 0, hargaBeli = 80_000.0))
        repo.recordManualStockMovement("CAT-MERAH", 10, "MASUK", "PO-CAT", hargaSatuan = 80_000.0) // beli 10 kg -> persediaan
        repo.catatPemakaianBahan("CAT-MERAH", 2, "Pesanan Kopi Senja")
        repo.performStockOpname("CAT-MERAH", 7) // hitung fisik: 1 kg lagi terpakai
        assertEquals(7, stock("CAT-MERAH"))
        repo.postingJurnal("2026-10-31")
        val s = saldoJurnal()
        assertEquals(240_000.0, s[Akun.HPP] ?: 0.0, 0.01)                 // 3 kg x 80.000 jadi biaya produksi
        assertEquals(0.0, s[Akun.KERUGIAN_PERSEDIAAN] ?: 0.0, 0.01)       // bukan barang hilang
        assertThrows(IllegalArgumentException::class.java) { runBlocking { repo.catatPemakaianBahan("CUP", 1, null) } } // cup bukan bahan
        Unit
    }

    @Test
    fun purchaseMatchingFlagsShortDeliveryAndInvoiceDifference() = runBlocking {
        val po = PurchaseOrderEntity(id = "PO-1", nomorPO = "PO/0001", supplierId = "Pabrik A", tanggalPesan = "2026-10-01", status = "Diterima")
        db.purchaseOrderDao().insertPO(po)
        db.purchaseOrderDao().insertPOItems(listOf(PurchaseOrderItemEntity(id = "POI-1", poId = "PO-1", kodeBarang = "CUP", namaBarang = "Cup 16oz", qty = 1000, hargaSatuan = 100.0, subtotal = 100_000.0)))
        // Barang Masuk yang menarik PO: hanya 900 pcs datang
        repo.recordManualStockMovement("CUP", 900, "MASUK", "Restock Manual", catatan = "Restock Masuk | Supplier: Pabrik A | Ref: PO/0001", hargaSatuan = 100.0)
        val utang = repo.recordSupplierDebtOnReceipt("Pabrik A", 90_000.0, "2026-10-02", "PO/0001", "PO-1")
        repo.completeSupplierInvoice(utang.id, "F-77", "2026-10-03", biayaTambahan = 10_000.0) // faktur ditagih 100.000
        val s = repo.cocokPembelian().single()
        assertEquals("PO/0001", s.nomorPO)
        assertTrue(s.masalah.any { it.contains("dipesan 1.000") && it.contains("diterima 900") })
        assertTrue(s.masalah.any { it.startsWith("Faktur") })
        assertEquals(1, repo.perluTindakan("2026-10-05").single { it.judul == "Pembelian tidak cocok" }.jumlah)
    }

    @Test
    fun slowMovingStockListsIdleGoods() = runBlocking {
        repo.createInvoiceAtomic(invoice("I1"), listOf(item("I1", 1000)))
        kirim("I1", tanggal = "2026-10-01") // cup keluar hari ini (tanggal mutasi = hari ini)
        val hariIni = com.gudangku.admin.utils.Formatters.getCurrentDateStr()
        val lambat = repo.stokLambatLaku(60, hariIni)
        assertEquals(listOf("LID-BENING"), lambat.map { it.kodeBarang }) // tutup tidak pernah keluar
        assertEquals(250_000.0, lambat.single().nilai, 0.01)               // 5.000 x 50
        assertEquals(null, lambat.single().hariDiam)
    }

    @Test
    fun finishedProductionConsumesRecipeMaterialsLikeOdooBom() = runBlocking {
        // Cat dalam gram: Rp 80/gram, 0,25 gram per cup
        db.productDao().insertProduct(ProductEntity(kodeBarang = "CAT", namaBarang = "Cat sablon", kategori = "Bahan Produksi", unit = "GRAM", stockQty = 0, hargaBeli = 80.0))
        repo.recordManualStockMovement("CAT", 1000, "MASUK", "PO-CAT", hargaSatuan = 80.0)
        val resep = com.gudangku.admin.utils.BomPillarHelper.encodeBahan("", listOf(com.gudangku.admin.utils.BomPillarHelper.BahanResep("CAT", 0.25)))
        repo.simpanHppCustomer(HppCustomerEntity(id = "", customerId = "C1", kodeBarang = "CUP", modalSablon = 35.0, catatan = resep))
        assertEquals(20.0, repo.rincianHpp("C1", "CUP").bahan, 0.01)          // 0,25 x 80
        assertEquals(155.0, repo.rincianHpp("C1", "CUP").total, 0.01)         // cup 100 + sablon 35 + cat 20

        repo.createInvoiceAtomic(invoice("I1"), listOf(item("I1", 1000)))
        val task = db.productionTaskDao().getActiveTasks().single()
        repo.updateProductionTaskStatus(task.id, "Selesai")
        assertEquals(750, stock("CAT"))                                         // 1000 pcs x 0,25 g
        repo.postingJurnal("2026-10-31")
        assertEquals(20_000.0, saldoJurnal()[Akun.HPP] ?: 0.0, 0.01)            // cat masuk HPP (pesanan belum dikirim)
        assertEquals(20_000.0, repo.labaPesanan("I1")!!.hppBarang - 1000 * 100.0, 0.01)

        repo.updateProductionTaskStatus(task.id, "Proses")                      // dibuka lagi -> cat kembali
        assertEquals(1000, stock("CAT"))
        repo.updateProductionTaskStatus(task.id, "Selesai")                     // selesai lagi -> dipotong sekali
        assertEquals(750, stock("CAT"))
    }

    @Test
    fun suggestedPriceFromTargetMarginAndWarningWhenCostRises() = runBlocking {
        // HPP = cup 100 + sablon 35 = 135; target bawaan 20% -> 135 / 0,8 = 168,75 -> dibulatkan ke atas per Rp5 = 170
        repo.simpanHppCustomer(HppCustomerEntity(id = "", customerId = "C1", kodeBarang = "CUP", modalSablon = 35.0, hargaJual = 170.0))
        val r = repo.rincianHpp("C1", "CUP")
        assertEquals(170.0, r.hargaSaran, 0.01)
        assertFalse(r.dibawahTarget)
        assertTrue(repo.perluTindakan("2026-10-01").none { it.judul == "Harga customer di bawah target margin" })

        // Harga beli cup naik ke 120 -> margin harga lama turun di bawah 20%
        db.productDao().updatePrices("CUP", hargaBeli = 120.0, hargaJual = 0.0)
        val naik = repo.rincianHpp("C1", "CUP")
        assertTrue(naik.dibawahTarget)
        assertEquals(195.0, naik.hargaSaran, 0.01) // 155 / 0,8 = 193,75 -> 195
        assertEquals(1, repo.perluTindakan("2026-10-01").single { it.judul == "Harga customer di bawah target margin" }.jumlah)

        // Target khusus customer 10%
        repo.simpanHppCustomer(db.hppCustomerDao().get("C1", "CUP")!!.copy(targetMargin = 10.0))
        assertEquals(175.0, repo.rincianHpp("C1", "CUP").hargaSaran, 0.01) // 155 / 0,9 = 172,2 -> 175
    }

    @Test
    fun productionScheduleCountsHoursAndChecksNewOrder() = runBlocking {
        repo.createInvoiceAtomic(invoice("I1"), listOf(item("I1", 3000)))
        val t1 = db.productionTaskDao().getActiveTasks().single()
        assertTrue(t1.logoBaru) // customer belum pernah produksi -> screening logo baru 2 jam
        val rabu = java.time.LocalDate.parse("2026-10-21")
        assertEquals(5.0, repo.susunJadwal(listOf(t1), db.companyProfileDao().getCompanyProfile(), rabu).untuk(t1.id)!!.jam, 1e-9)

        // Order baru 8.000 pcs deadline Rabu: 2 + 8 = 10 jam, Rabu tinggal 5 jam -> selesai Kamis, kurang 5 jam
        val cek = repo.cekJadwalPesanan(listOf("Cup 16oz" to 8000), "C1", "2026-10-21", dari = rabu)
        assertEquals(10.0, cek.jamPesanan, 1e-9)
        assertEquals(java.time.LocalDate.parse("2026-10-22"), cek.selesai)
        assertTrue(cek.telat)
        assertEquals(5.0, cek.jamKurang, 1e-9)

        repo.aturJamKerjaTanggal(rabu, 15.0) // lembur
        assertFalse(repo.cekJadwalPesanan(listOf("Cup 16oz" to 8000), "C1", "2026-10-21", dari = rabu).telat)

        repo.updateProductionTaskStatus(t1.id, "Selesai")
        assertFalse(repo.logoBaruBawaan("C1")) // screen customer sudah ada
    }

    @Test
    fun makingATaskUrgentShowsWhichOrdersBecomeLate() = runBlocking {
        fun t(id: String, qty: Int, deadline: String) =
            ProductionTaskEntity(id = id, nomorTask = id, kodeBarang = "CUP", namaBarang = "Cup 16oz", qtyTarget = qty, deadlineTanggal = deadline, logoBaru = false)
        db.productionTaskDao().insertTask(t("T1", 7000, "2026-10-21")) // 8 jam
        db.productionTaskDao().insertTask(t("T2", 15000, "2026-10-23")) // 16 jam
        assertEquals(listOf("T1"), repo.dampakUrgent("T2", java.time.LocalDate.parse("2026-10-21")).map { it.id })
    }

    @Test
    fun extraPrintedCupsAreKeptForTheSameCustomer() = runBlocking {
        repo.createInvoiceAtomic(invoice("I1"), listOf(item("I1", 1000)))
        val t1 = db.productionTaskDao().getActiveTasks().single()
        repo.updateProductionTaskStatus(t1.id, "Selesai", qtyReject = 10, alasanReject = "Cup cacat dari pabrik", qtyLebih = 200)
        assertEquals(4790, stock("CUP"))
        assertEquals(200, repo.sisaSablonCustomer("C1").single().qty)

        repo.createInvoiceAtomic(invoice("I2"), listOf(item("I2", 1000)))
        val t2 = db.productionTaskDao().getActiveTasks().single()
        repo.pakaiSisaSablon(t2.id, 150)
        assertEquals(850, db.productionTaskDao().getTaskById(t2.id)!!.qtyTarget)
        assertEquals(4940, stock("CUP")) // 150 cup sablon dihitung stok lagi untuk dikirim
        assertEquals(50, repo.sisaSablonCustomer("C1").single().qty)
        assertThrows(IllegalArgumentException::class.java) { runBlocking { repo.pakaiSisaSablon(t2.id, 100) } }

        repo.updateProductionTaskStatus(t1.id, "Proses") // dibuka lagi: hanya sisa 50 yang kembali ke stok polos
        assertEquals(4990, stock("CUP"))
        assertTrue(repo.sisaSablonCustomer("C1").isEmpty())
        Unit
    }

    @Test
    fun productionReportListsLateReasonsAndRejects() = runBlocking {
        repo.createInvoiceAtomic(invoice("I1"), listOf(item("I1", 1000))) // deadline 1 Okt, sudah lewat
        val t = db.productionTaskDao().getActiveTasks().single()
        repo.updateProductionTaskStatus(t.id, "Selesai", qtyReject = 5, alasanReject = "Salah cetak", alasanTelat = "Tinta habis")
        val hariIni = java.time.LocalDate.now()
        val lap = repo.laporanProduksi(hariIni, hariIni)
        assertTrue(lap.baris.single().telat)
        assertEquals(mapOf("Tinta habis" to 1), lap.alasanTelat)
        assertEquals(mapOf("Salah cetak" to 5), lap.reject)
    }

    @Test
    fun realSpeedComesFromRecentFinishedTasks() = runBlocking {
        val mulai = java.time.LocalDate.now().atTime(8, 0).atZone(java.time.ZoneId.systemDefault()).toInstant().toEpochMilli()
        repeat(3) { i ->
            db.productionTaskDao().insertTask(
                ProductionTaskEntity(
                    id = "K$i", nomorTask = "K$i", kodeBarang = "CUP", namaBarang = "Cup 16oz", qtyTarget = 1000, deadlineTanggal = "2026-10-21",
                    status = "Selesai", logoBaru = false, mulaiTimestamp = mulai, selesaiTimestamp = mulai + 8_100_000 // 2,25 jam - 1 jam screening
                )
            )
        }
        val k = repo.kecepatanNyata().single()
        assertFalse(k.bowl)
        assertEquals(800, k.pcsPerJam)
        assertEquals(3, k.sampel)
    }

    @Test
    fun invoiceDefaultsComeFromCustomerHistory() = runBlocking {
        repo.createInvoiceAtomic(invoice("I1"), listOf(item("I1", 1000).copy(hargaSatuan = 1350.0, printSablon = "Sablon 1 Warna", warnaSablon = "Putih")))
        val k = repo.kebiasaanCustomer("C1")
        assertEquals("Sablon 1 Warna", k.printSablon)
        assertEquals("Putih", k.warnaSablon)
        assertEquals(1350.0, k.hargaTerakhir["CUP"]!!, 0.01)
        assertEquals(listOf("CUP"), k.barang)
    }

    @Test
    fun hppDefaultsUseSablonPartnerTariffAndCityAverageDelivery() = runBlocking {
        assertEquals(40.0, repo.bawaanHpp("C1").first, 0.01)
        db.customerDao().insertCustomer(CustomerEntity(id = "C1", namaCustomer = "Toko A", lokasi = "Tangerang", bolehTanpaDp = true))
        db.customerDao().insertCustomer(CustomerEntity(id = "C2", namaCustomer = "Toko B", lokasi = "tangerang "))
        repo.simpanHppCustomer(HppCustomerEntity(id = "", customerId = "C2", kodeBarang = "CUP", ongkirKirim = 30.0))
        assertEquals(30.0, repo.bawaanHpp("C1").second!!, 0.01)
        db.supplierDao().insertSupplier(SupplierEntity(id = "S1", nama = "Iqbal", tarifSablonPerPcs = 35.0))
        assertEquals(35.0, repo.bawaanHpp("C1").first, 0.01)
    }
}
