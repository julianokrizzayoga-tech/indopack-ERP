package com.gudangku.admin.ui

import androidx.compose.ui.test.*
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.test.ext.junit.runners.AndroidJUnit4
import com.gudangku.admin.data.local.entities.InvoiceEntity
import com.gudangku.admin.data.local.entities.SuratJalanEntity
import com.gudangku.admin.data.repository.InvoiceWithDetails
import com.gudangku.admin.ui.screens.suratjalan.IsiKurirDialog
import com.gudangku.admin.ui.screens.suratjalan.KonfirmasiTerimaBarangDialog
import org.junit.Assert.*
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

@RunWith(AndroidJUnit4::class)
class SuratJalanDialogComposeUiTest {

    @get:Rule
    val composeTestRule = createComposeRule()

    @Test
    fun testIsiKurirDialogInputAndButtons() {
        var dismissed = false
        var savedKurir = ""
        var savedNopol: String? = null

        val mockSj = SuratJalanEntity(
            id = "SJ-TEST-1",
            nomorSuratJalan = "OUT/IPL/10/26/00001",
            invoiceId = "INV-001",
            tanggal = "2026-10-06"
        )

        composeTestRule.setContent {
            IsiKurirDialog(
                suratJalan = mockSj,
                onDismiss = { dismissed = true },
                onSave = { kurir, nopol, _ ->
                    savedKurir = kurir
                    savedNopol = nopol
                }
            )
        }

        // 1. Verifikasi header dialog muncul
        composeTestRule.onNodeWithText("Lengkapi Info Kurir").assertIsDisplayed()
        composeTestRule.onNodeWithText("OUT/IPL/10/26/00001").assertIsDisplayed()

        // 2. Input nama kurir
        composeTestRule.onNodeWithText("Nama Pengangkut / Kurir *")
            .performTextInput("Budi Santoso")

        // 3. Input nomor plat
        composeTestRule.onNodeWithText("Nomor Kendaraan / Plat (Opsional)")
            .performTextInput("B 9876 XYZ")

        // 4. Klik tombol Simpan
        composeTestRule.onNodeWithText("Simpan").performClick()

        assertEquals("Budi Santoso", savedKurir)
        assertEquals("B 9876 XYZ", savedNopol)
    }

    @Test
    fun testKonfirmasiTerimaBarangDialogCodCheckboxAndSubmit() {
        var confirmedName = ""
        var confirmedCod = false

        val mockSj = SuratJalanEntity(
            id = "SJ-TEST-2",
            nomorSuratJalan = "OUT/IPL/10/26/00002",
            invoiceId = "INV-002",
            tanggal = "2026-10-06"
        )

        val mockInv = InvoiceEntity(
            id = "INV-002",
            nomorInvoice = "INV/IPL/10/26/0002",
            tanggal = "2026-10-06",
            customerId = "CUST-01",
            subtotal = 5000000.0,
            totalAkhir = 5000000.0,
            paymentTerms = "DP_COD",
            remainingAmount = 3000000.0
        )

        val mockDetails = InvoiceWithDetails(
            invoice = mockInv,
            customer = null,
            items = emptyList(),
            payments = emptyList(),
            suratJalan = mockSj,
            totalPaid = 2000000.0,
            remainingBalance = 3000000.0,
            paymentStatus = "DP"
        )

        composeTestRule.setContent {
            KonfirmasiTerimaBarangDialog(
                suratJalan = mockSj,
                invDetails = mockDetails,
                onDismiss = {},
                onConfirm = { nama, _, cod ->
                    confirmedName = nama
                    confirmedCod = cod
                }
            )
        }

        // 1. Verifikasi Dialog & Info Syarat Pembayaran
        composeTestRule.onNodeWithText("Konfirmasi Terima Barang").assertIsDisplayed()
        composeTestRule.onNodeWithText("OUT/IPL/10/26/00002").assertIsDisplayed()

        // 2. Input Nama Penerima
        composeTestRule.onNodeWithText("Nama Penerima di Lokasi *")
            .performTextInput("Pak Anton")

        // 3. Verifikasi opsi COD muncul dan toggle checkbox
        composeTestRule.onNodeWithText("Pelunasan COD di Tempat").assertIsDisplayed()

        // 4. Klik tombol Konfirmasi
        composeTestRule.onNodeWithText("Konfirmasi").performClick()

        assertEquals("Pak Anton", confirmedName)
        assertTrue(confirmedCod)
    }
}
