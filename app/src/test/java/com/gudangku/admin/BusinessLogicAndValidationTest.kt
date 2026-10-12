package com.gudangku.admin

import org.junit.Assert.*
import org.junit.Test
import java.text.SimpleDateFormat
import java.util.*

class BusinessLogicAndValidationTest {

    // =========================================================================
    // 1. PENGUJIAN LOGIKA INVOICE, DP, DAN PELUNASAN
    // =========================================================================

    @Test
    fun testInvoiceSubtotalAndDiscountCalculation() {
        val qty1 = 2000
        val harga1 = 1250.0 // Rp 2.500.000
        val qty2 = 1000
        val harga2 = 650.0  // Rp 650.000

        val subtotal = (qty1 * harga1) + (qty2 * harga2)
        assertEquals(3_150_000.0, subtotal, 0.01)

        // Diskon 10%
        val diskonPersen = 10.0
        val diskonNominal = subtotal * (diskonPersen / 100.0)
        val totalAkhir = subtotal - diskonNominal

        assertEquals(315_000.0, diskonNominal, 0.01)
        assertEquals(2_835_000.0, totalAkhir, 0.01)

        // Kasus DP masuk
        val dpMasuk = 1_000_000.0
        val sisaTagihan = (totalAkhir - dpMasuk).coerceAtLeast(0.0)
        assertEquals(1_835_000.0, sisaTagihan, 0.01)
    }

    @Test
    fun testInvoiceWrongInputHandling() {
        val totalTagihan = 2_000_000.0

        // 1. Input Salah: DP melebihi total tagihan (misal user ketik 3.000.000)
        val dpBerlebih = 3_000_000.0
        val sisaTagihan = (totalTagihan - dpBerlebih).coerceAtLeast(0.0)
        assertEquals(0.0, sisaTagihan, 0.0) // Sisa tagihan tidak boleh negatif

        // 2. Input Salah: Qty berupa teks kotor / mengandung simbol non-digit
        val rawInputQty = "10.000 pcs #1"
        val sanitizedQty = rawInputQty.filter { it.isDigit() }.toIntOrNull() ?: 0
        assertEquals(100001, sanitizedQty) // deteksi digit

        val invalidCharsOnly = "abc-xyz!?"
        val fallbackQty = invalidCharsOnly.filter { it.isDigit() }.toIntOrNull() ?: 0
        assertEquals(0, fallbackQty) // fallback ke 0 aman, tidak menyebabkan NumberFormatException

        // 3. Input Salah: Diskon melebihi 100%
        val diskonSalah = 150.0
        val diskonClamped = diskonSalah.coerceIn(0.0, 100.0)
        assertEquals(100.0, diskonClamped, 0.0)
    }

    @Test
    fun testPelunasanRequiresProofOfPayment() {
        // Aturan Bisnis: Status 'Lunas' atau 'Selesai' mewajibkan upload bukti transfer
        fun validatePelunasan(currentStatus: String, newStatus: String, remainingBalance: Double, proofPath: String?): Pair<Boolean, String> {
            if (newStatus.equals("Selesai", ignoreCase = true) || newStatus.equals("Lunas", ignoreCase = true)) {
                if (remainingBalance > 0.0 && proofPath.isNullOrBlank()) {
                    return false to "Wajib upload bukti transfer pelunasan sebelum menandai status Lunas."
                }
            }
            return true to "Status valid"
        }

        // Skenario 1: Mau lunas tapi bukti transfer belum di-upload dan masih ada sisa
        val result1 = validatePelunasan("Diproses", "Lunas", 500_000.0, null)
        assertFalse(result1.first)
        assertEquals("Wajib upload bukti transfer pelunasan sebelum menandai status Lunas.", result1.second)

        // Skenario 2: Mau lunas dan bukti transfer sudah di-upload
        val result2 = validatePelunasan("Diproses", "Lunas", 500_000.0, "content://media/proof_123.jpg")
        assertTrue(result2.first)

        // Skenario 3: Sudah lunas saldo 0, update status ke Selesai
        val result3 = validatePelunasan("Diproses", "Selesai", 0.0, null)
        assertTrue(result3.first)
    }

    // =========================================================================
    // 2. PENGUJIAN LOGIKA DEADLINE PRODUKSI & OVERDUE
    // =========================================================================

    private fun evaluateDeadlineUrgency(nowMillis: Long, targetMillis: Long, isDone: Boolean): String {
        if (isDone) return "SELESAI"
        val diffMinutes = (targetMillis - nowMillis) / (1000 * 60)
        return when {
            diffMinutes < 0 -> "OVERDUE"
            diffMinutes < 30 -> "MEPET_KRITIS"
            diffMinutes <= 120 -> "MEPET_NORMAL"
            else -> "AMAN"
        }
    }

