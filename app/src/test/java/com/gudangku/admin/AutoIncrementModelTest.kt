package com.gudangku.admin

import org.junit.Assert.assertEquals
import org.junit.Test

class AutoIncrementModelTest {

    // Simulasi fungsi generateNextModelNumber seperti di IndopackRepository
    private fun generateNextModelNumber(existingModels: List<String>, kategori: String): String {
        val prefix = if (kategori.equals("TUTUP", ignoreCase = true)) "L" else "C"
        val maxNum = existingModels.mapNotNull { model ->
            model.trimStart { !it.isDigit() }
                .trimEnd { !it.isDigit() }
                .toIntOrNull()
                ?: model.filter { it.isDigit() }.toIntOrNull()
        }.maxOrNull() ?: 0

        val nextNum = maxNum + 1
        return "$prefix${nextNum.toString().padStart(3, '0')}"
    }

    @Test
    fun testAutoIncrementModelNumber_CollisionPrevention() {
        // Test Kasus 1: Belum ada produk dengan kombinasi Material + Ukuran sama
        val modelsBefore: List<String> = emptyList()
        val item1Model = generateNextModelNumber(modelsBefore, "BODY")
        assertEquals("C001", item1Model)

        // Simpan item 1 dengan model "C001"
        val modelsAfterItem1 = listOf("C001")

        // Test Kasus 2: Produk kedua dengan Material + Ukuran yang SAMA (misal PP 22 OZ Flat Cup vs PP 22 OZ Oval Cup)
        val item2Model = generateNextModelNumber(modelsAfterItem1, "BODY")
        // HARUS menghasilkan C002, BUKAN collision C001!
        assertEquals("C002", item2Model)

        // Test Kasus 3: Produk ketiga dengan kombinasi yang sama lagi
        val modelsAfterItem2 = listOf("C001", "C002")
        val item3Model = generateNextModelNumber(modelsAfterItem2, "BODY")
        assertEquals("C003", item3Model)

        // Test Kasus 4: Kategori TUTUP (LID)
        val lidModels = listOf("L001", "L002", "L005")
        val nextLidModel = generateNextModelNumber(lidModels, "TUTUP")
        assertEquals("L006", nextLidModel)
    }
}
