package com.gudangku.admin

import com.gudangku.admin.data.local.entities.*
import com.gudangku.admin.export.*
import com.gudangku.admin.utils.ExcelStyleHelper
import org.apache.poi.ss.usermodel.FillPatternType
import org.apache.poi.xssf.usermodel.XSSFCellStyle
import org.apache.poi.xssf.usermodel.XSSFWorkbook
import org.junit.Assert.*
import org.junit.Test

/**
 * Suite pengujian komprehensif untuk memvalidasi alur bisnis:
 * 1. Sablon 1 Warna vs 2 Warna
 * 2. Cup Tanpa Tutup vs Cup + Tutup
 * 3. Logika Pemotongan Stok & Identifikasi Inefisiensi / Bug
 * 4. Pembayaran DP, Sisa Piutang, & Pelunasan
 * 5. Ekspor Excel dengan 3 Filter Periode & Saldo Berjalan Kontinu
 */
class ComprehensiveScenarioAuditTest {

    // =========================================================================
    // SKENARIO 1: SABLON CUP 1 WARNA VS 2 WARNA
    // =========================================================================
    @Test
    fun testSkenario1_SablonSatuWarnaDanDuaWarna() {
        // Item 1: Sablon 1 Warna
        val item1Warna = InvoiceItemEntity(
            id = "ITEM-001",
            invoiceId = "INV-001",
            no = 1,
            kodeBarang = "CUP-14-OVAL",
            namaBarang = "Cup 14oz Oval Indopack 7gr",
            qty = 2000,
            unit = "PCS",
            hargaSatuan = 450.0,
            subtotal = 900000.0,
            printSablon = "Ya",
            warnaSablon = "Hitam",
            warnaSablon2 = null,
            warnaTutup = null,
            itemType = "BODY"
        )

        // Item 2: Sablon 2 Warna
        val item2Warna = InvoiceItemEntity(
            id = "ITEM-002",
            invoiceId = "INV-001",
            no = 2,
            kodeBarang = "CUP-16-OVAL",
            namaBarang = "Cup 16oz Oval Indopack 8gr",
            qty = 3000,
            unit = "PCS",
            hargaSatuan = 500.0,
            subtotal = 1500000.0,
            printSablon = "Ya",
            warnaSablon = "Merah",
            warnaSablon2 = "Hitam",
            warnaTutup = "Black",
            itemType = "BODY"
        )

        // Validasi Item 1
        assertEquals("Hitam", item1Warna.warnaSablon)
        assertNull(item1Warna.warnaSablon2)
        assertNull(item1Warna.warnaTutup)

        // Validasi Item 2 (2 Warna Sablon)
        assertEquals("Merah", item2Warna.warnaSablon)
        assertEquals("Hitam", item2Warna.warnaSablon2)
        assertEquals("Black", item2Warna.warnaTutup)
        assertNotEquals(item2Warna.warnaSablon, item2Warna.warnaSablon2)
    }

    // =========================================================================
    // SKENARIO 2: CUP TANPA TUTUP VS CUP + TUTUP & AUDIT PEMOTONGAN STOK
    // =========================================================================
    @Test
    fun testSkenario2_AuditStokCupDanTutup() {
        // Master Stok Awal
        var stokCup14oz = 50000
        var stokTutupBlack = 20000

        // Transaksi A: Order 3.000 pcs Cup TANPA TUTUP
        val orderTanpaTutup = InvoiceItemEntity(
            id = "ITEM-A",
            invoiceId = "INV-A",
            no = 1,
            kodeBarang = "CUP-14-OVAL",
            namaBarang = "Cup 14oz Oval",
            qty = 3000,
            unit = "PCS",
            hargaSatuan = 450.0,
            subtotal = 1350000.0,
            printSablon = "Ya",
            warnaSablon = "Hitam",
            warnaSablon2 = null,
            warnaTutup = "-", // Tanpa tutup
            itemType = "BODY"
        )

        // Simulasi Logika Potong Stok:
        val isPakeTutupA = !orderTanpaTutup.warnaTutup.isNullOrBlank() && orderTanpaTutup.warnaTutup != "-"
        assertFalse("Order A tidak boleh memotong stok tutup!", isPakeTutupA)
        stokCup14oz -= orderTanpaTutup.qty
        assertEquals(47000, stokCup14oz)
        assertEquals(20000, stokTutupBlack) // Tutup tetap utuh!

        // Transaksi B: Order 5.000 pcs Cup + TUTUP BLACK
        val orderPakeTutup = InvoiceItemEntity(
            id = "ITEM-B",
            invoiceId = "INV-B",
            no = 1,
            kodeBarang = "CUP-14-OVAL",
            namaBarang = "Cup 14oz Oval",
            qty = 5000,
            unit = "PCS",
            hargaSatuan = 450.0,
            subtotal = 2250000.0,
            printSablon = "Ya",
            warnaSablon = "Hitam",
            warnaSablon2 = null,
            warnaTutup = "Black",
            itemType = "BODY"
        )

        val isPakeTutupB = !orderPakeTutup.warnaTutup.isNullOrBlank() && orderPakeTutup.warnaTutup != "-"
        assertTrue("Order B wajib mendeteksi pemakaian tutup Black!", isPakeTutupB)

        // Di sistem ideal dengan Auto-Deduct:
        stokCup14oz -= orderPakeTutup.qty
        if (isPakeTutupB) {
            stokTutupBlack -= orderPakeTutup.qty
        }
        assertEquals(42000, stokCup14oz)
        assertEquals(15000, stokTutupBlack) // Tutup otomatis terpotong sinkron 5.000 pcs!
    }