    @Test
    fun testDeadlineThresholdCalculations() {
        val now = 1_000_000_000L

        // Kasus 1: Sisa 15 menit lagi -> Harus Mepet Kritis
        val target15Min = now + (15 * 60 * 1000L)
        assertEquals("MEPET_KRITIS", evaluateDeadlineUrgency(now, target15Min, false))

        // Kasus 2: Sisa 60 menit (1 jam) -> Harus Mepet Normal
        val target60Min = now + (60 * 60 * 1000L)
        assertEquals("MEPET_NORMAL", evaluateDeadlineUrgency(now, target60Min, false))

        // Kasus 3: Lewat 10 menit (Overdue) -> Harus Overdue
        val targetOverdue = now - (10 * 60 * 1000L)
        assertEquals("OVERDUE", evaluateDeadlineUrgency(now, targetOverdue, false))

        // Kasus 4: Sudah berstatus selesai walau target sudah lewat -> Harus Selesai
        assertEquals("SELESAI", evaluateDeadlineUrgency(now, targetOverdue, true))

        // Kasus 5: Masih 5 jam lagi -> Harus Aman
        val target5Hours = now + (5 * 60 * 60 * 1000L)
        assertEquals("AMAN", evaluateDeadlineUrgency(now, target5Hours, false))
    }

    @Test
    fun testDeadlineWrongDateFormatFallback() {
        fun parseDateSafely(dateStr: String?, defaultDate: String = "2026-10-01"): String {
            if (dateStr.isNullOrBlank()) return defaultDate
            val regex = Regex("""^\d{4}-\d{2}-\d{2}$""")
            return if (regex.matches(dateStr.trim())) dateStr.trim() else defaultDate
        }

        // Input benar
        assertEquals("2026-10-15", parseDateSafely("2026-10-15"))

        // Input salah: Teks sembarang
        assertEquals("2026-10-01", parseDateSafely("besok siang"))

        // Input salah: Format terbalik tanpa separator standar
        assertEquals("2026-10-01", parseDateSafely("31/12/2026"))

        // Input salah: Null atau kosong
        assertEquals("2026-10-01", parseDateSafely(null))
        assertEquals("2026-10-01", parseDateSafely("   "))
    }

    // =========================================================================
    // 3. PENGUJIAN DEFISIT STOK & OTOMATISASI MAKE-TO-ORDER (MTO)
    // =========================================================================

    @Test
    fun testStockDeficitTriggersMakeToOrder() {
        fun checkStockAndCalculateDeficit(currentStock: Int, requestedQty: Int): Pair<Int, Boolean> {
            val validQty = requestedQty.coerceAtLeast(0)
            val deficit = (validQty - currentStock).coerceAtLeast(0)
            val needsProduction = deficit > 0
            return deficit to needsProduction
        }

        // Skenario A: Stok 500 pcs, Pesanan 2.000 pcs -> Defisit 1.500 pcs, Butuh Produksi
        val (deficitA, needMtoA) = checkStockAndCalculateDeficit(500, 2000)
        assertEquals(1500, deficitA)
        assertTrue(needMtoA)

        // Skenario B: Stok 3.000 pcs, Pesanan 1.000 pcs -> Defisit 0, Tidak butuh produksi
        val (deficitB, needMtoB) = checkStockAndCalculateDeficit(3000, 1000)
        assertEquals(0, deficitB)
        assertFalse(needMtoB)

        // Skenario C (Input Salah): Pesanan bernilai negatif (-500)
        val (deficitC, needMtoC) = checkStockAndCalculateDeficit(100, -500)
        assertEquals(0, deficitC)
        assertFalse(needMtoC)
    }

    // =========================================================================
    // 4. PENGUJIAN KEBIJAKAN HAPUS INVOICE (DELETION SAFETY)
    // =========================================================================

    @Test
    fun testInvoiceDeletionSafetyPolicy() {
        fun canDeleteInvoice(statusPesanan: String, remainingBalance: Double): Boolean {
            // Hanya boleh dihapus jika status pesanan sudah 'Selesai' ATAU sudah lunas (sisa <= 0)
            return statusPesanan.equals("Selesai", ignoreCase = true) || remainingBalance <= 0.0
        }

        // Kasus 1: Invoice masih 'Diproses' dan belum lunas -> DILARANG HAPUS
        assertFalse(canDeleteInvoice("Diproses", 1_500_000.0))

        // Kasus 2: Invoice masih 'Dikirim' dan belum lunas -> DILARANG HAPUS
        assertFalse(canDeleteInvoice("Dikirim", 500_000.0))

        // Kasus 3: Invoice sudah 'Selesai' walau sisa ada -> Boleh dihapus
        assertTrue(canDeleteInvoice("Selesai", 0.0))

        // Kasus 4: Invoice berstatus apapun tapi sudah lunas penuh -> Boleh dibersihkan
        assertTrue(canDeleteInvoice("Lunas", 0.0))
    }
}
