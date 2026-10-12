package com.gudangku.admin

import com.gudangku.admin.data.local.entities.ProductEntity
import com.gudangku.admin.utils.OcrSuratJalanHelper
import org.junit.Assert.*
import org.junit.Test

class OcrSuratJalanParsingTest {

    @Test
    fun testRealWorldSupplierDocumentParsing() {
        val sampleInvoiceOcrText = """
            Triguna Jaya Sentosa
            INVOICE / FAKTUR
            DATE : 16-08-2026
            No. INV: INV2608046706
            PO. No: -
            No. SJ: SJ2608046706
            ORDER PROSES
            Ambil Sendiri
            Pemesan: Andriansyah (16287872561311)
            Penerima: Andriansyah (+6287872561311)
            perumahan puri pasundan 1 blok b no 5, Jl. Panadegan, Sukamantri
            Kec. Ps. Kemis, Kabupaten Tangerang, Banten 15560
            
            No Description Qty UOM Harga Amount PxLxT Kubik
            1 Cup Injection 500ml 16oz Dus 500pcs Thinwall Cup Injection Rata Transparan Halal Tinggi 13.5cm qty (L2109T14H9B14-d5) 1 DUS 323.642 323.642 46x40.5x36 0.07
            2 Tutup Cup Injection Sambung Dus 500pcs Semua Ukuran Transparan Halal qty (L2430T8H10B7-d17) 1 DUS 121.596 121.596 47x19x29 0.03
            
            Sub Total 2
            Disc 0.5% (2.226)
            Total Bayar 443.012
            Terbilang: Empat Ratus Empat Puluh Tiga Ribu
            BCA 3113001573
            TRIGUNA JAYA SENTOSA
        """.trimIndent()

        val mockProducts = listOf(
            ProductEntity(
                kodeBarang = "CUP-INJ-16OZ",
                namaBarang = "Cup Injection 16oz PP",
                kategori = "CUP",
                material = "PP Injection",
                warna = "Transparan",
                bottomType = "Flat",
                merk = "Triguna",
                ukuran = "16 oz",
                hargaBeli = 650.0,
                hargaJual = 800.0,
                stockQty = 5000,
                reorderPoint = 1000,
                uomDusToPcs = 500
            ),
            ProductEntity(
                kodeBarang = "LID-INJ-SMP",
                namaBarang = "Tutup Cup Injection Sambung",
                kategori = "TUTUP",
                material = "PP",
                warna = "Transparan",
                bottomType = "Flat",
                merk = "Triguna",
                ukuran = "Universal",
                hargaBeli = 250.0,
                hargaJual = 350.0,
                stockQty = 5000,
                reorderPoint = 1000,
                uomDusToPcs = 500
            )
        )

        val result = OcrSuratJalanHelper.processExtractedText(sampleInvoiceOcrText, mockProducts)

        // 1. Verifikasi Metadata Dokumen
        assertEquals("SJ2608046706", result.nomorSuratJalan)
        assertTrue(result.supplierName?.contains("Triguna Jaya Sentosa", ignoreCase = true) == true)
        assertEquals("16-08-2026", result.tanggal)

        // 2. Verifikasi Baris Item
        assertEquals(2, result.detectedLines.size)

        // Baris 1: Cup Injection 500ml 16oz
        val cupLine = result.detectedLines[0]
        assertEquals(1, cupLine.detectedQty)
        assertEquals("Dus", cupLine.detectedUom)
        assertEquals(500, cupLine.isiPerDus)
        assertEquals(323642.0, cupLine.hargaBeliPerDus ?: 0.0, 0.01)
        assertEquals(647.28, cupLine.hargaBeli, 0.1) // 323642 / 500 = 647.28
        assertEquals("CUP-INJ-16OZ", cupLine.matchedKodeBarang)

        // Baris 2: Tutup Cup Injection Sambung
        val lidLine = result.detectedLines[1]
        assertEquals(1, lidLine.detectedQty)
        assertEquals("Dus", lidLine.detectedUom)
        assertEquals(500, lidLine.isiPerDus)
        assertEquals(121596.0, lidLine.hargaBeliPerDus ?: 0.0, 0.01)
        assertEquals(243.19, lidLine.hargaBeli, 0.1) // 121596 / 500 = 243.19
        assertEquals("LID-INJ-SMP", lidLine.matchedKodeBarang)
    }
}
