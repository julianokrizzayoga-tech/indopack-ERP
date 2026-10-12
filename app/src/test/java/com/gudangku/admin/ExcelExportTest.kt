package com.gudangku.admin

import com.gudangku.admin.data.local.entities.CashflowTransactionEntity
import com.gudangku.admin.export.BukuKasRow
import com.gudangku.admin.export.ExcelReportExporter
import com.gudangku.admin.export.MasterKatalogBarangRow
import com.gudangku.admin.utils.ExcelService
import org.junit.Test
import java.io.File
import java.io.FileOutputStream
import java.util.Date

class ExcelExportTest {
    @Test
    fun testExportYellowColor() {
        val testFile = File("test_export_verified.xlsx")
        FileOutputStream(testFile).use { out ->
            val rows = listOf(
                MasterKatalogBarangRow(
                    kodeBarang = "TEST01",
                    namaBarang = "Cup 12oz Indopack",
                    kategori = "CUP",
                    merk = "Indopack",
                    materialBahan = "PP",
                    bottomType = "Flat",
                    model = "Standard",
                    ukuran = "12oz",
                    warna = "Bening",
                    rasioUom = "1:1000",
                    hargaBeli = 300,
                    hargaJual = 500,
                    stokDus = 10,
                    stokPcs = 10000,
                    reorderPoint = 1000,
                    statusStok = "Aman"
                )
            )
            ExcelReportExporter.exportMasterKatalogBarang(rows, out)
        }
        println("File created at: " + testFile.absolutePath)
    }

    @Test
    fun testExportBukuKasYellowColor() {
        val testFile = File("test_buku_kas_verified.xlsx")
        FileOutputStream(testFile).use { out ->
            val rows = mapOf(
                "Juni 2026" to listOf(
                    BukuKasRow(
                        tanggal = Date(),
                        kategori = "Pemasukan",
                        itemKeterangan = "Pelunasan Cup 12oz",
                        akunKas = "BCA Utama",
                        debit = 1500000L,
                        kredit = 0L,
                        saldoBerjalan = 1500000L
                    )
                )
            )
            ExcelReportExporter.exportBukuKas(rows, out)
        }
        println("Buku Kas File created at: " + testFile.absolutePath)
    }
}