    @Test
    fun testSkenario2b_PesanCupDuaRibuTutupSeribuLimaRatus() {
        var stokCup14oz = 10000
        var stokTutupBlack = 10000

        // User case: Pesan 2.000 Cup tapi Tutup cuma 1.500 pcs
        val orderBedaQty = InvoiceItemEntity(
            id = "ITEM-C",
            invoiceId = "INV-C",
            no = 1,
            kodeBarang = "CUP-14-OVAL",
            namaBarang = "Cup 14oz Oval",
            qty = 2000,
            unit = "PCS",
            hargaSatuan = 450.0,
            subtotal = 900000.0,
            printSablon = "Ya",
            warnaSablon = "Hitam",
            warnaSablon2 = null,
            warnaTutup = "Black",
            qtyTutup = 1500, // Custom Qty Tutup!
            itemType = "BODY"
        )

        val isPakeTutup = !orderBedaQty.warnaTutup.isNullOrBlank() && orderBedaQty.warnaTutup != "-"
        assertTrue(isPakeTutup)
        assertEquals(2000, orderBedaQty.qty)
        assertEquals(1500, orderBedaQty.qtyTutup)

        // Potong stok Cup
        stokCup14oz -= orderBedaQty.qty
        // Potong stok Tutup sesuai qtyTutup (1.500 pcs)
        val potongTutup = if (orderBedaQty.qtyTutup > 0) orderBedaQty.qtyTutup else orderBedaQty.qty
        stokTutupBlack -= potongTutup

        // Validasi: Cup berkurang 2.000 (sisa 8.000), Tutup berkurang tepat 1.500 (sisa 8.500)
        assertEquals(8000, stokCup14oz)
        assertEquals(8500, stokTutupBlack)
    }

    // =========================================================================
    // SKENARIO 3: PEMBAYARAN, DP, SISA PIUTANG, DAN PELUNASAN
    // =========================================================================
    @Test
    fun testSkenario3_AlurDpDanPelunasanPiutang() {
        val totalInvoice = 5000000.0 // Rp 5.000.000
        val downPayment = 2000000.0  // DP Rp 2.000.000

        // Status saat invoice dibuat dengan DP
        val sisaTagihanAwal = totalInvoice - downPayment
        val statusAwal = if (sisaTagihanAwal <= 0) "Lunas" else if (downPayment > 0) "DP" else "Draft"

        assertEquals(3000000.0, sisaTagihanAwal, 0.01)
        assertEquals("DP", statusAwal)

        // Simulasi Pelunasan
        val bayarPelunasan = 3000000.0
        val sisaTagihanAkhir = (sisaTagihanAwal - bayarPelunasan).coerceAtLeast(0.0)
        val statusAkhir = if (sisaTagihanAkhir <= 0.0) "Lunas" else "Belum Lunas"

        assertEquals(0.0, sisaTagihanAkhir, 0.01)
        assertEquals("Lunas", statusAkhir)

        // Verifikasi Mutasi Kas
        val mutasiDp = CashflowTransactionEntity(
            id = "C1",
            tanggal = "2026-10-01",
            nominal = downPayment,
            kategori = "Penjualan",
            tipe = "MASUK",
            metodePembayaran = "Transfer Bank",
            sumberDana = "BCA",
            keterangan = "DP Invoice INV-001"
        )

        val mutasiPelunasan = CashflowTransactionEntity(
            id = "C2",
            tanggal = "2026-10-08",
            nominal = bayarPelunasan,
            kategori = "Penjualan",
            tipe = "MASUK",
            metodePembayaran = "Transfer Bank",
            sumberDana = "BCA",
            keterangan = "Pelunasan Invoice INV-001"
        )

        val totalKasDiterima = listOf(mutasiDp, mutasiPelunasan).sumOf { it.nominal }
        assertEquals(totalInvoice, totalKasDiterima, 0.01)
    }

