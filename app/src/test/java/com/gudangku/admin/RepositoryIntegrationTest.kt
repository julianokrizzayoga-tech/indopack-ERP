package com.gudangku.admin

import android.app.Application
import androidx.room.Room
import androidx.test.core.app.ApplicationProvider
import com.gudangku.admin.data.local.AppDatabase
import com.gudangku.admin.data.local.entities.*
import com.gudangku.admin.data.repository.IndopackRepository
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
            db.customerDao().insertCustomer(CustomerEntity(id = "C1", namaCustomer = "Toko A"))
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
        repo.createInvoiceAtomic(invoice("I1", dp = 100_000.0), listOf(item("I1", 1000)))
        db.invoiceDao().insertInvoice(db.invoiceDao().getInvoiceById("I1")!!.copy(catatan = "edit dari device lain"))

        assertEquals(1, db.invoiceItemDao().getItemsForInvoice("I1").size)
        assertEquals(1, db.paymentDao().getPaymentsForInvoice("I1").size)
        assertNotNull(db.suratJalanDao().getSuratJalanByInvoiceId("I1"))
    }

    @Test
    fun sufficientStockIsNotFlaggedAsDeficit() = runBlocking {
        // Stok 5000, pesan 3000 -> cukup, tidak boleh Urgent/MTO
        repo.createInvoiceAtomic(invoice("I1"), listOf(item("I1", 3000)))
        val task = db.productionTaskDao().getActiveTasks().single()
        assertFalse(task.isAutoMTO)
        assertEquals(2000, stock("CUP"))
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
        repo.createInvoiceAtomic(invoice("I1", dp = 200_000.0), listOf(item("I1", 1000)))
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
    fun invoiceNumberRestartsEachMonth() = runBlocking {
        db.invoiceDao().insertInvoice(invoice("OLD").copy(nomorInvoice = "INV/IPL/01/20/0042"))
        val next = repo.generateNextInvoiceNumber()
        assertTrue("dapat $next", next.endsWith("/0001"))
    }

    @Test
    fun finishingMtoTaskAddsDeficitToStock() = runBlocking {
        repo.createInvoiceAtomic(invoice("I1"), listOf(item("I1", 7000)))
        assertEquals(-2000, stock("CUP"))
        val task = db.productionTaskDao().getActiveTasks().single()

        repo.updateProductionTaskStatus(task.id, "Selesai")
        repo.updateProductionTaskStatus(task.id, "Selesai")
        assertEquals(0, stock("CUP"))

        // dibuka lagi -> dibalik, supaya selesai ulang tidak dobel
        repo.updateProductionTaskStatus(task.id, "Proses")
        assertEquals(-2000, stock("CUP"))
    }
}
