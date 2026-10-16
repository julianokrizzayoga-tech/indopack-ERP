package com.gudangku.admin

import com.gudangku.admin.data.local.entities.CustomerEntity
import com.gudangku.admin.data.local.entities.InvoiceEntity
import com.gudangku.admin.data.local.entities.InvoiceItemEntity
import com.gudangku.admin.data.repository.InvoiceWithDetails
import com.gudangku.admin.utils.PenawaranHarga
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class PenawaranHargaTest {

    private fun details() = InvoiceWithDetails(
        invoice = InvoiceEntity(
            id = "D1", nomorInvoice = "INV/IPL/10/26/0012", tanggal = "15/10/2026", customerId = "C1",
            subtotal = 1_450_000.0, totalAkhir = 1_450_000.0, downPayment = 725_000.0,
            deadlineTanggal = "19/10/2026", statusApproval = "Draft", catatan = "Pengerjaan 3-4 hari."
        ),
        customer = CustomerEntity(id = "C1", namaCustomer = "Toni", namaBisnis = "Kopi Jowkowee", phone = "0812-3456-789"),
        items = listOf(
            InvoiceItemEntity(id = "1", invoiceId = "D1", no = 1, kodeBarang = "CUP", namaBarang = "PP Inject 12 oz", qty = 1000, hargaSatuan = 1300.0, subtotal = 1_300_000.0, printSablon = "Sablon 1 Warna", warnaSablon = "Hitam", pairedKodeBarang = "LID"),
            InvoiceItemEntity(id = "2", invoiceId = "D1", no = 2, kodeBarang = "LID", namaBarang = "Cap Flip", qty = 1000, hargaSatuan = 150.0, subtotal = 150_000.0, itemType = "TUTUP")
        ),
        payments = emptyList(), suratJalan = null, totalPaid = 0.0, remainingBalance = 1_450_000.0, paymentStatus = "Belum Bayar"
    )

    @Test
    fun lidIsListedUnderItsCupNotAsSeparateItem() {
        val pesan = PenawaranHarga.buildPesan(details(), "22/10/2026")
        assertTrue(pesan.contains("1. PP Inject 12 oz"))
        assertTrue(pesan.contains("+ Tutup Cap Flip"))
        assertFalse(pesan.contains("2. Cap Flip"))
        assertTrue(pesan.contains("Sablon: Sablon 1 Warna (Hitam)"))
        assertTrue(pesan.contains("Penawaran berlaku sampai 22/10/2026."))
        assertTrue(pesan.contains("1. Pengerjaan 3-4 hari."))
    }

    @Test
    fun reminderSaysOverdueAndWhereToTransfer() {
        val rek = com.gudangku.admin.utils.PengingatTagihan.Rekening("BCA", "0450940534", "ANDRIANSYAH")
        val lewat = com.gudangku.admin.utils.PengingatTagihan.pesanPengingat("Toni", "INV-1", 725_000.0, "2026-10-10", "2026-10-16", rek)
        assertTrue(lewat.contains("sudah melewati jatuh tempo 2026-10-10"))
        assertTrue(lewat.contains("BCA 0450940534 a.n. ANDRIANSYAH"))
        val belum = com.gudangku.admin.utils.PengingatTagihan.pesanPengingat("Toni", "INV-1", 725_000.0, "2026-10-20", "2026-10-16", null)
        assertTrue(belum.contains(", jatuh tempo 2026-10-20."))
        assertFalse(belum.contains("ditransfer"))
    }

    @Test
    fun statementListsOpenInvoicesAndTotal() {
        val rekap = com.gudangku.admin.utils.PengingatTagihan.pesanRekap(
            "Kopi Jowkowee",
            listOf(Triple("INV-1", "01/10/2026", 500_000.0), Triple("INV-2", "05/10/2026", 250_000.0)),
            null
        )
        assertTrue(rekap.contains("2. INV-2 (05/10/2026)"))
        assertTrue(rekap.contains("Total belum dibayar: Rp 750.000") || rekap.contains("Total belum dibayar: Rp750.000"))
    }

    @Test
    fun phoneIsNormalisedForWa() {
        assertEquals("628123456789", PenawaranHarga.normalisasiNomor("0812-3456-789"))
        assertEquals("628123", PenawaranHarga.normalisasiNomor("8123"))
        assertEquals("", PenawaranHarga.normalisasiNomor(null))
    }
}