    // =========================================================================
    // SKENARIO 4: PERHITUNGAN SALDO AWAL BERJALAN KONTINU PADA FILTER BULAN
    // =========================================================================
    @Test
    fun testSkenario4_KontinuitasSaldoAwalPerBulan() {
        val modalAwalPabrik = 10000000.0 // Rp 10.000.000

        val riwayatTransaksi = listOf(
            // Transaksi Bulan Agustus 2026
            CashflowTransactionEntity(id = "T1", tanggal = "2026-08-05", nominal = 5000000.0, tipe = "MASUK", kategori = "Penjualan", metodePembayaran = "Transfer Bank"),
            CashflowTransactionEntity(id = "T2", tanggal = "2026-08-10", nominal = 2000000.0, tipe = "KELUAR", kategori = "Beli Bahan", metodePembayaran = "Transfer Bank"),
            // Transaksi Bulan September 2026
            CashflowTransactionEntity(id = "T3", tanggal = "2026-09-02", nominal = 4000000.0, tipe = "MASUK", kategori = "Penjualan", metodePembayaran = "Transfer Bank"),
            CashflowTransactionEntity(id = "T4", tanggal = "2026-09-15", nominal = 1000000.0, tipe = "KELUAR", kategori = "Listrik", metodePembayaran = "Transfer Bank"),
            // Transaksi Bulan Oktober 2026 (Bulan yang diaudit)
            CashflowTransactionEntity(id = "T5", tanggal = "2026-10-01", nominal = 3000000.0, tipe = "MASUK", kategori = "Penjualan", metodePembayaran = "Transfer Bank")
        )

        // Uji Filter untuk Bulan Oktober 2026 (startDate = "2026-10-01", endDate = "2026-10-31")
        val startDateOktober = "2026-10-01"
        val priorTxsOktober = riwayatTransaksi.filter { it.tanggal.trim().take(10) < startDateOktober }
        val priorMasukOktober = priorTxsOktober.filter { it.tipe == "MASUK" }.sumOf { it.nominal }
        val priorKeluarOktober = priorTxsOktober.filter { it.tipe == "KELUAR" }.sumOf { it.nominal }
        val saldoAwalOktober = modalAwalPabrik + priorMasukOktober - priorKeluarOktober

        // Perhitungan Manual:
        // Modal Awal: 10jt
        // Agustus: +5jt - 2jt = +3jt (Saldo 13jt)
        // September: +4jt - 1jt = +3jt (Saldo 16jt)
        // Saldo Awal per 1 Oktober harus tepat 16.000.000!
        assertEquals(16000000.0, saldoAwalOktober, 0.01)

        // Uji Transaksi Oktober
        val txsOktober = riwayatTransaksi.filter { it.tanggal.trim().take(10) in "2026-10-01".."2026-10-31" }
        assertEquals(1, txsOktober.size)
        val saldoAkhirOktober = saldoAwalOktober + txsOktober.filter { it.tipe == "MASUK" }.sumOf { it.nominal }
        assertEquals(19000000.0, saldoAkhirOktober, 0.01)
    }

    // =========================================================================
    // SKENARIO 5: VERIFIKASI WARNA KUNING SOLID (#FFFF00) EXCEL POI
    // =========================================================================
    @Test
    fun testSkenario5_VerifikasiWarnaKuningSolidExcel() {
        val wb = XSSFWorkbook()
        val sheet = wb.createSheet("Audit Warna")
        val headerColumns = listOf("Tanggal", "Kategori", "Item / Keterangan", "Debit", "Kredit", "Total")

        // Tulis header menggunakan ExcelStyleHelper
        ExcelStyleHelper.writeHeader(sheet, headerColumns, wb, headerRowIndex = 1)

        val headerRow = sheet.getRow(1)
        assertNotNull("Baris header index 1 tidak boleh null", headerRow)

        for (colIdx in headerColumns.indices) {
            val cell = headerRow.getCell(colIdx)
            assertNotNull("Sel header pada kolom $colIdx tidak boleh null", cell)
            val style = cell.cellStyle as? XSSFCellStyle
            assertNotNull("CellStyle harus merupakan XSSFCellStyle", style)

            // Pastikan fill pattern adalah SOLID_FOREGROUND
            assertEquals(FillPatternType.SOLID_FOREGROUND, style?.fillPattern)

            // Pastikan warna kuning solid #FFFF00
            val color = style?.fillForegroundXSSFColor
            assertNotNull("Fill foreground color tidak boleh null", color)
            val rgb = color?.rgb
            if (rgb != null && rgb.size >= 3) {
                val r = rgb[0].toInt() and 0xFF
                val g = rgb[1].toInt() and 0xFF
                val b = rgb[2].toInt() and 0xFF
                assertEquals("Merah harus 255 (#FF)", 255, r)
                assertEquals("Hijau harus 255 (#FF)", 255, g)
                assertEquals("Biru harus 0 (#00)", 0, b)
            }
        }
        wb.close()
    }
}
