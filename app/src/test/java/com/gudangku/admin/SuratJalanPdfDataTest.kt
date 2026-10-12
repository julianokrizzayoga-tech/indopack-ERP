package com.gudangku.admin

import com.gudangku.admin.pdf.SuratJalanData
import com.gudangku.admin.pdf.SuratJalanItem
import com.gudangku.admin.pdf.SuratJalanItemTutup
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Test

class SuratJalanPdfDataTest {

    @Test
    fun testSuratJalanDataStructure() {
        val tutup = SuratJalanItemTutup(
            kodeBarang = "LID-PET92.5-SIP-BNG",
            keterangan = "SIPPY LID",
            qty = 1000,
            unit = "PCS"
        )

        val item1 = SuratJalanItem(
            kodeBarang = "PET-PET14-F-BNG",
            keterangan = "PET 14 OZ",
            qty = 1000,
            unit = "PCS",
            tutup = tutup
        )

        val data = SuratJalanData(
            nomorSuratJalan = "OUT/IPL/09/26/000147",
            tanggal = "30 September 2026",
            nomorInvoiceRef = "IN/IPL/08/26/291205",
            namaPelanggan = "Frans Pigome",
            namaBisnisPelanggan = "Riodenara",
            alamatPelanggan = "Jl. Cempaka Putih Barat XIX No.10, Jakarta",
            items = listOf(item1),
            catatan = "Mohon dicek jumlah & kondisi barang saat serah terima.",
            kurirSudahDiisi = true,
            namaKurir = "Dedi Supriyadi",
            nomorPolisi = "B 9281 TQV"
        )

        assertEquals("OUT/IPL/09/26/000147", data.nomorSuratJalan)
        assertEquals("30 September 2026", data.tanggal)
        assertEquals("IN/IPL/08/26/291205", data.nomorInvoiceRef)
        assertEquals("Frans Pigome", data.namaPelanggan)
        assertEquals("Riodenara", data.namaBisnisPelanggan)
        assertEquals("Dedi Supriyadi", data.namaKurir)
        assertEquals("B 9281 TQV", data.nomorPolisi)
        assertEquals(1, data.items.size)
        assertNotNull(data.items[0].tutup)
        assertEquals("LID-PET92.5-SIP-BNG", data.items[0].tutup?.kodeBarang)
    }

    @Test
    fun testCourierPlatParsingLogic() {
        val rawKurirWithPlat = "Dedi Supriyadi - Plat: B 9281 TQV"
        val (name, plat) = if (rawKurirWithPlat.contains(" - Plat: ")) {
            val parts = rawKurirWithPlat.split(" - Plat: ")
            parts[0].trim() to parts.getOrNull(1)?.trim()
        } else {
            rawKurirWithPlat.trim() to null
        }

        assertEquals("Dedi Supriyadi", name)
        assertEquals("B 9281 TQV", plat)

        val rawKurirNoPlat = "Dedi Supriyadi"
        val (name2, plat2) = if (rawKurirNoPlat.contains(" - Plat: ")) {
            val parts = rawKurirNoPlat.split(" - Plat: ")
            parts[0].trim() to parts.getOrNull(1)?.trim()
        } else {
            rawKurirNoPlat.trim() to null
        }

        assertEquals("Dedi Supriyadi", name2)
        assertNull(plat2)
    }
}
