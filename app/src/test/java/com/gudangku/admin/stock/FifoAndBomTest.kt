package com.gudangku.admin.stock

import org.junit.Assert.*
import org.junit.Test

class FifoAndBomTest {

    data class MockBatch(
        val id: String,
        val tanggalMasuk: Long,
        val hargaBeliPabrik: Double,
        var qtyTersisa: Int
    )

    // Simulasi fungsi alokasi FIFO repository
    private fun simulateFifoDeduction(batches: List<MockBatch>, qtyNeeded: Int): Pair<Double, Int> {
        val sortedBatches = batches.sortedBy { it.tanggalMasuk }
        var remainingToConsume = qtyNeeded
        var totalCost = 0.0
        var consumedCount = 0

        for (batch in sortedBatches) {
            if (remainingToConsume <= 0) break
            val take = Math.min(batch.qtyTersisa, remainingToConsume)
            batch.qtyTersisa -= take
            totalCost += take * batch.hargaBeliPabrik
            consumedCount += take
            remainingToConsume -= take
        }

        val avgHpp = if (consumedCount > 0) totalCost / consumedCount else 0.0
        return Pair(avgHpp, remainingToConsume)
    }

    @Test
    fun testFifoAllocationSequentialFromOldest() {
        // Batch 1 (tertua): 1.000 pcs @ Rp 300
        val b1 = MockBatch("B1", 1000L, 300.0, 1000)
        // Batch 2 (menengah): 2.000 pcs @ Rp 350
        val b2 = MockBatch("B2", 2000L, 350.0, 2000)
        // Batch 3 (terbaru): 1.000 pcs @ Rp 400
        val b3 = MockBatch("B3", 3000L, 400.0, 1000)

        val batchList = listOf(b2, b3, b1) // Sengaja diacak urutannya

        // Ambil 1.500 pcs
        val (avgHpp, deficit) = simulateFifoDeduction(batchList, 1500)

        // 1.000 pcs dari B1 (@ Rp 300) = Rp 300.000
        // 500 pcs dari B2 (@ Rp 350) = Rp 175.000
        // Total Modal = Rp 475.000 -> Avg HPP = Rp 475.000 / 1.500 = Rp 316.666...
        assertEquals(0, deficit)
        assertEquals(0, b1.qtyTersisa)
        assertEquals(1500, b2.qtyTersisa)
        assertEquals(1000, b3.qtyTersisa)
        assertEquals(475000.0 / 1500.0, avgHpp, 0.01)
    }

    @Test
    fun testFifoWithDeficitMakeToOrder() {
        val b1 = MockBatch("B1", 1000L, 300.0, 500)
        val (avgHpp, deficit) = simulateFifoDeduction(listOf(b1), 1200)

        // Stok ada 500, butuh 1200 -> defisit 700 pcs untuk diproduksi make-to-order
        assertEquals(0, b1.qtyTersisa)
        assertEquals(700, deficit)
        assertEquals(300.0, avgHpp, 0.01)
    }

    @Test
    fun testBomRecipeHppCalculation() {
        val modalCup = 240.0
        val modalTutup = 75.0
        val modalSablon = 100.0
        val feeMarketing = 20.0
        val ongkirEst = 25.0
        val diskon = 10.0

        val totalHpp = (modalCup + modalTutup + modalSablon + feeMarketing + ongkirEst) - diskon
        assertEquals(450.0, totalHpp, 0.01)

        // Uji margin keuntungan penjualan
        val hargaJual = 650.0
        val labaKotorPerPcs = hargaJual - totalHpp
        val marginPersen = (labaKotorPerPcs / hargaJual) * 100.0

        assertEquals(200.0, labaKotorPerPcs, 0.01)
        assertEquals(30.769, marginPersen, 0.01)
    }

    @Test
    fun testStockMovementsMath() {
        var currentStock = 5000

        // 1. Barang Masuk PO (+2000)
        currentStock += 2000
        assertEquals(7000, currentStock)

        // 2. Pengiriman Invoice (-3000)
        currentStock -= 3000
        assertEquals(4000, currentStock)

        // 3. Retur dari Customer (+500)
        currentStock += 500
        assertEquals(4500, currentStock)

        // 4. Retur ke Supplier Rusak (-200)
        currentStock -= 200
        assertEquals(4300, currentStock)

        // 5. Opname Fisik: fisik tercatat 4250 (selisih -50)
        val stokFisik = 4250
        val selisihOpname = stokFisik - currentStock
        assertEquals(-50, selisihOpname)
        currentStock = stokFisik
        assertEquals(4250, currentStock)
    }
}
