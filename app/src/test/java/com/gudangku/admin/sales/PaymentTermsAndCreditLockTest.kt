package com.gudangku.admin.sales

import org.junit.Assert.*
import org.junit.Test
import java.util.Calendar

class PaymentTermsAndCreditLockTest {

    private fun calculateDueDate(receivedDateMillis: Long, paymentTerms: String): Long {
        val daysToAdd = when (paymentTerms) {
            "TEMPO_7" -> 7
            "TEMPO_14" -> 14
            "TEMPO_30" -> 30
            else -> 0
        }
        return if (daysToAdd > 0) {
            val cal = Calendar.getInstance()
            cal.timeInMillis = receivedDateMillis
            cal.add(Calendar.DAY_OF_YEAR, daysToAdd)
            cal.timeInMillis
        } else {
            receivedDateMillis
        }
    }

    @Test
    fun testPaymentTermsDueDateCalculation() {
        val receivedDateMillis = 1770000000000L // arbitrary fixed date

        // CASH: jatuh tempo sama dengan hari serah terima
        assertEquals(receivedDateMillis, calculateDueDate(receivedDateMillis, "CASH"))

        // DP_COD: jatuh tempo saat barang tiba
        assertEquals(receivedDateMillis, calculateDueDate(receivedDateMillis, "DP_COD"))

        // TEMPO 7 Hari
        val cal7 = Calendar.getInstance().apply {
            timeInMillis = receivedDateMillis
            add(Calendar.DAY_OF_YEAR, 7)
        }
        assertEquals(cal7.timeInMillis, calculateDueDate(receivedDateMillis, "TEMPO_7"))

        // TEMPO 14 Hari
        val cal14 = Calendar.getInstance().apply {
            timeInMillis = receivedDateMillis
            add(Calendar.DAY_OF_YEAR, 14)
        }
        assertEquals(cal14.timeInMillis, calculateDueDate(receivedDateMillis, "TEMPO_14"))

        // TEMPO 30 Hari
        val cal30 = Calendar.getInstance().apply {
            timeInMillis = receivedDateMillis
            add(Calendar.DAY_OF_YEAR, 30)
        }
        assertEquals(cal30.timeInMillis, calculateDueDate(receivedDateMillis, "TEMPO_30"))
    }

    @Test
    fun testRemainingAmountCalculation() {
        val grandTotal = 5_000_000.0

        // 1. CASH Full Payment
        val dpCash = 5_000_000.0
        val sisaCash = (grandTotal - dpCash).coerceAtLeast(0.0)
        assertEquals(0.0, sisaCash, 0.0)

        // 2. DP_COD (DP 2.000.000, sisa 3.000.000)
        val dpCod = 2_000_000.0
        val sisaCod = (grandTotal - dpCod).coerceAtLeast(0.0)
        assertEquals(3_000_000.0, sisaCod, 0.0)

        // 3. Pelunasan COD saat terima barang
        val codBayarKurir = 3_000_000.0
        val sisaAkhirCod = (sisaCod - codBayarKurir).coerceAtLeast(0.0)
        assertEquals(0.0, sisaAkhirCod, 0.0)
    }

    @Test
    fun testCreditLockLogic() {
        data class MockInvoice(
            val id: String,
            val remainingAmount: Double,
            val dueDateMillis: Long?
        )

        val now = System.currentTimeMillis()
        val oneDayMillis = 86_400_000L

        // Skenario 1: Customer punya invoice tempo yang sudah lewat dueDate dan belum lunas
        val overdueInv = MockInvoice("INV-01", 1_500_000.0, now - (3 * oneDayMillis))
        val currentInvoices = listOf(overdueInv)

        val hasOverdue = currentInvoices.any {
            it.remainingAmount > 0.0 && it.dueDateMillis != null && it.dueDateMillis < now
        }
        assertTrue("Customer wajib kena Credit Lock jika ada invoice overdue", hasOverdue)

        // Skenario 2: Customer bayar lunas invoice overdue
        val paidInv = overdueInv.copy(remainingAmount = 0.0)
        val afterPaymentInvoices = listOf(paidInv)

        val hasOverdueAfterPay = afterPaymentInvoices.any {
            it.remainingAmount > 0.0 && it.dueDateMillis != null && it.dueDateMillis < now
        }
        assertFalse("Credit Lock wajib terbuka jika sudah lunas", hasOverdueAfterPay)
    }

    @Test
    fun testHardMoqValidation() {
        fun validateMoq(qty: Int): Boolean = qty >= 1000

        assertTrue(validateMoq(1000))
        assertTrue(validateMoq(2500))
        assertFalse(validateMoq(999))
        assertFalse(validateMoq(500))
        assertFalse(validateMoq(0))
    }
}
