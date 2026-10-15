package com.gudangku.admin

import com.gudangku.admin.ui.theme.StitchDesignTokens
import com.gudangku.admin.ui.theme.StitchOption
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class SablonColorOptionTest {

    private val awal = listOf(
        StitchOption(nama = "Hitam", hexColor = "#000000"),
        StitchOption(nama = "Biru", hexColor = "#1D4ED8", isActive = false)
    )

    @Test
    fun newColorIsAppendedActive() {
        val hasil = StitchDesignTokens.withColor(awal, "  Biru Navy ", "#1D4ED8")
        assertEquals(3, hasil.size)
        assertEquals(StitchOption(nama = "Biru Navy", isActive = true, hexColor = "#1D4ED8"), hasil.last())
    }

    @Test
    fun existingNameIsReactivatedNotDuplicated() {
        val hasil = StitchDesignTokens.withColor(awal, "biru", "#FFFFFF")
        assertEquals(2, hasil.size)
        assertTrue(hasil[1].isActive)
        assertEquals("#1D4ED8", hasil[1].hexColor) // warna lama tetap
    }
}
