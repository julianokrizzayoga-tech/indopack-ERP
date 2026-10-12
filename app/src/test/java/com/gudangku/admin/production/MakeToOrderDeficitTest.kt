package com.gudangku.admin.production

import org.junit.Assert.*
import org.junit.Test

class MakeToOrderDeficitTest {

    data class DeficitResult(
        val isDeficit: Boolean,
        val defisitQty: Int
    )

    private fun checkDeficit(currentStock: Int, orderedQty: Int): DeficitResult {
        return if (currentStock < orderedQty) {
            val defisit = orderedQty - Math.max(0, currentStock)
            DeficitResult(true, defisit)
        } else {
            DeficitResult(false, 0)
        }
    }

    @Test
    fun testMakeToOrderDeficitTrigger() {
        // Skenario 1: Stok berlebih (10.000), Pesan 2.000 -> Tidak ada defisit
        val res1 = checkDeficit(10_000, 2_000)
        assertFalse(res1.isDeficit)
        assertEquals(0, res1.defisitQty)

        // Skenario 2: Stok pas (5.000), Pesan 5.000 -> Tidak ada defisit
        val res2 = checkDeficit(5_000, 5_000)
        assertFalse(res2.isDeficit)
        assertEquals(0, res2.defisitQty)

        // Skenario 3: Stok kurang (500), Pesan 2.000 -> Defisit 1.500 pcs untuk diproduksi
        val res3 = checkDeficit(500, 2_000)
        assertTrue(res3.isDeficit)
        assertEquals(1_500, res3.defisitQty)

        // Skenario 4: Stok gudang minus (-1.000) karena order sebelumnya, Pesan 3.000 -> Defisit 3.000 pcs penuh
        val res4 = checkDeficit(-1_000, 3_000)
        assertTrue(res4.isDeficit)
        assertEquals(3_000, res4.defisitQty)
    }

    @Test
    fun testProductionTaskUrgencyPriority() {
        fun calculateUrgency(deadlineMillis: Long, currentMillis: Long): String {
            val hoursRemaining = (deadlineMillis - currentMillis) / (1000 * 3600)
            return when {
                hoursRemaining < 0 -> "Kritis - Overdue"
                hoursRemaining <= 12 -> "Mendesak (<= 12 Jam)"
                hoursRemaining <= 24 -> "Prioritas (Hari Ini)"
                else -> "Standar"
            }
        }

        val now = 1770000000000L
        val hour = 3600_000L

        assertEquals("Kritis - Overdue", calculateUrgency(now - (2 * hour), now))
        assertEquals("Mendesak (<= 12 Jam)", calculateUrgency(now + (6 * hour), now))
        assertEquals("Prioritas (Hari Ini)", calculateUrgency(now + (18 * hour), now))
        assertEquals("Standar", calculateUrgency(now + (48 * hour), now))
    }
}
