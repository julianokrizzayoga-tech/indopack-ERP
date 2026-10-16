package com.gudangku.admin

import com.gudangku.admin.utils.OcrReceiptHelper
import org.junit.Assert.assertEquals
import org.junit.Test

class OcrReceiptParserTest {

    @Test
    fun parsesIndonesianAndMbankingNumberFormats() {
        assertEquals(2_175_000.0, OcrReceiptHelper.parseAngkaRupiah("2.175.000,00")!!, 0.001)
        assertEquals(2_175_000.0, OcrReceiptHelper.parseAngkaRupiah("2,175,000.00")!!, 0.001)
        assertEquals(150_000.0, OcrReceiptHelper.parseAngkaRupiah("150.000")!!, 0.001)
        assertEquals(150_000.0, OcrReceiptHelper.parseAngkaRupiah("150,000")!!, 0.001)
    }

    @Test
    fun readsNominalAndBankFromBcaMobileText() {
        val teks = """
            Transfer Berhasil
            BCA mobile
            IDR 2,175,000.00
            16/10/2026 14:22
            Ref: ABC123456789
        """.trimIndent()
        val hasil = OcrReceiptHelper.parseExtractedText(teks)
        assertEquals(2_175_000.0, hasil.nominal!!, 0.001)
        assertEquals("Transfer Bank BCA", hasil.bankName)
    }
}
