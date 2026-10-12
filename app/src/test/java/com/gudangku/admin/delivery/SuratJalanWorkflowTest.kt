package com.gudangku.admin.delivery

import org.junit.Assert.*
import org.junit.Test

class SuratJalanWorkflowTest {

    data class MockSuratJalan(
        val id: String,
        val invoiceId: String,
        val nomorSuratJalan: String,
        var namaKurir: String? = null,
        var status: String = "TERKIRIM",
        var namaPenerima: String? = null,
        var buktiFotoPath: String? = null,
        var diterimaTanggal: Long? = null
    )

    @Test
    fun testSuratJalanAutoGenerationNumber() {
        fun formatSjNumber(month: Int, year: Int, seq: Int): String {
            val mm = String.format("%02d", month)
            val yy = String.format("%02d", year % 100)
            return "OUT/IPL/$mm/$yy/${String.format("%05d", seq)}"
        }

        val no1 = formatSjNumber(10, 2026, 1)
        assertEquals("OUT/IPL/10/26/00001", no1)

        val no99 = formatSjNumber(10, 2026, 99)
        assertEquals("OUT/IPL/10/26/00099", no99)
    }

    @Test
    fun testSuratJalanDeliveryReceiptWorkflow() {
        val sj = MockSuratJalan(
            id = "SJ-001",
            invoiceId = "INV-001",
            nomorSuratJalan = "OUT/IPL/10/26/00001",
            namaKurir = "Budi (Plat B 1234 CD)"
        )

        assertEquals("TERKIRIM", sj.status)
        assertNull(sj.namaPenerima)

        // Konfirmasi Penerimaan Fisik di Lokasi Customer
        fun confirmReceipt(
            suratJalan: MockSuratJalan,
            namaPenerima: String,
            fotoPath: String?,
            timestamp: Long
        ): Boolean {
            if (namaPenerima.isBlank()) return false
            suratJalan.status = "DITERIMA"
            suratJalan.namaPenerima = namaPenerima.trim()
            suratJalan.buktiFotoPath = fotoPath
            suratJalan.diterimaTanggal = timestamp
            return true
        }

        // 1. Gagal jika nama penerima kosong
        val successEmpty = confirmReceipt(sj, "", null, System.currentTimeMillis())
        assertFalse(successEmpty)
        assertEquals("TERKIRIM", sj.status)

        // 2. Berhasil jika nama penerima diisi
        val now = System.currentTimeMillis()
        val success = confirmReceipt(sj, "Pak Hendra (Manager Store)", "content://media/foto_ttd.jpg", now)
        assertTrue(success)
        assertEquals("DITERIMA", sj.status)
        assertEquals("Pak Hendra (Manager Store)", sj.namaPenerima)
        assertEquals("content://media/foto_ttd.jpg", sj.buktiFotoPath)
        assertEquals(now, sj.diterimaTanggal)
    }
}
