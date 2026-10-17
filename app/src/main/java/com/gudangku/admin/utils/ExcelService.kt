package com.gudangku.admin.utils

import android.content.Context
import com.gudangku.admin.data.local.entities.CashflowTransactionEntity
import com.gudangku.admin.data.local.entities.CustomerEntity
import com.gudangku.admin.data.local.entities.InvoiceEntity
import com.gudangku.admin.data.local.entities.InvoiceItemEntity
import com.gudangku.admin.data.local.entities.ProductEntity
import com.gudangku.admin.data.local.entities.ProductBomEntity
import com.gudangku.admin.data.local.entities.StockMovementEntity
import com.gudangku.admin.data.repository.InvoiceWithDetails
import org.apache.poi.ss.usermodel.*
import org.apache.poi.xssf.usermodel.XSSFWorkbook
import org.apache.poi.xssf.usermodel.XSSFCellStyle
import org.apache.poi.xssf.usermodel.XSSFColor
import java.io.File
import java.io.FileOutputStream
import java.io.InputStream

data class ParsedExcelRestock(
    val validProducts: List<ProductEntity>,
    val errors: List<String>
)

data class ParsedImportMasterBarang(
    val newProducts: List<ProductEntity>,
    val updatedProducts: List<ProductEntity>,
    val totalProcessed: Int,
    val errors: List<String>
)

data class PriceUpdateItemPreview(
    val kodeBarang: String,
    val namaBarang: String,
    val hargaBeliLama: Double,
    val hargaBeliBaru: Double,
    val hargaJualLama: Double,
    val hargaJualBaru: Double,
    val isBeliChanged: Boolean,
    val isJualChanged: Boolean,
    val persenBeli: Double,
    val persenJual: Double,
    val isMencurigakan: Boolean,
    val alasanMencurigakan: String,
    val customerSpecialPriceCount: Int = 0,
    var isSelected: Boolean = true
)

data class PriceUpdateParseResult(
    val changedRows: List<PriceUpdateItemPreview>,
    val unknownCodes: List<String>,
    val unchangedCount: Int,
    val errors: List<String>
)

data class RekapMutasiRow(
    val kodeBarang: String,
    val namaBarang: String,
    val stockAwal: Int,
    val totalMasuk: Int,
    val totalKeluar: Int,
    val stockAkhir: Int
)

object ExcelService {

    private val yellowRgb = byteArrayOf(255.toByte(), 255.toByte(), 0.toByte()) // #FFFF00 Solid Yellow Seragam
    private val colorMap = org.apache.poi.xssf.usermodel.DefaultIndexedColorMap()

    private fun applyHeaderYellow(style: CellStyle) {
        if (style is XSSFCellStyle) {
            style.setFillForegroundColor(XSSFColor(yellowRgb, colorMap))
            style.fillPattern = FillPatternType.SOLID_FOREGROUND
        } else {
            style.fillForegroundColor = IndexedColors.YELLOW.index
            style.fillPattern = FillPatternType.SOLID_FOREGROUND
        }
    }

    private fun applyLightYellow(style: CellStyle) {
        applyHeaderYellow(style)
    }

    fun parsePriceUpdateExcel(
        inputStream: InputStream,
        existingProducts: List<ProductEntity>,
        specialPriceCountMap: Map<String, Int> = emptyMap()
    ): PriceUpdateParseResult {
        val changedList = mutableListOf<PriceUpdateItemPreview>()
        val unknownList = mutableListOf<String>()
        var unchangedCount = 0
        val errorList = mutableListOf<String>()

        try {
            val workbook = WorkbookFactory.create(inputStream)
            val sheet = workbook.getSheetAt(0)

            var headerRow: Row? = null
            var headerRowIdx = 0
            for (r in 0..minOf(4, sheet.lastRowNum)) {
                val row = sheet.getRow(r) ?: continue
                for (c in 0 until row.lastCellNum) {
                    val cellVal = row.getCell(c)?.toString()?.trim()?.lowercase() ?: ""
                    if (cellVal.contains("kode")) {
                        headerRow = row
                        headerRowIdx = r
                        break
                    }
                }
                if (headerRow != null) break
            }

            if (headerRow == null) {
                throw IllegalArgumentException("Kolom 'Kode Barang' tidak ditemukan di header Excel!")
            }

            var colKode = -1
            var colHargaBeli = -1
            var colHargaJual = -1
            var colGenericHarga = -1

            for (c in 0 until headerRow.lastCellNum) {
                val headerName = headerRow.getCell(c)?.toString()?.trim()?.lowercase() ?: ""
                when {
                    headerName.contains("kode") -> colKode = c
                    headerName.contains("beli") || headerName.contains("hpp") || headerName.contains("modal") -> colHargaBeli = c
                    headerName.contains("jual") -> colHargaJual = c
                    headerName.contains("harga") -> colGenericHarga = c
                }
            }

            if (colKode == -1) {
                throw IllegalArgumentException("Kolom 'Kode Barang' tidak ditemukan!")
            }

            // If only generic "harga" exists and neither beli nor jual specifically found:
            if (colHargaBeli == -1 && colHargaJual == -1 && colGenericHarga != -1) {
                colHargaJual = colGenericHarga
            }

            val productMap = existingProducts.associateBy { it.kodeBarang.trim().lowercase() }

            fun readCellDouble(row: Row, colIdx: Int): Double? {
                if (colIdx == -1) return null
                val cell = row.getCell(colIdx) ?: return null
                return when (cell.cellType) {
                    CellType.NUMERIC -> cell.numericCellValue
                    CellType.STRING -> {
                        val str = cell.stringCellValue.replace("Rp", "").replace(".", "").replace(",", ".").trim()
                        str.toDoubleOrNull()
                    }
                    CellType.FORMULA -> {
                        try {
                            cell.numericCellValue
                        } catch (e: Exception) {
                            cell.stringCellValue.replace("Rp", "").replace(".", "").replace(",", ".").trim().toDoubleOrNull()
                        }
                    }
                    else -> null
                }
            }

            for (r in (headerRowIdx + 1)..sheet.lastRowNum) {
                val row = sheet.getRow(r) ?: continue
                val kodeCell = row.getCell(colKode) ?: continue
                val rawKode = kodeCell.toString().trim()
                if (rawKode.isEmpty()) continue

                val prod = productMap[rawKode.lowercase()]
                if (prod == null) {
                    unknownList.add(rawKode)
                    continue
                }

                val oldBeli = prod.hargaBeli
                val oldJual = prod.hargaJual.takeIf { it > 0 } ?: prod.harga

                val parsedBeli = readCellDouble(row, colHargaBeli)
                val parsedJual = readCellDouble(row, colHargaJual)

                val newBeli = parsedBeli ?: oldBeli
                val newJual = parsedJual ?: oldJual

                val isBeliChanged = parsedBeli != null && Math.abs(parsedBeli - oldBeli) >= 0.01
                val isJualChanged = parsedJual != null && Math.abs(parsedJual - oldJual) >= 0.01

                if (!isBeliChanged && !isJualChanged) {
                    unchangedCount++
                    continue
                }

                val persenBeli = if (oldBeli > 0 && isBeliChanged) ((newBeli - oldBeli) / oldBeli) * 100.0 else 0.0
                val persenJual = if (oldJual > 0 && isJualChanged) ((newJual - oldJual) / oldJual) * 100.0 else 0.0

                // Suspicious detection: > 50% change or price == 0
                var isSuspicious = false
                val suspiciousReasons = mutableListOf<String>()

                if (isBeliChanged) {
                    if (newBeli <= 0.0) {
                        isSuspicious = true
                        suspiciousReasons.add("Harga Beli Rp 0")
                    } else if (Math.abs(persenBeli) > 50.0) {
                        isSuspicious = true
                        suspiciousReasons.add("Beli berubah ${String.format(java.util.Locale.US, "%.0f", persenBeli)}%")
                    }
                }

                if (isJualChanged) {
                    if (newJual <= 0.0) {
                        isSuspicious = true
                        suspiciousReasons.add("Harga Jual Rp 0")
                    } else if (Math.abs(persenJual) > 50.0) {
                        isSuspicious = true
                        suspiciousReasons.add("Jual berubah ${String.format(java.util.Locale.US, "%.0f", persenJual)}%")
                    }
                }

                val specialCount = specialPriceCountMap[prod.kodeBarang] ?: 0

                changedList.add(
                    PriceUpdateItemPreview(
                        kodeBarang = prod.kodeBarang,
                        namaBarang = prod.namaBarang,
                        hargaBeliLama = oldBeli,
                        hargaBeliBaru = newBeli,
                        hargaJualLama = oldJual,
                        hargaJualBaru = newJual,
                        isBeliChanged = isBeliChanged,
                        isJualChanged = isJualChanged,
                        persenBeli = persenBeli,
                        persenJual = persenJual,
                        isMencurigakan = isSuspicious,
                        alasanMencurigakan = suspiciousReasons.joinToString(", "),
                        customerSpecialPriceCount = specialCount,
                        isSelected = true
                    )
                )
            }
            workbook.close()
        } catch (e: Exception) {
            errorList.add("Fatal Error Parser: ${e.message}")
        }

        return PriceUpdateParseResult(changedList, unknownList, unchangedCount, errorList)
    }


    fun parseRestockExcel(inputStream: InputStream): ParsedExcelRestock {
        val validList = mutableListOf<ProductEntity>()
        val errorList = mutableListOf<String>()

        try {
            val workbook = WorkbookFactory.create(inputStream)
            val sheet = workbook.getSheetAt(0)
            val headerRow = sheet.getRow(0) ?: throw IllegalArgumentException("File Excel kosong!")

            var colKode = -1
            var colQty = -1
            var colNama = -1
            var colMerk = -1
            var colMaterial = -1
            var colBottom = -1
            var colModel = -1
            var colUkuran = -1
            var colWarna = -1
            var colHarga = -1

            for (c in 0 until headerRow.lastCellNum) {
                val headerName = headerRow.getCell(c)?.toString()?.trim()?.lowercase() ?: ""
                when {
                    headerName.contains("kode") -> colKode = c
                    headerName.contains("quantity") || headerName.contains("qty") || headerName.contains("jumlah") || headerName.contains("stok") -> colQty = c
                    headerName.contains("nama") -> colNama = c
                    headerName.contains("merk") -> colMerk = c
                    headerName.contains("material") -> colMaterial = c
                    headerName.contains("bottom") -> colBottom = c
                    headerName.contains("model") -> colModel = c
                    headerName.contains("ukuran") -> colUkuran = c
                    headerName.contains("warna") -> colWarna = c
                    headerName.contains("harga") -> colHarga = c
                }
            }

            if (colKode == -1 || colQty == -1) {
                throw IllegalArgumentException("Kolom 'Kode Barang' atau 'Qty' tidak ditemukan di header Excel!")
            }

            for (r in 1..sheet.lastRowNum) {
                val row = sheet.getRow(r) ?: continue
                val kodeCell = row.getCell(colKode) ?: continue
                val rawKode = kodeCell.toString().trim()
                if (rawKode.isEmpty()) continue

                val qtyCell = row.getCell(colQty)
                val rawQty = when (qtyCell?.cellType) {
                    CellType.NUMERIC -> qtyCell.numericCellValue.toInt()
                    CellType.STRING -> qtyCell.stringCellValue.trim().toIntOrNull() ?: 0
                    else -> 0
                }

                if (rawQty <= 0) {
                    errorList.add("Baris ${r + 1}: Kode $rawKode qty $rawQty tidak valid (harus > 0)")
                    continue
                }

                val rawNama = if (colNama != -1) row.getCell(colNama)?.toString()?.trim() ?: rawKode else rawKode
                val rawMerk = if (colMerk != -1) row.getCell(colMerk)?.toString()?.trim() ?: "Indopack" else "Indopack"
                val rawMat = if (colMaterial != -1) row.getCell(colMaterial)?.toString()?.trim() ?: "PP" else "PP"
                val rawBottom = if (colBottom != -1) row.getCell(colBottom)?.toString()?.trim() ?: "Flat" else "Flat"
                val rawModel = if (colModel != -1) row.getCell(colModel)?.toString()?.trim() ?: "-" else "-"
                val rawUkuran = if (colUkuran != -1) row.getCell(colUkuran)?.toString()?.trim() ?: "-" else "-"
                val rawWarna = if (colWarna != -1) row.getCell(colWarna)?.toString()?.trim() ?: "BENING" else "BENING"
                val rawHarga = if (colHarga != -1) {
                    val hCell = row.getCell(colHarga)
                    when (hCell?.cellType) {
                        CellType.NUMERIC -> hCell.numericCellValue
                        CellType.STRING -> hCell.stringCellValue.replace("Rp", "").replace(".", "").trim().toDoubleOrNull() ?: 0.0
                        else -> 0.0
                    }
                } else 0.0

                val kategori = if (rawKode.startsWith("CAP-", ignoreCase = true) || rawKode.startsWith("LID-", ignoreCase = true)) "TUTUP" else "BODY"
                val rawHargaBeli = if (rawHarga > 0) rawHarga * 0.75 else 0.0

                val product = ProductEntity(
                    kodeBarang = rawKode,
                    namaBarang = rawNama,
                    merk = rawMerk,
                    material = rawMat,
                    bottomType = rawBottom,
                    model = rawModel,
                    ukuran = rawUkuran,
                    warna = rawWarna,
                    harga = rawHarga,
                    hargaJual = rawHarga,
                    hargaBeli = rawHargaBeli,
                    isHargaBeliEstimasi = true,
                    stockQty = rawQty,
                    kategori = kategori
                )
                validList.add(product)
            }
            workbook.close()
        } catch (e: Exception) {
            errorList.add("Fatal Error Parser: ${e.message}")
        }

        return ParsedExcelRestock(validList, errorList)
    }

    // ----------------------------------------------------
    // EXPORT 1: MASTER DATA BARANG (.xlsx)
    // ----------------------------------------------------
    fun exportMasterDataBarang(
        context: Context,
        products: List<ProductEntity>,
        basisHarga: String = "BELI" // "BELI" atau "JUAL"
    ): File {
        val rows = products.map { prod ->
            val status = when {
                prod.stockQty <= 0 -> "Habis"
                prod.stockQty <= prod.reorderPoint -> "Menipis"
                else -> "Aman"
            }
            com.gudangku.admin.export.MasterKatalogBarangRow(
                kodeBarang = prod.kodeBarang,
                namaBarang = prod.namaBarang,
                kategori = prod.kategori,
                merk = prod.merk,
                materialBahan = prod.material,
                bottomType = prod.bottomType,
                model = prod.model,
                ukuran = prod.ukuran,
                warna = prod.warna,
                rasioUom = "1:${prod.uomDusToPcs}",
                hargaBeli = prod.hargaBeli.toLong(),
                hargaJual = prod.hargaJual.toLong(),
                stokDus = prod.stockQty / maxOf(prod.uomDusToPcs, 1),
                stokPcs = prod.stockQty,
                reorderPoint = prod.reorderPoint,
                statusStok = status
            )
        }
        val file = File(context.cacheDir, "CODE_IPL_BARANG_${System.currentTimeMillis()}.xlsx")
        FileOutputStream(file).use { out ->
            com.gudangku.admin.export.ExcelReportExporter.exportMasterKatalogBarang(rows, out)
        }
        return file
    }

    // ----------------------------------------------------
    // EXPORT 2: REKAP MUTASI (.xlsx)
    // ----------------------------------------------------
    fun exportRekapMutasi(
        context: Context,
        rekapList: List<RekapMutasiRow>,
        periode: String,
        basisHarga: String = "BELI",
        productMap: Map<String, ProductEntity> = emptyMap()
    ): File {
        val workbook = XSSFWorkbook()
        val sheetTitle = if (basisHarga.equals("JUAL", ignoreCase = true)) "Rekap Mutasi (Jual)" else "Rekap Mutasi (Beli)"
        val sheet = workbook.createSheet(sheetTitle)

        val headerFont = workbook.createFont().apply {
            fontName = "Calibri"
            bold = true
            color = IndexedColors.BLACK.index
        }
        val headerStyle = workbook.createCellStyle().apply {
            setFont(headerFont)
            alignment = HorizontalAlignment.CENTER
            verticalAlignment = VerticalAlignment.CENTER
            applyHeaderYellow(this)
            borderTop = BorderStyle.THIN
            borderBottom = BorderStyle.THIN
            borderLeft = BorderStyle.THIN
            borderRight = BorderStyle.THIN
        }

        val dataFont = workbook.createFont().apply { fontName = "Calibri" }
        val boldFont = workbook.createFont().apply { fontName = "Calibri"; bold = true }

        val dataStyleText = workbook.createCellStyle().apply {
            setFont(dataFont)
            verticalAlignment = VerticalAlignment.CENTER
            borderTop = BorderStyle.THIN
            borderBottom = BorderStyle.THIN
            borderLeft = BorderStyle.THIN
            borderRight = BorderStyle.THIN
        }
        val dataStyleQty = ExcelStyleHelper.qtyStyle(workbook)
        val dataStyleRupiah = ExcelStyleHelper.rupiahStyle(workbook)
        val summaryStyle = workbook.createCellStyle().apply {
            setFont(boldFont)
            alignment = HorizontalAlignment.RIGHT
            verticalAlignment = VerticalAlignment.CENTER
            applyHeaderYellow(this)
            borderTop = BorderStyle.THIN
            borderBottom = BorderStyle.THIN
            borderLeft = BorderStyle.THIN
            borderRight = BorderStyle.THIN
        }
        val summaryStyleRupiah = workbook.createCellStyle().apply {
            cloneStyleFrom(summaryStyle)
            dataFormat = workbook.createDataFormat().getFormat(ExcelStyleHelper.RUPIAH_FORMAT)
        }
        val summaryLabelStyle = workbook.createCellStyle().apply {
            setFont(boldFont)
            verticalAlignment = VerticalAlignment.CENTER
            applyHeaderYellow(this)
            borderTop = BorderStyle.THIN
            borderBottom = BorderStyle.THIN
            borderLeft = BorderStyle.THIN
            borderRight = BorderStyle.THIN
        }

        val headers = arrayOf(
            "Kode Barang", "Nama Barang", "Stok Awal", "Total Masuk", "Total Keluar", "Stok Akhir",
            "Harga / Pcs (${if (basisHarga == "JUAL") "Jual" else "Beli"})", "Total Nilai Akhir"
        )

        val headerRow = sheet.createRow(1)
        headerRow.heightInPoints = 26f
        for ((idx, title) in headers.withIndex()) {
            val cell = headerRow.createCell(idx)
            cell.setCellValue(title)
            cell.cellStyle = headerStyle
        }
        // createFreezePane dinonaktifkan agar tidak ada garis batas horizontal memanjang ke kolom kosong kanan

        var totalNilaiAkhirSemua = 0.0

        for ((i, r) in rekapList.withIndex()) {
            val row = sheet.createRow(i + 2)
            row.heightInPoints = 22f
            val prod = productMap[r.kodeBarang]
            val hBeli = prod?.hargaBeli ?: 0.0
            val hJual = prod?.hargaJual?.takeIf { it > 0 } ?: (prod?.harga ?: 0.0)
            val hSelected = if (basisHarga.equals("JUAL", ignoreCase = true)) hJual else (if (hBeli > 0) hBeli else hJual)
            val totalNilai = r.stockAkhir * hSelected
            totalNilaiAkhirSemua += totalNilai

            row.createCell(0).apply { setCellValue(r.kodeBarang); setCellStyle(dataStyleText) }
            row.createCell(1).apply { setCellValue(r.namaBarang); setCellStyle(dataStyleText) }
            row.createCell(2).apply { setCellValue(r.stockAwal.toDouble()); setCellStyle(dataStyleQty) }
            row.createCell(3).apply { setCellValue(r.totalMasuk.toDouble()); setCellStyle(dataStyleQty) }
            row.createCell(4).apply { setCellValue(r.totalKeluar.toDouble()); setCellStyle(dataStyleQty) }
            row.createCell(5).apply { setCellValue(r.stockAkhir.toDouble()); setCellStyle(dataStyleQty) }
            row.createCell(6).apply { setCellValue(hSelected); setCellStyle(dataStyleRupiah) }
            row.createCell(7).apply { setCellValue(totalNilai); setCellStyle(dataStyleRupiah) }
        }

        // Summary Row
        val lastIdx = rekapList.size + 2
        val sumRow = sheet.createRow(lastIdx)
        sumRow.heightInPoints = 24f
        sumRow.createCell(0).apply { setCellValue("TOTAL:"); cellStyle = summaryLabelStyle }
        for (c in 1..6) {
            sumRow.createCell(c).apply { setCellValue(""); cellStyle = summaryLabelStyle }
        }
        sumRow.createCell(7).apply { setCellValue(totalNilaiAkhirSemua); cellStyle = summaryStyleRupiah }

        ExcelStyleHelper.autosizeColumns(sheet, headers.size)

        val file = File(context.cacheDir, "Rekap_Mutasi_${basisHarga}_${periode.replace(" ", "_")}_${System.currentTimeMillis()}.xlsx")
        FileOutputStream(file).use { out -> workbook.write(out) }
        workbook.close()
        return file
    }

    // ----------------------------------------------------
    // EXPORT 3: KARTU STOK & LOG TRANSAKSI PER BARIS KEJADIAN
    // ----------------------------------------------------
    fun exportKartuStok(
        context: Context,
        movements: List<StockMovementEntity>,
        periode: String,
        basisHarga: String = "BELI",
        productMap: Map<String, ProductEntity> = emptyMap()
    ): File {
        val workbook = XSSFWorkbook()
        val sheetTitle = if (basisHarga.equals("JUAL", ignoreCase = true)) "Log Transaksi (Jual)" else "Log Transaksi (Beli)"
        val sheet = workbook.createSheet(sheetTitle)

        val headerFont = workbook.createFont().apply {
            fontName = "Calibri"
            bold = true
            color = IndexedColors.BLACK.index
        }
        val headerStyle = workbook.createCellStyle().apply {
            setFont(headerFont)
            alignment = HorizontalAlignment.CENTER
            verticalAlignment = VerticalAlignment.CENTER
            applyHeaderYellow(this)
            borderTop = BorderStyle.THIN
            borderBottom = BorderStyle.THIN
            borderLeft = BorderStyle.THIN
            borderRight = BorderStyle.THIN
        }

        val dataFont = workbook.createFont().apply { fontName = "Calibri" }
        val boldFont = workbook.createFont().apply { fontName = "Calibri"; bold = true }

        val dataStyleText = workbook.createCellStyle().apply {
            setFont(dataFont)
            verticalAlignment = VerticalAlignment.CENTER
            borderTop = BorderStyle.THIN
            borderBottom = BorderStyle.THIN
            borderLeft = BorderStyle.THIN
            borderRight = BorderStyle.THIN
        }
        val dataStyleDate = ExcelStyleHelper.dateStyle(workbook)
        val dataStyleCenter = ExcelStyleHelper.textStyle(workbook, HorizontalAlignment.CENTER)
        val dataStyleQty = ExcelStyleHelper.qtyStyle(workbook)
        val dataStyleRupiah = ExcelStyleHelper.rupiahStyle(workbook)
        val summaryStyle = workbook.createCellStyle().apply {
            setFont(boldFont)
            alignment = HorizontalAlignment.RIGHT
            verticalAlignment = VerticalAlignment.CENTER
            applyHeaderYellow(this)
            borderTop = BorderStyle.THIN
            borderBottom = BorderStyle.THIN
            borderLeft = BorderStyle.THIN
            borderRight = BorderStyle.THIN
        }
        val summaryStyleRupiah = workbook.createCellStyle().apply {
            cloneStyleFrom(summaryStyle)
            dataFormat = workbook.createDataFormat().getFormat(ExcelStyleHelper.RUPIAH_FORMAT)
        }
        val summaryStyleQty = workbook.createCellStyle().apply {
            cloneStyleFrom(summaryStyle)
            dataFormat = workbook.createDataFormat().getFormat(ExcelStyleHelper.QTY_FORMAT)
        }
        val summaryLabelStyle = workbook.createCellStyle().apply {
            setFont(boldFont)
            verticalAlignment = VerticalAlignment.CENTER
            applyHeaderYellow(this)
            borderTop = BorderStyle.THIN
            borderBottom = BorderStyle.THIN
            borderLeft = BorderStyle.THIN
            borderRight = BorderStyle.THIN
        }

        val headers = arrayOf(
            "Tanggal", "Kode Barang", "Nama Barang", "Tipe Mutasi", "Quantity",
            "Harga / Pcs (${if (basisHarga == "JUAL") "Jual" else "Beli"})", "Total Nilai",
            "Supplier / Asal Barang", "Referensi / Invoice", "Keterangan", "Saldo Setelah"
        )

        val headerRow = sheet.createRow(1)
        headerRow.heightInPoints = 26f
        for ((idx, title) in headers.withIndex()) {
            val cell = headerRow.createCell(idx)
            cell.setCellValue(title)
            cell.cellStyle = headerStyle
        }
        // createFreezePane dinonaktifkan agar tidak ada garis batas horizontal memanjang ke kolom kosong kanan

        var totalQty = 0
        var totalNilaiSemua = 0.0

        for ((i, m) in movements.withIndex()) {
            val row = sheet.createRow(i + 2)
            row.heightInPoints = 22f
            val prod = productMap[m.kodeBarang]
            val namaBarang = prod?.namaBarang ?: "-"
            val hBeli = prod?.hargaBeli ?: m.hargaSatuan
            val hJual = prod?.hargaJual?.takeIf { it > 0 } ?: (prod?.harga ?: m.hargaSatuan)
            val unitPrice = if (basisHarga.equals("JUAL", ignoreCase = true)) hJual else (if (hBeli > 0) hBeli else m.hargaSatuan)
            val totalNilai = m.qty * unitPrice

            val supplierName = m.supplierId?.takeIf { it.isNotBlank() }
                ?: if (m.tipe == "MASUK") {
                    if (m.referensi.contains("PROD", ignoreCase = true)) "Produksi Internal IPL"
                    else if (m.referensi.isNotBlank()) "Supplier (${m.referensi})"
                    else "Supplier Vendor"
                } else {
                    m.tujuanManual?.takeIf { it.isNotBlank() } ?: "-"
                }

            totalQty += m.qty
            totalNilaiSemua += totalNilai

            row.createCell(0).apply { setCellValue(m.tanggal); setCellStyle(dataStyleCenter) }
            row.createCell(1).apply { setCellValue(m.kodeBarang); setCellStyle(dataStyleText) }
            row.createCell(2).apply { setCellValue(namaBarang); setCellStyle(dataStyleText) }
            row.createCell(3).apply { setCellValue(m.tipe); setCellStyle(dataStyleCenter) }
            row.createCell(4).apply { setCellValue(m.qty.toDouble()); setCellStyle(dataStyleQty) }
            row.createCell(5).apply { setCellValue(unitPrice); setCellStyle(dataStyleRupiah) }
            row.createCell(6).apply { setCellValue(totalNilai); setCellStyle(dataStyleRupiah) }
            row.createCell(7).apply { setCellValue(supplierName); setCellStyle(dataStyleText) }
            row.createCell(8).apply { setCellValue(m.referensi); setCellStyle(dataStyleText) }
            row.createCell(9).apply { setCellValue(m.catatan ?: (m.kategoriKeluarManual ?: "-")); setCellStyle(dataStyleText) }
            row.createCell(10).apply { setCellValue(m.saldoSetelah.toDouble()); setCellStyle(dataStyleQty) }
        }

        val lastIdx = movements.size + 2
        val sumRow = sheet.createRow(lastIdx)
        sumRow.heightInPoints = 24f
        sumRow.createCell(0).apply { setCellValue("TOTAL:"); cellStyle = summaryLabelStyle }
        for (c in 1..3) {
            sumRow.createCell(c).apply { setCellValue(""); cellStyle = summaryLabelStyle }
        }
        sumRow.createCell(4).apply { setCellValue(totalQty.toDouble()); cellStyle = summaryStyleQty }
        sumRow.createCell(5).apply { setCellValue(""); cellStyle = summaryLabelStyle }
        sumRow.createCell(6).apply { setCellValue(totalNilaiSemua); cellStyle = summaryStyleRupiah }
        for (c in 7..10) {
            sumRow.createCell(c).apply { setCellValue(""); cellStyle = summaryLabelStyle }
        }

        ExcelStyleHelper.autosizeColumns(sheet, headers.size)

        val file = File(context.cacheDir, "Log_Transaksi_${basisHarga}_${periode.replace(" ", "_")}_${System.currentTimeMillis()}.xlsx")
        FileOutputStream(file).use { out -> workbook.write(out) }
        workbook.close()
        return file
    }

    // ----------------------------------------------------
    // EXPORT: CASHFLOW FORMAT BUKU KAS (SESUAI CONTOH KEUANGAN IPL)
    // Format: Tanggal | Kategori | ITEM / Keterangan | Debit | Kredit | Total
    // ----------------------------------------------------
    fun exportCashflowBukuKas(
        context: Context,
        transactions: List<CashflowTransactionEntity>,
        saldoAwal: Double,
        periode: String
    ): File {
        val workbook = XSSFWorkbook()

        val fontHeader = workbook.createFont().apply {
            fontName = "Calibri"
            fontHeightInPoints = 11.toShort()
            bold = true
            color = IndexedColors.BLACK.index
        }
        val fontData = workbook.createFont().apply {
            fontName = "Calibri"
            fontHeightInPoints = 11.toShort()
        }
        val fontBold = workbook.createFont().apply {
            fontName = "Calibri"
            fontHeightInPoints = 11.toShort()
            bold = true
        }

        val styleHeader = workbook.createCellStyle().apply {
            setFont(fontHeader)
            alignment = HorizontalAlignment.CENTER
            verticalAlignment = VerticalAlignment.CENTER
            applyHeaderYellow(this)
            borderTop = BorderStyle.THIN
            borderBottom = BorderStyle.THIN
            borderLeft = BorderStyle.THIN
            borderRight = BorderStyle.THIN
        }

        val currencyFormat = "_-\"Rp\"* #,##0_-;\\-\"Rp\"* #,##0_-;_-\"Rp\"* \"-\"_-;_-@_-"
        val dataFormat = workbook.createDataFormat()

        fun makeCellStyle(align: HorizontalAlignment = HorizontalAlignment.LEFT, isBold: Boolean = false, isCurrency: Boolean = false): org.apache.poi.xssf.usermodel.XSSFCellStyle {
            return workbook.createCellStyle().apply {
                setFont(if (isBold) fontBold else fontData)
                alignment = align
                verticalAlignment = VerticalAlignment.CENTER
                borderTop = BorderStyle.THIN
                borderBottom = BorderStyle.THIN
                borderLeft = BorderStyle.THIN
                borderRight = BorderStyle.THIN
                if (isCurrency) {
                    this.dataFormat = dataFormat.getFormat(currencyFormat)
                }
            }
        }

        val styleTextLeft = makeCellStyle(HorizontalAlignment.LEFT)
        val styleTextCenter = makeCellStyle(HorizontalAlignment.CENTER)
        val styleCurrency = makeCellStyle(HorizontalAlignment.RIGHT, isCurrency = true)
        val styleTotalLabel = makeCellStyle(HorizontalAlignment.RIGHT, isBold = true).apply {
            applyLightYellow(this)
        }
        val styleTotalCurrency = makeCellStyle(HorizontalAlignment.RIGHT, isBold = true, isCurrency = true).apply {
            applyLightYellow(this)
        }

        val styleSummaryHeader = workbook.createCellStyle().apply {
            setFont(fontBold)
            alignment = HorizontalAlignment.LEFT
            verticalAlignment = VerticalAlignment.CENTER
            applyLightYellow(this)
            borderTop = BorderStyle.THIN
            borderBottom = BorderStyle.THIN
            borderLeft = BorderStyle.THIN
            borderRight = BorderStyle.THIN
        }
        val styleSummaryHeaderCenter = workbook.createCellStyle().apply {
            setFont(fontBold)
            alignment = HorizontalAlignment.CENTER
            verticalAlignment = VerticalAlignment.CENTER
            applyLightYellow(this)
            borderTop = BorderStyle.THIN
            borderBottom = BorderStyle.THIN
            borderLeft = BorderStyle.THIN
            borderRight = BorderStyle.THIN
        }
        val styleSummaryFormula = workbook.createCellStyle().apply {
            setFont(fontBold)
            alignment = HorizontalAlignment.RIGHT
            verticalAlignment = VerticalAlignment.CENTER
            applyHeaderYellow(this)
            borderTop = BorderStyle.THIN
            borderBottom = BorderStyle.THIN
            borderLeft = BorderStyle.THIN
            borderRight = BorderStyle.THIN
            this.dataFormat = dataFormat.getFormat(currencyFormat)
        }

        // Sort transactions by date ascending
        val sortedTxs = transactions.sortedWith(compareBy({ it.tanggal }, { it.createdAt }))

        // Group transactions by Month (yyyy-MM)
        val groupedByMonth = sortedTxs.groupBy { tx ->
            if (tx.tanggal.length >= 7) tx.tanggal.substring(0, 7) else "Umum"
        }

        val monthNames = mapOf(
            "01" to "Januari", "02" to "Februari", "03" to "Maret", "04" to "April",
            "05" to "Mei", "06" to "Juni", "07" to "Juli", "08" to "Agustus",
            "09" to "September", "10" to "Oktober", "11" to "November", "12" to "Desember"
        )

        var runningBalance = saldoAwal

        val headers = arrayOf("Tanggal", "Kategori", "ITEM", "Debit (Masuk)", "Kredit (Keluar)", "Total Saldo")

        if (groupedByMonth.isEmpty()) {
            val sheet = workbook.createSheet("Buku Kas")
            val hRow = sheet.createRow(1)
            hRow.heightInPoints = 26f
            for ((i, h) in headers.withIndex()) {
                val cell = hRow.createCell(i)
                cell.setCellValue(h)
                cell.cellStyle = styleHeader
            }
            // createFreezePane dinonaktifkan
            sheet.setColumnWidth(0, 16 * 256)
            sheet.setColumnWidth(1, 38 * 256)
            sheet.setColumnWidth(2, 75 * 256)
            sheet.setColumnWidth(3, 22 * 256)
            sheet.setColumnWidth(4, 22 * 256)
            sheet.setColumnWidth(5, 24 * 256)
        }

        for ((monthKey, monthTxs) in groupedByMonth) {
            val parts = monthKey.split("-")
            val monthLabel = if (parts.size == 2) "${monthNames[parts[1]] ?: parts[1]} ${parts[0]}" else monthKey
            val sheetName = monthLabel.take(31).replace("/", "-")

            val sheet = workbook.createSheet(sheetName)
            // createFreezePane dinonaktifkan

            val hRow = sheet.createRow(1)
            hRow.heightInPoints = 26f
            for ((i, h) in headers.withIndex()) {
                val cell = hRow.createCell(i)
                cell.setCellValue(h)
                cell.cellStyle = styleHeader
            }

            var rowIndex = 2

            // Row 2: Saldo Awal (Baris 3 Excel)
            val rowAwal = sheet.createRow(rowIndex++)
            rowAwal.heightInPoints = 22f
            val cellDateAwal = rowAwal.createCell(0)
            cellDateAwal.setCellValue(if (parts.size == 2) "${parts[0]}-${parts[1]}-01" else "Awal")
            cellDateAwal.cellStyle = styleTextCenter

            val cellKatAwal = rowAwal.createCell(1)
            cellKatAwal.setCellValue("Saldo Awal")
            cellKatAwal.cellStyle = styleTextLeft

            val cellItemAwal = rowAwal.createCell(2)
            cellItemAwal.setCellValue("Sisa Kas Awal Periode")
            cellItemAwal.cellStyle = styleTextLeft

            val cellDebAwal = rowAwal.createCell(3)
            cellDebAwal.setCellValue(runningBalance)
            cellDebAwal.cellStyle = styleCurrency

            val cellKreAwal = rowAwal.createCell(4)
            cellKreAwal.cellStyle = styleCurrency

            val cellTotAwal = rowAwal.createCell(5)
            cellTotAwal.setCellValue(runningBalance)
            cellTotAwal.cellStyle = styleCurrency

            for (tx in monthTxs) {
                val r = sheet.createRow(rowIndex)
                r.heightInPoints = 22f
                val rowNum = rowIndex + 1 // 1-based index in Excel

                val c0 = r.createCell(0)
                c0.setCellValue(tx.tanggal.take(10))
                c0.cellStyle = styleTextCenter

                val c1 = r.createCell(1)
                c1.setCellValue(tx.kategori)
                c1.cellStyle = styleTextLeft

                val c2 = r.createCell(2)
                val itemDesc = if (!tx.sumberDana.isNullOrBlank() && !tx.keterangan.contains(tx.sumberDana!!, ignoreCase = true)) {
                    "${tx.keterangan} (${tx.sumberDana})"
                } else {
                    tx.keterangan
                }
                c2.setCellValue(itemDesc)
                c2.cellStyle = styleTextLeft

                val c3 = r.createCell(3)
                val c4 = r.createCell(4)
                if (tx.tipe.equals("MASUK", ignoreCase = true)) {
                    c3.setCellValue(tx.nominal)
                    c3.cellStyle = styleCurrency
                    c4.cellStyle = styleCurrency
                    runningBalance += tx.nominal
                } else {
                    c3.cellStyle = styleCurrency
                    c4.setCellValue(tx.nominal)
                    c4.cellStyle = styleCurrency
                    runningBalance -= tx.nominal
                }

                val c5 = r.createCell(5)
                val prevRowNum = rowNum - 1
                c5.cellFormula = "F$prevRowNum+D$rowNum-E$rowNum"
                c5.cellStyle = styleCurrency

                rowIndex++
            }

            // Row Total Akhir Tabel Utama
            val lastDataRow = rowIndex
            val rTot = sheet.createRow(rowIndex++)
            rTot.heightInPoints = 24f
            rTot.createCell(0).cellStyle = styleTotalLabel
            rTot.createCell(1).cellStyle = styleTotalLabel
            val cTotLabel = rTot.createCell(2)
            cTotLabel.setCellValue("TOTAL MUTASI KAS")
            cTotLabel.cellStyle = styleTotalLabel

            val cTotDeb = rTot.createCell(3)
            cTotDeb.cellFormula = "SUM(D3:D$lastDataRow)"
            cTotDeb.cellStyle = styleTotalCurrency

            val cTotKre = rTot.createCell(4)
            cTotKre.cellFormula = "SUM(E3:E$lastDataRow)"
            cTotKre.cellStyle = styleTotalCurrency

            val cTotSaldo = rTot.createCell(5)
            cTotSaldo.cellFormula = "F$lastDataRow"
            cTotSaldo.cellStyle = styleTotalCurrency

            // =========================================================================
            // GAP PEMISAH ANTARA TABEL BUKU KAS & KOTAK REKAPITULASI (2 Baris Kosong)
            // =========================================================================
            rowIndex += 2

            // =========================================================================
            // TABEL 2: REKAPITULASI PENDAPATAN & BEBAN PRODUKSI (HPP)
            // =========================================================================
            val rRekapH = sheet.createRow(rowIndex++)
            rRekapH.heightInPoints = 26f
            rRekapH.createCell(1).apply { setCellValue("REKAP PENDAPATAN & BIAYA POKOK ($monthLabel)"); cellStyle = styleSummaryHeader }
            rRekapH.createCell(2).cellStyle = styleSummaryHeader
            rRekapH.createCell(3).apply { setCellValue("NOMINAL"); cellStyle = styleSummaryHeaderCenter }
            sheet.addMergedRegion(org.apache.poi.ss.util.CellRangeAddress(rowIndex - 1, rowIndex - 1, 1, 2))

            // 1. Total Pemasukan Usaha
            val rIn = sheet.createRow(rowIndex++)
            rIn.heightInPoints = 22f
            rIn.createCell(1).apply { setCellValue("Total Pemasukan Usaha (Omzet / DP / Pelunasan)"); cellStyle = styleTextLeft }
            rIn.createCell(2).cellStyle = styleTextLeft
            sheet.addMergedRegion(org.apache.poi.ss.util.CellRangeAddress(rowIndex - 1, rowIndex - 1, 1, 2))
            rIn.createCell(3).apply {
                cellFormula = "SUMIF(B3:B$lastDataRow, \"*Pemasukan*\", D3:D$lastDataRow)"
                cellStyle = styleCurrency
            }
            val rowInNum = rowIndex // 1-based row number

            // 2. Beban Pokok Produksi (HPP)
            val rHppBahan = sheet.createRow(rowIndex++)
            rHppBahan.heightInPoints = 22f
            rHppBahan.createCell(1).apply { setCellValue("Belanja Bahan Baku (Cup, Tutup, Cat, Thinner)"); cellStyle = styleTextLeft }
            rHppBahan.createCell(2).cellStyle = styleTextLeft
            sheet.addMergedRegion(org.apache.poi.ss.util.CellRangeAddress(rowIndex - 1, rowIndex - 1, 1, 2))
            rHppBahan.createCell(3).apply {
                cellFormula = "SUMIF(B3:B$lastDataRow, \"*Bahan*\", E3:E$lastDataRow)"
                cellStyle = styleCurrency
            }
            val rowHppBahanNum = rowIndex

            val rHppJasa = sheet.createRow(rowIndex++)
            rHppJasa.heightInPoints = 22f
            rHppJasa.createCell(1).apply { setCellValue("Jasa Sablon & Ekspedisi / Ongkir"); cellStyle = styleTextLeft }
            rHppJasa.createCell(2).cellStyle = styleTextLeft
            sheet.addMergedRegion(org.apache.poi.ss.util.CellRangeAddress(rowIndex - 1, rowIndex - 1, 1, 2))
            rHppJasa.createCell(3).apply {
                cellFormula = "SUMIF(B3:B$lastDataRow, \"*Jasa*\", E3:E$lastDataRow) + SUMIF(B3:B$lastDataRow, \"*Ekspedisi*\", E3:E$lastDataRow)"
                cellStyle = styleCurrency
            }
            val rowHppJasaNum = rowIndex

            val rHppTotal = sheet.createRow(rowIndex++)
            rHppTotal.heightInPoints = 24f
            rHppTotal.createCell(1).apply { setCellValue("TOTAL BIAYA POKOK PRODUKSI (HPP)"); cellStyle = styleTotalLabel }
            rHppTotal.createCell(2).cellStyle = styleTotalLabel
            sheet.addMergedRegion(org.apache.poi.ss.util.CellRangeAddress(rowIndex - 1, rowIndex - 1, 1, 2))
            rHppTotal.createCell(3).apply {
                cellFormula = "D$rowHppBahanNum+D$rowHppJasaNum"
                cellStyle = styleTotalCurrency
            }
            val rowHppTotalNum = rowIndex

            // =========================================================================
            // GAP PEMISAH ANTARA TABEL BIAYA POKOK & TABEL LABA KOTOR / LABA BERSIH (2 Baris Kosong)
            // =========================================================================
            rowIndex += 2

            // =========================================================================
            // TABEL 3: PERHITUNGAN LABA KOTOR & LABA BERSIH
            // =========================================================================
            val rLabaH = sheet.createRow(rowIndex++)
            rLabaH.heightInPoints = 26f
            rLabaH.createCell(1).apply { setCellValue("PERHITUNGAN LABA KOTOR & BERSIH"); cellStyle = styleSummaryHeader }
            rLabaH.createCell(2).cellStyle = styleSummaryHeader
            rLabaH.createCell(3).apply { setCellValue("NOMINAL"); cellStyle = styleSummaryHeaderCenter }
            sheet.addMergedRegion(org.apache.poi.ss.util.CellRangeAddress(rowIndex - 1, rowIndex - 1, 1, 2))

            val rGross = sheet.createRow(rowIndex++)
            rGross.heightInPoints = 24f
            rGross.createCell(1).apply { setCellValue("Laba Kotor Operasional (Gross Profit)"); cellStyle = styleTextLeft }
            rGross.createCell(2).cellStyle = styleTextLeft
            sheet.addMergedRegion(org.apache.poi.ss.util.CellRangeAddress(rowIndex - 1, rowIndex - 1, 1, 2))
            rGross.createCell(3).apply {
                cellFormula = "D$rowInNum-D$rowHppTotalNum"
                cellStyle = styleCurrency
            }
            val rowGrossNum = rowIndex

            // Biaya Operasional & Marketing
            val rOpex = sheet.createRow(rowIndex++)
            rOpex.heightInPoints = 22f
            rOpex.createCell(1).apply { setCellValue("Biaya Operasional Gudang & Listrik"); cellStyle = styleTextLeft }
            rOpex.createCell(2).cellStyle = styleTextLeft
            sheet.addMergedRegion(org.apache.poi.ss.util.CellRangeAddress(rowIndex - 1, rowIndex - 1, 1, 2))
            rOpex.createCell(3).apply {
                cellFormula = "SUMIF(B3:B$lastDataRow, \"*Operasional*\", E3:E$lastDataRow)"
                cellStyle = styleCurrency
            }
            val rowOpexNum = rowIndex

            val rMkt = sheet.createRow(rowIndex++)
            rMkt.heightInPoints = 22f
            rMkt.createCell(1).apply { setCellValue("Biaya Marketing & Komisi Sales"); cellStyle = styleTextLeft }
            rMkt.createCell(2).cellStyle = styleTextLeft
            sheet.addMergedRegion(org.apache.poi.ss.util.CellRangeAddress(rowIndex - 1, rowIndex - 1, 1, 2))
            rMkt.createCell(3).apply {
                cellFormula = "SUMIF(B3:B$lastDataRow, \"*Marketing*\", E3:E$lastDataRow)"
                cellStyle = styleCurrency
            }
            val rowMktNum = rowIndex

            // Laba Bersih
            val rNet = sheet.createRow(rowIndex++)
            rNet.heightInPoints = 25f
            rNet.createCell(1).apply { setCellValue("LABA BERSIH BULANAN (NET PROFIT)"); cellStyle = styleTotalLabel }
            rNet.createCell(2).cellStyle = styleTotalLabel
            sheet.addMergedRegion(org.apache.poi.ss.util.CellRangeAddress(rowIndex - 1, rowIndex - 1, 1, 2))
            rNet.createCell(3).apply {
                cellFormula = "D$rowGrossNum-(D$rowOpexNum+D$rowMktNum)"
                cellStyle = styleTotalCurrency
            }
            val rowNetNum = rowIndex

            // =========================================================================
            // GAP PEMISAH ANTARA TABEL LABA RUGI & TABEL PEMBAGIAN DIVIDEN (2 Baris Kosong)
            // =========================================================================
            rowIndex += 2

            // =========================================================================
            // KOTAK 2: RENCANA PEMBAGIAN DIVIDEN & TABUNGAN KAS (KOMPAK)
            // =========================================================================
            val rDivH = sheet.createRow(rowIndex++)
            rDivH.heightInPoints = 26f
            rDivH.createCell(1).apply { setCellValue("RENCANA PEMBAGIAN DIVIDEN & TABUNGAN KAS"); cellStyle = styleSummaryHeader }
            rDivH.createCell(2).apply { setCellValue("PORSI"); cellStyle = styleSummaryHeaderCenter }
            rDivH.createCell(3).apply { setCellValue("ESTIMASI NOMINAL"); cellStyle = styleSummaryHeaderCenter }

            val rDiv1 = sheet.createRow(rowIndex++)
            rDiv1.heightInPoints = 22f
            rDiv1.createCell(1).apply { setCellValue("Gaji & Prive Direktur (Om Chudit)"); cellStyle = styleTextLeft }
            rDiv1.createCell(2).apply { setCellValue("30%"); cellStyle = styleTextCenter }
            rDiv1.createCell(3).apply { cellFormula = "0.3*D$rowNetNum"; cellStyle = styleCurrency }

            val rDiv2 = sheet.createRow(rowIndex++)
            rDiv2.heightInPoints = 22f
            rDiv2.createCell(1).apply { setCellValue("Prive Direktur (Andre)"); cellStyle = styleTextLeft }
            rDiv2.createCell(2).apply { setCellValue("30%"); cellStyle = styleTextCenter }
            rDiv2.createCell(3).apply { cellFormula = "0.3*D$rowNetNum"; cellStyle = styleCurrency }

            val rDiv3 = sheet.createRow(rowIndex++)
            rDiv3.heightInPoints = 22f
            rDiv3.createCell(1).apply { setCellValue("Dana Cadangan Tabungan Usaha (Saving)"); cellStyle = styleTextLeft }
            rDiv3.createCell(2).apply { setCellValue("30%"); cellStyle = styleTextCenter }
            rDiv3.createCell(3).apply { cellFormula = "0.3*D$rowNetNum"; cellStyle = styleCurrency }

            val rDiv4 = sheet.createRow(rowIndex++)
            rDiv4.heightInPoints = 22f
            rDiv4.createCell(1).apply { setCellValue("Dana Taktis Cadangan Operasional"); cellStyle = styleTextLeft }
            rDiv4.createCell(2).apply { setCellValue("10%"); cellStyle = styleTextCenter }
            rDiv4.createCell(3).apply { cellFormula = "0.1*D$rowNetNum"; cellStyle = styleCurrency }

            // =========================================================================
            // GAP PEMISAH ANTARA TABEL DIVIDEN & TABEL REKONSILIASI KAS (2 Baris Kosong)
            // =========================================================================
            rowIndex += 2

            // =========================================================================
            // KOTAK 3: REKONSILIASI STATUS SALDO KAS AKHIR (KOMPAK)
            // =========================================================================
            val rBalH = sheet.createRow(rowIndex++)
            rBalH.heightInPoints = 26f
            rBalH.createCell(1).apply { setCellValue("REKONSILIASI STATUS SALDO KAS AKHIR ($monthLabel)"); cellStyle = styleSummaryHeader }
            rBalH.createCell(2).cellStyle = styleSummaryHeader
            rBalH.createCell(3).apply { setCellValue("NOMINAL"); cellStyle = styleSummaryHeaderCenter }
            sheet.addMergedRegion(org.apache.poi.ss.util.CellRangeAddress(rowIndex - 1, rowIndex - 1, 1, 2))

            val rBal1 = sheet.createRow(rowIndex++)
            rBal1.heightInPoints = 22f
            rBal1.createCell(1).apply { setCellValue("Saldo Kas Awal Periode"); cellStyle = styleTextLeft }
            rBal1.createCell(2).cellStyle = styleTextLeft
            sheet.addMergedRegion(org.apache.poi.ss.util.CellRangeAddress(rowIndex - 1, rowIndex - 1, 1, 2))
            rBal1.createCell(3).apply { setCellValue(saldoAwal); cellStyle = styleCurrency }

            val rBal2 = sheet.createRow(rowIndex++)
            rBal2.heightInPoints = 22f
            rBal2.createCell(1).apply { setCellValue("Total Kas Masuk (Debit)"); cellStyle = styleTextLeft }
            rBal2.createCell(2).cellStyle = styleTextLeft
            sheet.addMergedRegion(org.apache.poi.ss.util.CellRangeAddress(rowIndex - 1, rowIndex - 1, 1, 2))
            rBal2.createCell(3).apply { cellFormula = "SUM(D3:D$lastDataRow)"; cellStyle = styleCurrency }

            val rBal3 = sheet.createRow(rowIndex++)
            rBal3.heightInPoints = 22f
            rBal3.createCell(1).apply { setCellValue("Total Kas Keluar (Kredit)"); cellStyle = styleTextLeft }
            rBal3.createCell(2).cellStyle = styleTextLeft
            sheet.addMergedRegion(org.apache.poi.ss.util.CellRangeAddress(rowIndex - 1, rowIndex - 1, 1, 2))
            rBal3.createCell(3).apply { cellFormula = "SUM(E3:E$lastDataRow)"; cellStyle = styleCurrency }

            val rBal4 = sheet.createRow(rowIndex++)
            rBal4.heightInPoints = 25f
            rBal4.createCell(1).apply { setCellValue("SALDO AKHIR KAS RIIL BERJALAN"); cellStyle = styleSummaryHeader }
            rBal4.createCell(2).cellStyle = styleSummaryHeader
            sheet.addMergedRegion(org.apache.poi.ss.util.CellRangeAddress(rowIndex - 1, rowIndex - 1, 1, 2))
            rBal4.createCell(3).apply { cellFormula = "F$lastDataRow"; cellStyle = styleSummaryFormula }

            sheet.setColumnWidth(0, 4800)
            sheet.setColumnWidth(1, 9500)
            sheet.setColumnWidth(2, 19000)
            sheet.setColumnWidth(3, 5600)
            sheet.setColumnWidth(4, 5600)
            sheet.setColumnWidth(5, 6200)
        }

        try {
            workbook.setForceFormulaRecalculation(true)
            workbook.creationHelper.createFormulaEvaluator().evaluateAll()
        } catch (_: Throwable) {}

        val file = File(context.cacheDir, "Cashflow_Buku_Kas_${System.currentTimeMillis()}.xlsx")
        FileOutputStream(file).use { out -> workbook.write(out) }
        workbook.close()
        return file
    }

    fun exportCashflowRingkas(
        context: Context,
        transactions: List<CashflowTransactionEntity>,
        saldoAwal: Double,
        periode: String
    ): File {
        return exportCashflowBukuKas(context, transactions, saldoAwal, periode)
    }

    fun exportCashflowLedgerBulanan(
        context: Context,
        transactions: List<CashflowTransactionEntity>,
        saldoAwalBulan: Double,
        namaBulan: String
    ): File {
        return exportCashflowBukuKas(context, transactions, saldoAwalBulan, namaBulan)
    }

    // Backward-compatibility
    fun exportBarangKeluar(
        context: Context,
        movements: List<StockMovementEntity>,
        products: List<ProductEntity>,
        periodeLabel: String,
        basisHarga: String = "BELI"
    ): File {
        val keluarList = movements.filter { it.tipe.equals("KELUAR", ignoreCase = true) }
        return exportKartuStok(
            context = context,
            movements = keluarList,
            periode = "Keluar_$periodeLabel",
            basisHarga = basisHarga,
            productMap = products.associateBy { it.kodeBarang }
        )
    }

    fun exportBarangMasuk(
        context: Context,
        movements: List<StockMovementEntity>,
        products: List<ProductEntity>,
        periodeLabel: String,
        basisHarga: String = "BELI"
    ): File {
        val masukList = movements.filter { it.tipe.equals("MASUK", ignoreCase = true) }
        return exportKartuStok(
            context = context,
            movements = masukList,
            periode = "Masuk_$periodeLabel",
            basisHarga = basisHarga,
            productMap = products.associateBy { it.kodeBarang }
        )
    }

    fun exportCustomerOrderHistory(
        context: Context,
        customer: CustomerEntity,
        invoices: List<InvoiceEntity>,
        itemsByInvoice: Map<String, List<InvoiceItemEntity>>
    ): File {
        val workbook = XSSFWorkbook()
        val sheet = workbook.createSheet("Riwayat Pesanan")

        val headerFont = workbook.createFont().apply { bold = true; color = IndexedColors.BLACK.index }
        val headerStyle = workbook.createCellStyle().apply {
            setFont(headerFont)
            alignment = org.apache.poi.ss.usermodel.HorizontalAlignment.CENTER
            verticalAlignment = VerticalAlignment.CENTER
            applyHeaderYellow(this)
            borderTop = BorderStyle.THIN
            borderBottom = BorderStyle.THIN
            borderLeft = BorderStyle.THIN
            borderRight = BorderStyle.THIN
        }

        val boldFont = workbook.createFont().apply { bold = true; fontName = "Calibri" }
        val dataFont = workbook.createFont().apply { fontName = "Calibri" }

        val dataStyleText = workbook.createCellStyle().apply {
            setFont(dataFont)
            verticalAlignment = VerticalAlignment.CENTER
            wrapText = true
            borderTop = BorderStyle.THIN
            borderBottom = BorderStyle.THIN
            borderLeft = BorderStyle.THIN
            borderRight = BorderStyle.THIN
        }
        val dataStyleCenter = ExcelStyleHelper.textStyle(workbook, HorizontalAlignment.CENTER)
        val dataStyleQty = ExcelStyleHelper.qtyStyle(workbook)
        val dataStyleRupiah = ExcelStyleHelper.rupiahStyle(workbook)

        val summaryStyle = workbook.createCellStyle().apply {
            setFont(boldFont)
            verticalAlignment = VerticalAlignment.CENTER
            applyHeaderYellow(this)
            borderTop = BorderStyle.THIN
            borderBottom = BorderStyle.THIN
            borderLeft = BorderStyle.THIN
            borderRight = BorderStyle.THIN
        }
        val summaryStyleRupiah = workbook.createCellStyle().apply {
            cloneStyleFrom(summaryStyle)
            alignment = HorizontalAlignment.RIGHT
            dataFormat = workbook.createDataFormat().getFormat(ExcelStyleHelper.RUPIAH_FORMAT)
        }
        val summaryStyleQty = workbook.createCellStyle().apply {
            cloneStyleFrom(summaryStyle)
            alignment = HorizontalAlignment.RIGHT
            dataFormat = workbook.createDataFormat().getFormat(ExcelStyleHelper.QTY_FORMAT)
        }

        // Info Customer
        val infoRow0 = sheet.createRow(0)
        infoRow0.createCell(0).apply { setCellValue("CUSTOMER:"); cellStyle = summaryStyle }
        infoRow0.createCell(1).apply { setCellValue(customer.namaCustomer + (customer.namaBisnis?.let { " ($it)" } ?: "")); cellStyle = dataStyleText }

        val infoRow1 = sheet.createRow(1)
        infoRow1.createCell(0).apply { setCellValue("TELEPON / ALAMAT:"); cellStyle = summaryStyle }
        infoRow1.createCell(1).apply { setCellValue("${customer.phone ?: "-"} | ${customer.alamat ?: "-"}"); cellStyle = dataStyleText }

        // GAP 2 BARIS KOSONG (Row 2 & 3 kosong)
        val headers = arrayOf(
            "No", "Tanggal", "Nomor Invoice", "Item", "Qty", "Total", "Status"
        )
        val hRow = sheet.createRow(4)
        hRow.heightInPoints = 28f
        for ((i, h) in headers.withIndex()) {
            val c = hRow.createCell(i)
            c.setCellValue(h)
            c.cellStyle = headerStyle
        }
        // createFreezePane dinonaktifkan

        var rIdx = 5
        var rowNumber = 1
        var totalAllQty = 0L
        var totalAllNilai = 0.0

        for (inv in invoices.sortedByDescending { it.tanggal }) {
            val items = itemsByInvoice[inv.id].orEmpty()
            val itemNames = if (items.isNotEmpty()) {
                items.joinToString("\n") { "${it.namaBarang} (${Formatters.formatNumber(it.qty)} ${it.unit})" }
            } else {
                "-"
            }
            val invQty = items.sumOf { it.qty.toLong() }
            totalAllQty += invQty
            totalAllNilai += inv.totalAkhir

            val r = sheet.createRow(rIdx++)
            r.heightInPoints = if (items.size > 1) (items.size * 18f).coerceAtLeast(24f) else 22f
            r.createCell(0).apply { setCellValue(rowNumber.toDouble()); setCellStyle(dataStyleQty) }
            r.createCell(1).apply { setCellValue(inv.tanggal); setCellStyle(dataStyleCenter) }
            r.createCell(2).apply { setCellValue(inv.nomorInvoice); setCellStyle(dataStyleText) }
            r.createCell(3).apply { setCellValue(itemNames); setCellStyle(dataStyleText) }
            r.createCell(4).apply { setCellValue(invQty.toDouble()); setCellStyle(dataStyleQty) }
            r.createCell(5).apply { setCellValue(inv.totalAkhir); setCellStyle(dataStyleRupiah) }
            r.createCell(6).apply { setCellValue(inv.statusPesanan); setCellStyle(dataStyleCenter) }

            rowNumber++
        }

        // Summary Row at the bottom
        val summaryRow = sheet.createRow(rIdx)
        summaryRow.heightInPoints = 25f
        val labelCell = summaryRow.createCell(0)
        labelCell.setCellValue("TOTAL RINGKASAN")
        labelCell.cellStyle = summaryStyle

        for (col in 1..3) {
            val emptyCell = summaryRow.createCell(col)
            emptyCell.setCellValue("")
            emptyCell.cellStyle = summaryStyle
        }

        val qtyCell = summaryRow.createCell(4)
        qtyCell.setCellValue(totalAllQty.toDouble())
        qtyCell.cellStyle = summaryStyleQty

        val totalCell = summaryRow.createCell(5)
        totalCell.setCellValue(totalAllNilai)
        totalCell.cellStyle = summaryStyleRupiah

        val statusSummaryCell = summaryRow.createCell(6)
        statusSummaryCell.setCellValue("${invoices.size} Transaksi")
        statusSummaryCell.cellStyle = summaryStyle

        ExcelStyleHelper.autosizeColumns(sheet, headers.size)

        val safeName = customer.namaCustomer.replace(Regex("[^A-Za-z0-9]+"), "_")
        val file = File(context.cacheDir, "Riwayat_${safeName}_${System.currentTimeMillis()}.xlsx")
        FileOutputStream(file).use { out -> workbook.write(out) }
        workbook.close()
        return file
    }

    // ----------------------------------------------------
    // EXPORT MASTERLIST INDOPACK (IDENTIK & LEBIH BAIK DARI SPREADSHEET USER)
    // ----------------------------------------------------
    fun exportMasterlistIndopack(
        context: Context,
        invoicesWithDetails: List<InvoiceWithDetails>,
        productMap: Map<String, ProductEntity>,
        bomMap: Map<String, ProductBomEntity>,
        periode: String,
        biayaNyata: Map<String, com.gudangku.admin.data.repository.BiayaPerPcs> = emptyMap()
    ): File {
        val workbook = XSSFWorkbook()

        val fontHeader = workbook.createFont().apply {
            fontName = "Calibri"
            fontHeightInPoints = 10.toShort()
            bold = true
            color = IndexedColors.BLACK.index
        }
        val fontData = workbook.createFont().apply {
            fontName = "Calibri"
            fontHeightInPoints = 10.toShort()
        }
        val fontBold = workbook.createFont().apply {
            fontName = "Calibri"
            fontHeightInPoints = 10.toShort()
            bold = true
        }

        val styleHeader = workbook.createCellStyle().apply {
            setFont(fontHeader)
            alignment = HorizontalAlignment.CENTER
            verticalAlignment = VerticalAlignment.CENTER
            applyHeaderYellow(this)
            borderBottom = BorderStyle.THIN
            borderTop = BorderStyle.THIN
            borderLeft = BorderStyle.THIN
            borderRight = BorderStyle.THIN
        }

        val styleSectionBanner = workbook.createCellStyle().apply {
            setFont(fontBold)
            alignment = HorizontalAlignment.LEFT
            verticalAlignment = VerticalAlignment.CENTER
            applyHeaderYellow(this)
            borderBottom = BorderStyle.THIN
            borderTop = BorderStyle.THIN
            borderLeft = BorderStyle.THIN
            borderRight = BorderStyle.THIN
        }

        val styleText = workbook.createCellStyle().apply {
            setFont(fontData)
            verticalAlignment = VerticalAlignment.CENTER
            borderBottom = BorderStyle.THIN
            borderTop = BorderStyle.THIN
            borderLeft = BorderStyle.THIN
            borderRight = BorderStyle.THIN
        }

        val styleTextCenter = workbook.createCellStyle().apply {
            setFont(fontData)
            alignment = HorizontalAlignment.CENTER
            verticalAlignment = VerticalAlignment.CENTER
            borderBottom = BorderStyle.THIN
            borderTop = BorderStyle.THIN
            borderLeft = BorderStyle.THIN
            borderRight = BorderStyle.THIN
        }

        val styleDate = workbook.createCellStyle().apply {
            setFont(fontData)
            alignment = HorizontalAlignment.CENTER
            verticalAlignment = VerticalAlignment.CENTER
            dataFormat = workbook.createDataFormat().getFormat(ExcelStyleHelper.DATE_FORMAT)
            borderBottom = BorderStyle.THIN
            borderTop = BorderStyle.THIN
            borderLeft = BorderStyle.THIN
            borderRight = BorderStyle.THIN
        }

        val styleQty = workbook.createCellStyle().apply {
            setFont(fontData)
            alignment = HorizontalAlignment.RIGHT
            verticalAlignment = VerticalAlignment.CENTER
            dataFormat = workbook.createDataFormat().getFormat(ExcelStyleHelper.QTY_FORMAT)
            borderBottom = BorderStyle.THIN
            borderTop = BorderStyle.THIN
            borderLeft = BorderStyle.THIN
            borderRight = BorderStyle.THIN
        }

        val styleRupiah = workbook.createCellStyle().apply {
            setFont(fontData)
            alignment = HorizontalAlignment.RIGHT
            verticalAlignment = VerticalAlignment.CENTER
            dataFormat = workbook.createDataFormat().getFormat(ExcelStyleHelper.RUPIAH_FORMAT)
            borderBottom = BorderStyle.THIN
            borderTop = BorderStyle.THIN
            borderLeft = BorderStyle.THIN
            borderRight = BorderStyle.THIN
        }

        val stylePercent = workbook.createCellStyle().apply {
            setFont(fontData)
            alignment = HorizontalAlignment.RIGHT
            verticalAlignment = VerticalAlignment.CENTER
            dataFormat = workbook.createDataFormat().getFormat(ExcelStyleHelper.PERCENT_FORMAT)
            borderBottom = BorderStyle.THIN
            borderTop = BorderStyle.THIN
            borderLeft = BorderStyle.THIN
            borderRight = BorderStyle.THIN
        }

        val styleWarning = workbook.createCellStyle().apply {
            setFont(fontBold)
            alignment = HorizontalAlignment.RIGHT
            verticalAlignment = VerticalAlignment.CENTER
            dataFormat = workbook.createDataFormat().getFormat(ExcelStyleHelper.PERCENT_FORMAT)
            borderBottom = BorderStyle.THIN
            borderTop = BorderStyle.THIN
            borderLeft = BorderStyle.THIN
            borderRight = BorderStyle.THIN
        }

        val styleSummaryBase = workbook.createCellStyle().apply {
            setFont(fontBold)
            verticalAlignment = VerticalAlignment.CENTER
            applyHeaderYellow(this)
            borderTop = BorderStyle.THIN
            borderBottom = BorderStyle.THIN
            borderLeft = BorderStyle.THIN
            borderRight = BorderStyle.THIN
        }

        val styleSummaryLabel = workbook.createCellStyle().apply {
            cloneStyleFrom(styleSummaryBase)
            alignment = HorizontalAlignment.LEFT
        }

        val styleSummaryQty = workbook.createCellStyle().apply {
            cloneStyleFrom(styleSummaryBase)
            alignment = HorizontalAlignment.RIGHT
            dataFormat = workbook.createDataFormat().getFormat(ExcelStyleHelper.QTY_FORMAT)
        }

        val styleSummaryRupiah = workbook.createCellStyle().apply {
            cloneStyleFrom(styleSummaryBase)
            alignment = HorizontalAlignment.RIGHT
            dataFormat = workbook.createDataFormat().getFormat(ExcelStyleHelper.RUPIAH_FORMAT)
        }

        val styleSummaryPercent = workbook.createCellStyle().apply {
            cloneStyleFrom(styleSummaryBase)
            alignment = HorizontalAlignment.RIGHT
            dataFormat = workbook.createDataFormat().getFormat(ExcelStyleHelper.PERCENT_FORMAT)
        }

        // ==========================================
        // 1. HITUNG DATA AGREGAT UNTUK SEMUA SHEET
        // ==========================================
        var grandQtyPcs = 0L
        var grandQtyDus = 0.0
        var grandOmset = 0.0
        var grandHppTotal = 0.0
        var grandLabaTotal = 0.0
        var grandTerbayar = 0.0
        var grandPiutang = 0.0

        for (invDet in invoicesWithDetails) {
            grandTerbayar += invDet.totalPaid
            grandPiutang += invDet.remainingBalance
            for (itm in invDet.items) {
                val prod = productMap[itm.kodeBarang]
                val bom = bomMap[itm.kodeBarang]
                val uomDus = prod?.uomDusToPcs?.takeIf { it > 0 } ?: 1000
                val qtyPcs = itm.qty
                val qtyDus = qtyPcs.toDouble() / uomDus
                val hJualPcs = itm.hargaSatuan
                val omset = if (invDet.items.size == 1) invDet.invoice.totalAkhir else (if (itm.subtotal > 0) itm.subtotal else hJualPcs * qtyPcs)

                val isItemTutup = itm.itemType == "TUTUP" || itm.namaBarang.contains("Tutup", ignoreCase = true) || itm.namaBarang.contains("Lid", ignoreCase = true)
                val prodTutup = itm.pairedKodeBarang?.let { productMap[it] }
                    ?: invDet.items.find { (it.itemType == "TUTUP" || it.namaBarang.contains("Tutup", ignoreCase = true) || it.namaBarang.contains("Lid", ignoreCase = true)) && it.id != itm.id }?.let { productMap[it.kodeBarang] }

                val mCup = biayaNyata[itm.id]?.cup ?: (if (itm.modalCup > 0) itm.modalCup else (bom?.modalCup ?: (prod?.hargaBeli ?: 0.0)))
                val mTutup = biayaNyata[itm.id]?.tutup ?: (if (itm.modalTutup > 0) itm.modalTutup else (bom?.modalTutup ?: (prodTutup?.hargaBeli ?: 0.0)))
                val mSablon = biayaNyata[itm.id]?.sablon ?: (if (itm.modalSablon > 0) itm.modalSablon else (bom?.modalSablon ?: 0.0))
                val mMarketing = biayaNyata[itm.id]?.marketing ?: (if (itm.feeMarketing > 0) itm.feeMarketing else (bom?.feeMarketing ?: 0.0))
                val mOngkir = biayaNyata[itm.id]?.ongkir ?: (if (itm.ongkirKirim > 0) itm.ongkirKirim else (bom?.ongkirEst ?: 0.0))
                val mDiskon = if (itm.diskonItem > 0) itm.diskonItem else (bom?.diskon ?: 0.0)
                val hppPcs = if (itm.totalModalPerPcs > 0) itm.totalModalPerPcs else maxOf(0.0, mCup + mTutup + mSablon + mMarketing + mOngkir - mDiskon)

                val hppTotal = hppPcs * qtyPcs
                val labaTotal = (hJualPcs - hppPcs) * qtyPcs

                grandQtyPcs += qtyPcs
                grandQtyDus += qtyDus
                grandOmset += omset
                grandHppTotal += hppTotal
                grandLabaTotal += labaTotal
            }
        }

        // =========================================================================
        // SHEET 1: RINGKASAN BISNIS & PIUTANG (DATA SUMMARY - SESUAI CONTOH USER)
        // =========================================================================
        val sheet1 = workbook.createSheet("Ringkasan Bisnis & Piutang")
        var s1RowIdx = 1

        // TABEL 1: POSISI KAS & KPI EKSEKUTIF
        val rTitle = sheet1.createRow(s1RowIdx++)
        rTitle.heightInPoints = 26f
        rTitle.createCell(0).apply { setCellValue("RINGKASAN EKSEKUTIF POSISI KAS & PIUTANG ($periode)"); cellStyle = styleSectionBanner }
        for (c in 1..4) { rTitle.createCell(c).cellStyle = styleSectionBanner }
        sheet1.addMergedRegion(org.apache.poi.ss.util.CellRangeAddress(s1RowIdx - 1, s1RowIdx - 1, 0, 4))

        val kpiItems = listOf(
            "1. Total Omset Penjualan (Terakrual)" to grandOmset,
            "2. Total Kas Masuk Nyata (Sudah Terbayar)" to grandTerbayar,
            "3. Total Sisa Piutang Belum Tertagih" to grandPiutang,
            "4. Total Beban Pokok HPP Produksi" to grandHppTotal,
            "5. Estimasi Laba Kotor Usaha" to grandLabaTotal
        )
        for ((label, valNominal) in kpiItems) {
            val r = sheet1.createRow(s1RowIdx++)
            r.heightInPoints = 22f
            r.createCell(0).apply { setCellValue(label); cellStyle = styleText }
            for (c in 1..3) { r.createCell(c).cellStyle = styleText }
            sheet1.addMergedRegion(org.apache.poi.ss.util.CellRangeAddress(s1RowIdx - 1, s1RowIdx - 1, 0, 3))
            r.createCell(4).apply { setCellValue(valNominal); cellStyle = styleRupiah }
        }

        // Gross Margin %
        val avgMargin = if (grandOmset > 0) (grandLabaTotal / grandOmset) * 100 else 0.0
        val rMarginKpi = sheet1.createRow(s1RowIdx++)
        rMarginKpi.heightInPoints = 23f
        rMarginKpi.createCell(0).apply { setCellValue("6. Rata-Rata Gross Profit Margin (%)"); cellStyle = styleSummaryLabel }
        for (c in 1..3) { rMarginKpi.createCell(c).cellStyle = styleSummaryLabel }
        sheet1.addMergedRegion(org.apache.poi.ss.util.CellRangeAddress(s1RowIdx - 1, s1RowIdx - 1, 0, 3))
        rMarginKpi.createCell(4).apply { setCellValue(avgMargin / 100.0); cellStyle = styleSummaryPercent }

        // =========================================================================
        // GAP PEMISAH 3 BARIS KOSONG ANTARA TABEL 1 & TABEL 2 (MANDATORY GAP)
        // =========================================================================
        s1RowIdx += 3

        // TABEL 2: REKAPITULASI KINERJA PENJUALAN BULANAN (MONTHLY PIVOT)
        val rS2Banner = sheet1.createRow(s1RowIdx++)
        rS2Banner.heightInPoints = 26f
        rS2Banner.createCell(0).apply { setCellValue("REKAPITULASI KINERJA PENJUALAN PER BULAN (MONTHLY PIVOT)"); cellStyle = styleSectionBanner }
        for (c in 1..10) { rS2Banner.createCell(c).cellStyle = styleSectionBanner }
        sheet1.addMergedRegion(org.apache.poi.ss.util.CellRangeAddress(s1RowIdx - 1, s1RowIdx - 1, 0, 10))

        val headersPivot = arrayOf(
            "No", "Bulan Periode", "Total Order", "Qty (Dus)", "Omset Penjualan",
            "Biaya Pokok (HPP)", "Laba Kotor", "Margin (%)", "Kas Terbayar", "Sisa Piutang", "Status Margin"
        )
        val rPivotH = sheet1.createRow(s1RowIdx++)
        rPivotH.heightInPoints = 26f
        for ((idx, h) in headersPivot.withIndex()) {
            rPivotH.createCell(idx).apply { setCellValue(h); cellStyle = styleHeader }
        }

        val groupedByMonth = invoicesWithDetails.groupBy { it.invoice.tanggal.take(7) }
        var noPivot = 1
        val firstPivotDataRow = s1RowIdx

        for ((month, invList) in groupedByMonth.toSortedMap()) {
            var mDus = 0.0
            var mOmset = 0.0
            var mHpp = 0.0
            var mLaba = 0.0
            var mPaid = 0.0
            var mPiutang = 0.0

            for (invDet in invList) {
                mPaid += invDet.totalPaid
                mPiutang += invDet.remainingBalance
                for (itm in invDet.items) {
                    val prod = productMap[itm.kodeBarang]
                    val bom = bomMap[itm.kodeBarang]
                    val uomDus = prod?.uomDusToPcs?.takeIf { it > 0 } ?: 1000
                    val qtyPcs = itm.qty
                    val qtyDus = qtyPcs.toDouble() / uomDus
                    val hJualPcs = itm.hargaSatuan
                    val omset = if (invDet.items.size == 1) invDet.invoice.totalAkhir else (if (itm.subtotal > 0) itm.subtotal else hJualPcs * qtyPcs)

                    val isItemTutup = itm.itemType == "TUTUP" || itm.namaBarang.contains("Tutup", ignoreCase = true) || itm.namaBarang.contains("Lid", ignoreCase = true)
                    val prodTutup = itm.pairedKodeBarang?.let { productMap[it] }
                        ?: invDet.items.find { (it.itemType == "TUTUP" || it.namaBarang.contains("Tutup", ignoreCase = true) || it.namaBarang.contains("Lid", ignoreCase = true)) && it.id != itm.id }?.let { productMap[it.kodeBarang] }

                    val mCup = biayaNyata[itm.id]?.cup ?: (if (itm.modalCup > 0) itm.modalCup else (bom?.modalCup ?: (prod?.hargaBeli ?: 0.0)))
                    val mTutup = biayaNyata[itm.id]?.tutup ?: (if (itm.modalTutup > 0) itm.modalTutup else (bom?.modalTutup ?: (prodTutup?.hargaBeli ?: 0.0)))
                    val mSablon = biayaNyata[itm.id]?.sablon ?: (if (itm.modalSablon > 0) itm.modalSablon else (bom?.modalSablon ?: 0.0))
                    val mMarketing = biayaNyata[itm.id]?.marketing ?: (if (itm.feeMarketing > 0) itm.feeMarketing else (bom?.feeMarketing ?: 0.0))
                    val mOngkir = biayaNyata[itm.id]?.ongkir ?: (if (itm.ongkirKirim > 0) itm.ongkirKirim else (bom?.ongkirEst ?: 0.0))
                    val mDiskon = if (itm.diskonItem > 0) itm.diskonItem else (bom?.diskon ?: 0.0)
                    val hppPcs = if (itm.totalModalPerPcs > 0) itm.totalModalPerPcs else maxOf(0.0, mCup + mTutup + mSablon + mMarketing + mOngkir - mDiskon)

                    mDus += qtyDus
                    mOmset += omset
                    mHpp += hppPcs * qtyPcs
                    mLaba += (hJualPcs - hppPcs) * qtyPcs
                }
            }

            val mMarginPct = if (mOmset > 0) (mLaba / mOmset) * 100 else 0.0
            val isCritical = mMarginPct < 15.0

            val rP = sheet1.createRow(s1RowIdx++)
            rP.heightInPoints = 22f
            rP.createCell(0).apply { setCellValue(noPivot.toDouble()); cellStyle = styleQty }
            rP.createCell(1).apply { setCellValue(month); cellStyle = styleTextCenter }
            rP.createCell(2).apply { setCellValue(invList.size.toDouble()); cellStyle = styleQty }
            rP.createCell(3).apply { setCellValue(mDus); cellStyle = styleQty }
            rP.createCell(4).apply { setCellValue(mOmset); cellStyle = styleRupiah }
            rP.createCell(5).apply { setCellValue(mHpp); cellStyle = styleRupiah }
            rP.createCell(6).apply { setCellValue(mLaba); cellStyle = styleRupiah }
            rP.createCell(7).apply { setCellValue(mMarginPct / 100.0); cellStyle = if (isCritical) styleWarning else stylePercent }
            rP.createCell(8).apply { setCellValue(mPaid); cellStyle = styleRupiah }
            rP.createCell(9).apply { setCellValue(mPiutang); cellStyle = styleRupiah }
            rP.createCell(10).apply { setCellValue(if (isCritical) "⚠️ MARGIN KRITIS" else "SEHAT"); cellStyle = if (isCritical) styleWarning else styleTextCenter }

            noPivot++
        }

        // Summary Row Pivot
        val lastPivotDataRow = s1RowIdx - 1
        val rPivotTot = sheet1.createRow(s1RowIdx++)
        rPivotTot.heightInPoints = 25f
        rPivotTot.createCell(0).apply { setCellValue("TOTAL"); cellStyle = styleSummaryLabel }
        rPivotTot.createCell(1).apply { setCellValue("${groupedByMonth.size} Bulan"); cellStyle = styleSummaryLabel }
        rPivotTot.createCell(2).apply { setCellValue(invoicesWithDetails.size.toDouble()); cellStyle = styleSummaryQty }
        rPivotTot.createCell(3).apply { setCellValue(grandQtyDus); cellStyle = styleSummaryQty }
        rPivotTot.createCell(4).apply { setCellValue(grandOmset); cellStyle = styleSummaryRupiah }
        rPivotTot.createCell(5).apply { setCellValue(grandHppTotal); cellStyle = styleSummaryRupiah }
        rPivotTot.createCell(6).apply { setCellValue(grandLabaTotal); cellStyle = styleSummaryRupiah }
        rPivotTot.createCell(7).apply { setCellValue(avgMargin / 100.0); cellStyle = styleSummaryPercent }
        rPivotTot.createCell(8).apply { setCellValue(grandTerbayar); cellStyle = styleSummaryRupiah }
        rPivotTot.createCell(9).apply { setCellValue(grandPiutang); cellStyle = styleSummaryRupiah }
        rPivotTot.createCell(10).apply { setCellValue("SELESAI"); cellStyle = styleSummaryLabel }

        // =========================================================================
        // GAP PEMISAH 3 BARIS KOSONG ANTARA TABEL 2 & TABEL 3 (MANDATORY GAP)
        // =========================================================================
        s1RowIdx += 3

        // TABEL 3: RINCIAN PIUTANG CUSTOMER BELUM LUNAS
        val rS3Banner = sheet1.createRow(s1RowIdx++)
        rS3Banner.heightInPoints = 26f
        rS3Banner.createCell(0).apply { setCellValue("DAFTAR PIUTANG CUSTOMER BELUM LUNAS"); cellStyle = styleSectionBanner }
        for (c in 1..8) { rS3Banner.createCell(c).cellStyle = styleSectionBanner }
        sheet1.addMergedRegion(org.apache.poi.ss.util.CellRangeAddress(s1RowIdx - 1, s1RowIdx - 1, 0, 8))

        val headersPiutang = arrayOf("No", "No. Invoice", "Tanggal", "Nama Customer", "Lokasi", "Total Nilai Order", "Kas Terbayar", "Sisa Piutang", "Status Tagihan")
        val rPiutH = sheet1.createRow(s1RowIdx++)
        rPiutH.heightInPoints = 26f
        for ((idx, h) in headersPiutang.withIndex()) {
            rPiutH.createCell(idx).apply { setCellValue(h); cellStyle = styleHeader }
        }

        val unpaidInvoices = invoicesWithDetails.filter { it.remainingBalance > 0.0 }.sortedByDescending { it.remainingBalance }
        if (unpaidInvoices.isEmpty()) {
            val rEmpty = sheet1.createRow(s1RowIdx++)
            rEmpty.heightInPoints = 22f
            rEmpty.createCell(0).apply { setCellValue("Selamat! Semua tagihan telah lunas (100% tertagih, tidak ada piutang)."); cellStyle = styleText }
            for (c in 1..8) { rEmpty.createCell(c).cellStyle = styleText }
            sheet1.addMergedRegion(org.apache.poi.ss.util.CellRangeAddress(s1RowIdx - 1, s1RowIdx - 1, 0, 8))
        } else {
            var noPiut = 1
            for (invDet in unpaidInvoices) {
                val rU = sheet1.createRow(s1RowIdx++)
                rU.heightInPoints = 22f
                val custName = invDet.customer?.namaBisnis?.takeIf { it.isNotBlank() } ?: (invDet.customer?.namaCustomer ?: "-")
                val lokasi = invDet.customer?.lokasi ?: (invDet.customer?.alamat ?: "-")

                rU.createCell(0).apply { setCellValue(noPiut.toDouble()); cellStyle = styleQty }
                rU.createCell(1).apply { setCellValue(invDet.invoice.nomorInvoice); cellStyle = styleText }
                rU.createCell(2).apply { setCellValue(invDet.invoice.tanggal); cellStyle = styleDate }
                rU.createCell(3).apply { setCellValue(custName); cellStyle = styleText }
                rU.createCell(4).apply { setCellValue(lokasi); cellStyle = styleText }
                rU.createCell(5).apply { setCellValue(invDet.invoice.totalAkhir); cellStyle = styleRupiah }
                rU.createCell(6).apply { setCellValue(invDet.totalPaid); cellStyle = styleRupiah }
                rU.createCell(7).apply { setCellValue(invDet.remainingBalance); cellStyle = styleRupiah }
                rU.createCell(8).apply { setCellValue(invDet.paymentStatus); cellStyle = styleTextCenter }
                noPiut++
            }
        }

        ExcelStyleHelper.autosizeColumns(sheet1, 11)

        // =========================================================================
        // SHEET 2: MASTER LIST OF CUSTOMER (31 KOLOM IDENTIK TEMPLATE PABRIK)
        // =========================================================================
        val sheet2 = workbook.createSheet("Master List of Customer")

        val headers = arrayOf(
            "Nomor Order", "Tanggal", "Tahun", "Bulan", "Customer", "Lokasi",
            "Jenis/Material Body", "Warna", "Jenis/Material Tutup", "Warna Tutup", "Size Cup", "Print/Sablon",
            "Jumlah (Dus)", "QTY (Pcs)", "Modal Cup", "Modal Tutup", "Modal Sablon", "Marketing",
            "Ongkir", "Diskon", "Total Modal\n(per pcs)", "Harga Jual\n(per pcs)", "Profit\n(per pcs)",
            "Total Modal\n(Jumlah orderan)", "Omset", "Profit\n(Jumlah orderan)", "Margin",
            "Note / Evaluasi", "Pembayaran 1 (DP)", "Pembayaran 2", "Sisa Piutang"
        )

        val hRow = sheet2.createRow(1)
        hRow.heightInPoints = 28f
        for ((idx, h) in headers.withIndex()) {
            val cell = hRow.createCell(idx)
            cell.setCellValue(h)
            cell.cellStyle = styleHeader
        }
        // createFreezePane dinonaktifkan

        var r2Idx = 2
        for (invDetails in invoicesWithDetails.sortedBy { it.invoice.tanggal }) {
            val inv = invDetails.invoice
            val cust = invDetails.customer
            val customerName = cust?.namaBisnis?.takeIf { it.isNotBlank() } ?: (cust?.namaCustomer?.takeIf { it.isNotBlank() } ?: "-")
            val lokasiCustomer = cust?.lokasi?.takeIf { it.isNotBlank() } ?: (cust?.alamat?.takeIf { it.isNotBlank() } ?: "-")

            val dateParts = inv.tanggal.trim().split("-")
            val tahunStr = if (dateParts.isNotEmpty()) dateParts[0] else "2025"
            val bulanNum = if (dateParts.size >= 2) dateParts[1] else "01"
            val bulanNama = when (bulanNum) {
                "01" -> "January"; "02" -> "February"; "03" -> "March"; "04" -> "April"
                "05" -> "May"; "06" -> "June"; "07" -> "July"; "08" -> "August"
                "09" -> "September"; "10" -> "October"; "11" -> "November"; "12" -> "December"
                else -> "May"
            }

            val items = invDetails.items.ifEmpty {
                listOf(
                    InvoiceItemEntity(
                        id = "DUMMY-${inv.id}",
                        invoiceId = inv.id,
                        no = 1,
                        kodeBarang = "-",
                        namaBarang = "Pesanan Khusus",
                        qty = 1000,
                        hargaSatuan = inv.totalAkhir / 1000.0,
                        subtotal = inv.totalAkhir
                    )
                )
            }

            for ((itemIdx, itm) in items.withIndex()) {
                val prod = productMap[itm.kodeBarang]
                val bom = bomMap[itm.kodeBarang]
                val uomDus = prod?.uomDusToPcs?.takeIf { it > 0 } ?: 1000
                val qtyPcs = itm.qty
                val qtyDus = qtyPcs.toDouble() / uomDus
                val hJualPcs = itm.hargaSatuan
                val omset = if (items.size == 1) inv.totalAkhir else (if (itm.subtotal > 0) itm.subtotal else hJualPcs * qtyPcs)

                val isItemTutup = itm.itemType == "TUTUP" || itm.namaBarang.contains("Tutup", ignoreCase = true) || itm.namaBarang.contains("Lid", ignoreCase = true)
                val prodTutup = itm.pairedKodeBarang?.let { productMap[it] }
                    ?: items.find { (it.itemType == "TUTUP" || it.namaBarang.contains("Tutup", ignoreCase = true) || it.namaBarang.contains("Lid", ignoreCase = true)) && it.id != itm.id }?.let { productMap[it.kodeBarang] }

                val materialBody = if (isItemTutup) "" else {
                    prod?.material?.takeIf { it.isNotBlank() && it != "-" }
                        ?: (if (itm.namaBarang.contains("Injection", true)) "PP Injection Flat" else (prod?.kategori ?: "PP Oval"))
                }
                val warnaBody = if (isItemTutup) "" else {
                    prod?.warna?.takeIf { it.isNotBlank() && it != "-" } ?: ""
                }

                val materialTutup = if (isItemTutup) {
                    prod?.namaBarang?.takeIf { it.isNotBlank() && it != "-" } ?: (prod?.material ?: "")
                } else {
                    prodTutup?.namaBarang?.takeIf { it.isNotBlank() && it != "-" }
                        ?: (prodTutup?.material?.takeIf { it.isNotBlank() && it != "-" } ?: "")
                }

                val warnaTutup = if (isItemTutup) {
                    prod?.warna?.takeIf { it.isNotBlank() && it != "-" } ?: ""
                } else {
                    itm.warnaTutup?.takeIf { it.isNotBlank() && it != "-" }
                        ?: (prodTutup?.warna?.takeIf { it.isNotBlank() && it != "-" } ?: "")
                }
                val sizeCup = prod?.ukuran?.takeIf { it.isNotBlank() && it != "-" }
                    ?: (Regex("(\\d+OZ)", RegexOption.IGNORE_CASE).find(itm.namaBarang)?.value ?: "14OZ")
                val printSablon = if (itm.printSablon == "Polos") {
                    "Polos"
                } else {
                    val w = itm.warnaSablon?.takeIf { it.isNotBlank() && it != "-" }
                    if (w != null) "Sablon ($w)" else (itm.printSablon ?: "Sablon 1 Warna")
                }

                val mCup = biayaNyata[itm.id]?.cup ?: (if (itm.modalCup > 0) itm.modalCup else (bom?.modalCup ?: (prod?.hargaBeli ?: 0.0)))
                val mTutup = biayaNyata[itm.id]?.tutup ?: (if (itm.modalTutup > 0) itm.modalTutup else (bom?.modalTutup ?: (prodTutup?.hargaBeli ?: 0.0)))
                val mSablon = biayaNyata[itm.id]?.sablon ?: (if (itm.modalSablon > 0) itm.modalSablon else (bom?.modalSablon ?: 0.0))
                val mMarketing = biayaNyata[itm.id]?.marketing ?: (if (itm.feeMarketing > 0) itm.feeMarketing else (bom?.feeMarketing ?: 0.0))
                val mOngkir = biayaNyata[itm.id]?.ongkir ?: (if (itm.ongkirKirim > 0) itm.ongkirKirim else (bom?.ongkirEst ?: 0.0))
                val mDiskon = if (itm.diskonItem > 0) itm.diskonItem else (bom?.diskon ?: 0.0)

                val hppPcs = if (itm.totalModalPerPcs > 0) itm.totalModalPerPcs else maxOf(0.0, mCup + mTutup + mSablon + mMarketing + mOngkir - mDiskon)
                val hppOrderTotal = hppPcs * qtyPcs
                val labaPcs = hJualPcs - hppPcs
                val labaOrderTotal = labaPcs * qtyPcs
                val marginPct = if (hJualPcs > 0) (labaPcs / hJualPcs) * 100 else 0.0
                val isCriticalMargin = hJualPcs > 0 && marginPct < 15.0

                val analysisTag = when {
                    marginPct < 0 -> "⚠️ RUGI"
                    isCriticalMargin -> "⚠️ MARGIN KRITIS (<15%)"
                    marginPct >= 25.0 -> "BAGUS (>=25%)"
                    else -> "STANDAR"
                }

                val row = sheet2.createRow(r2Idx++)
                row.heightInPoints = 22f
                row.createCell(0).apply { setCellValue(inv.nomorInvoice); cellStyle = styleText }
                row.createCell(1).apply { setCellValue(inv.tanggal); cellStyle = styleDate }
                row.createCell(2).apply { setCellValue(tahunStr); cellStyle = styleTextCenter }
                row.createCell(3).apply { setCellValue(bulanNama); cellStyle = styleTextCenter }
                row.createCell(4).apply { setCellValue(customerName); cellStyle = styleText }
                row.createCell(5).apply { setCellValue(lokasiCustomer); cellStyle = styleText }
                row.createCell(6).apply { setCellValue(materialBody); cellStyle = styleText }
                row.createCell(7).apply { setCellValue(warnaBody); cellStyle = styleText }
                row.createCell(8).apply { setCellValue(materialTutup); cellStyle = styleText }
                row.createCell(9).apply { setCellValue(warnaTutup); cellStyle = styleText }
                row.createCell(10).apply { setCellValue(sizeCup); cellStyle = styleTextCenter }
                row.createCell(11).apply { setCellValue(printSablon); cellStyle = styleText }
                row.createCell(12).apply { setCellValue(qtyDus); cellStyle = styleQty }
                row.createCell(13).apply { setCellValue(qtyPcs.toDouble()); cellStyle = styleQty }
                row.createCell(14).apply { setCellValue(mCup); cellStyle = styleRupiah }
                row.createCell(15).apply { setCellValue(mTutup); cellStyle = styleRupiah }
                row.createCell(16).apply { setCellValue(mSablon); cellStyle = styleRupiah }
                row.createCell(17).apply { setCellValue(mMarketing); cellStyle = styleRupiah }
                row.createCell(18).apply { setCellValue(mOngkir); cellStyle = styleRupiah }
                row.createCell(19).apply { setCellValue(mDiskon); cellStyle = styleRupiah }
                row.createCell(20).apply { setCellValue(hppPcs); cellStyle = styleRupiah }
                row.createCell(21).apply { setCellValue(hJualPcs); cellStyle = styleRupiah }
                row.createCell(22).apply { setCellValue(labaPcs); cellStyle = styleRupiah }
                row.createCell(23).apply { setCellValue(hppOrderTotal); cellStyle = styleRupiah }
                row.createCell(24).apply { setCellValue(omset); cellStyle = styleRupiah }
                row.createCell(25).apply { setCellValue(labaOrderTotal); cellStyle = styleRupiah }
                row.createCell(26).apply { setCellValue(marginPct / 100.0); cellStyle = if (isCriticalMargin) styleWarning else stylePercent }

                val noteText = buildString {
                    append(analysisTag)
                    inv.catatan?.takeIf { it.isNotBlank() }?.let { append(" | $it") }
                }
                row.createCell(27).apply { setCellValue(noteText); cellStyle = styleText }

                if (itemIdx == 0) {
                    val realPay1 = invDetails.payments.getOrNull(0)?.jumlah ?: invDetails.totalPaid
                    val realPay2 = invDetails.payments.getOrNull(1)?.jumlah ?: 0.0
                    row.createCell(28).apply { setCellValue(realPay1); cellStyle = styleRupiah }
                    row.createCell(29).apply { setCellValue(realPay2); cellStyle = styleRupiah }
                    row.createCell(30).apply { setCellValue(invDetails.remainingBalance); cellStyle = styleRupiah }
                } else {
                    row.createCell(28).apply { setCellValue(0.0); cellStyle = styleRupiah }
                    row.createCell(29).apply { setCellValue(0.0); cellStyle = styleRupiah }
                    row.createCell(30).apply { setCellValue(0.0); cellStyle = styleRupiah }
                }
            }
        }

        // Summary Row Sheet 2
        val sRow = sheet2.createRow(r2Idx)
        sRow.heightInPoints = 25f
        sRow.createCell(0).apply { setCellValue("TOTAL KESELURUHAN"); cellStyle = styleSummaryLabel }
        for (col in 1..11) {
            sRow.createCell(col).apply { setCellValue(""); cellStyle = styleSummaryLabel }
        }
        sRow.createCell(12).apply { setCellValue(grandQtyDus); cellStyle = styleSummaryQty }
        sRow.createCell(13).apply { setCellValue(grandQtyPcs.toDouble()); cellStyle = styleSummaryQty }
        for (col in 14..22) {
            sRow.createCell(col).apply { setCellValue(0.0); cellStyle = styleSummaryRupiah }
        }
        sRow.createCell(23).apply { setCellValue(grandHppTotal); cellStyle = styleSummaryRupiah }
        sRow.createCell(24).apply { setCellValue(grandOmset); cellStyle = styleSummaryRupiah }
        sRow.createCell(25).apply { setCellValue(grandLabaTotal); cellStyle = styleSummaryRupiah }
        sRow.createCell(26).apply { setCellValue(avgMargin / 100.0); cellStyle = styleSummaryPercent }
        sRow.createCell(27).apply { setCellValue("${invoicesWithDetails.size} Order"); cellStyle = styleSummaryLabel }
        sRow.createCell(28).apply { setCellValue(grandTerbayar); cellStyle = styleSummaryRupiah }
        sRow.createCell(29).apply { setCellValue(0.0); cellStyle = styleSummaryRupiah }
        sRow.createCell(30).apply { setCellValue(grandPiutang); cellStyle = styleSummaryRupiah }

        ExcelStyleHelper.autosizeColumns(sheet2, 31)

        // =========================================================================
        // SHEET 3: AUDIT & KONTROL MARGIN KRITIS (< 15%)
        // =========================================================================
        val sheet3 = workbook.createSheet("Audit & Kontrol Margin Kritis")
        var s3RowIdx = 1

        val rAuditBanner = sheet3.createRow(s3RowIdx++)
        rAuditBanner.heightInPoints = 26f
        rAuditBanner.createCell(0).apply { setCellValue("AUDIT RISIKO & ORDER DENGAN MARGIN KRITIS (< 15%)"); cellStyle = styleSectionBanner }
        for (c in 1..8) { rAuditBanner.createCell(c).cellStyle = styleSectionBanner }
        sheet3.addMergedRegion(org.apache.poi.ss.util.CellRangeAddress(s3RowIdx - 1, s3RowIdx - 1, 0, 8))

        val critHeaders = arrayOf("No", "Tanggal", "No Invoice", "Customer", "Barang", "Harga Jual", "Total HPP", "Margin (%)", "Potensi Risiko & Rekomendasi")
        val critHRow = sheet3.createRow(s3RowIdx++)
        critHRow.heightInPoints = 26f
        for ((idx, h) in critHeaders.withIndex()) {
            critHRow.createCell(idx).apply { setCellValue(h); cellStyle = styleHeader }
        }

        var critNo = 1
        for (invDet in invoicesWithDetails) {
            for (itm in invDet.items) {
                val prod = productMap[itm.kodeBarang]
                val bom = bomMap[itm.kodeBarang]
                val hJual = itm.hargaSatuan
                val isItemTutup = itm.itemType == "TUTUP" || itm.namaBarang.contains("Tutup", ignoreCase = true) || itm.namaBarang.contains("Lid", ignoreCase = true)
                val prodTutup = itm.pairedKodeBarang?.let { productMap[it] }
                    ?: invDet.items.find { (it.itemType == "TUTUP" || it.namaBarang.contains("Tutup", ignoreCase = true) || it.namaBarang.contains("Lid", ignoreCase = true)) && it.id != itm.id }?.let { productMap[it.kodeBarang] }

                val mCup = biayaNyata[itm.id]?.cup ?: (if (itm.modalCup > 0) itm.modalCup else (bom?.modalCup ?: (prod?.hargaBeli ?: 0.0)))
                val mTutup = biayaNyata[itm.id]?.tutup ?: (if (itm.modalTutup > 0) itm.modalTutup else (bom?.modalTutup ?: (prodTutup?.hargaBeli ?: 0.0)))
                val mSablon = biayaNyata[itm.id]?.sablon ?: (if (itm.modalSablon > 0) itm.modalSablon else (bom?.modalSablon ?: 0.0))
                val mMarketing = biayaNyata[itm.id]?.marketing ?: (if (itm.feeMarketing > 0) itm.feeMarketing else (bom?.feeMarketing ?: 0.0))
                val mOngkir = biayaNyata[itm.id]?.ongkir ?: (if (itm.ongkirKirim > 0) itm.ongkirKirim else (bom?.ongkirEst ?: 0.0))
                val mDiskon = if (itm.diskonItem > 0) itm.diskonItem else (bom?.diskon ?: 0.0)
                val hppPcs = if (itm.totalModalPerPcs > 0) itm.totalModalPerPcs else maxOf(0.0, mCup + mTutup + mSablon + mMarketing + mOngkir - mDiskon)

                val labaPcs = hJual - hppPcs
                val marginPct = if (hJual > 0) (labaPcs / hJual) * 100 else 0.0

                if (hJual > 0 && marginPct < 15.0) {
                    val r = sheet3.createRow(s3RowIdx++)
                    r.heightInPoints = 22f
                    r.createCell(0).apply { setCellValue(critNo.toDouble()); cellStyle = styleQty }
                    r.createCell(1).apply { setCellValue(invDet.invoice.tanggal); cellStyle = styleDate }
                    r.createCell(2).apply { setCellValue(invDet.invoice.nomorInvoice); cellStyle = styleText }
                    r.createCell(3).apply { setCellValue(invDet.customer?.namaCustomer ?: "-"); cellStyle = styleText }
                    r.createCell(4).apply { setCellValue(itm.namaBarang); cellStyle = styleText }
                    r.createCell(5).apply { setCellValue(hJual); cellStyle = styleRupiah }
                    r.createCell(6).apply { setCellValue(hppPcs); cellStyle = styleRupiah }
                    r.createCell(7).apply { setCellValue(marginPct / 100.0); cellStyle = styleWarning }
                    r.createCell(8).apply {
                        setCellValue(if (marginPct < 0) "⚠️ TEKOR! Harga jual di bawah modal!" else "⚠️ Margin tipis (<15%), rentan tergerus ongkir!")
                        cellStyle = styleText
                    }
                    critNo++
                }
            }
        }

        if (critNo == 1) {
            val emptyCritRow = sheet3.createRow(s3RowIdx)
            emptyCritRow.heightInPoints = 22f
            emptyCritRow.createCell(0).apply { setCellValue("Selamat! Semua order berada di atas margin aman (> 15%). Portofolio usaha sehat."); cellStyle = styleText }
            for (c in 1..8) { emptyCritRow.createCell(c).cellStyle = styleText }
            sheet3.addMergedRegion(org.apache.poi.ss.util.CellRangeAddress(s3RowIdx, s3RowIdx, 0, 8))
        }

        ExcelStyleHelper.autosizeColumns(sheet3, 9)

        // Simpan file Excel
        val file = File(context.cacheDir, "Masterlist_Indopack_${periode.replace(" ", "_").replace(".", "_")}_${System.currentTimeMillis()}.xlsx")
        FileOutputStream(file).use { out -> workbook.write(out) }
        workbook.close()
        return file
    }

    // ----------------------------------------------------
    // TEMPLATE & IMPORT EXCEL: MASTER DATA BARANG MASSAL
    // ----------------------------------------------------

    /**
     * Membuat template Excel (.xlsx) resmi untuk pengisian Master Data Barang secara massal.
     * Dilengkapi 2 baris contoh format pengisian yang valid.
     */
    fun generateTemplateMasterBarang(context: Context): File {
        val workbook = XSSFWorkbook()
        val sheet = workbook.createSheet("Template Master Barang")

        val headerFont = workbook.createFont().apply {
            bold = true
            fontName = "Calibri"
        }
        val headerStyle = workbook.createCellStyle().apply {
            setFont(headerFont)
            alignment = HorizontalAlignment.CENTER
            verticalAlignment = VerticalAlignment.CENTER
            borderTop = BorderStyle.THIN
            borderBottom = BorderStyle.THIN
            borderLeft = BorderStyle.THIN
            borderRight = BorderStyle.THIN
        }

        val noteFont = workbook.createFont().apply {
            fontName = "Calibri"
        }
        val noteStyle = workbook.createCellStyle().apply {
            setFont(noteFont)
            borderTop = BorderStyle.THIN
            borderBottom = BorderStyle.THIN
            borderLeft = BorderStyle.THIN
            borderRight = BorderStyle.THIN
        }

        val headers = arrayOf(
            "Kode Barang (*)", "Nama Barang (*)", "Kategori (BODY/TUTUP)", "Merk",
            "Material", "Bottom Type", "Model", "Ukuran", "Warna",
            "Harga Beli (Rp)", "Harga Jual (Rp)", "Stok Awal (Pcs)", "Reorder Point (Pcs)"
        )

        val headerRow = sheet.createRow(1)
        for ((idx, title) in headers.withIndex()) {
            val cell = headerRow.createCell(idx)
            cell.setCellValue(title)
            cell.cellStyle = headerStyle
        }
        // createFreezePane dinonaktifkan

        // Contoh Baris 1: Cup
        val sampleRow1 = sheet.createRow(2)
        sampleRow1.createCell(0).apply { setCellValue("CUP-16-OVAL-7G"); cellStyle = noteStyle }
        sampleRow1.createCell(1).apply { setCellValue("Cup Oval 16oz (7gr)"); cellStyle = noteStyle }
        sampleRow1.createCell(2).apply { setCellValue("BODY"); cellStyle = noteStyle }
        sampleRow1.createCell(3).apply { setCellValue("Indopack"); cellStyle = noteStyle }
        sampleRow1.createCell(4).apply { setCellValue("PP"); cellStyle = noteStyle }
        sampleRow1.createCell(5).apply { setCellValue("Oval"); cellStyle = noteStyle }
        sampleRow1.createCell(6).apply { setCellValue("Cup Oval"); cellStyle = noteStyle }
        sampleRow1.createCell(7).apply { setCellValue("16oz (7gr)"); cellStyle = noteStyle }
        sampleRow1.createCell(8).apply { setCellValue("BENING"); cellStyle = noteStyle }
        sampleRow1.createCell(9).apply { setCellValue(539.0); cellStyle = noteStyle }
        sampleRow1.createCell(10).apply { setCellValue(1250.0); cellStyle = noteStyle }
        sampleRow1.createCell(11).apply { setCellValue(5000.0); cellStyle = noteStyle }
        sampleRow1.createCell(12).apply { setCellValue(1000.0); cellStyle = noteStyle }

        // Contoh Baris 2: Tutup
        val sampleRow2 = sheet.createRow(3)
        sampleRow2.createCell(0).apply { setCellValue("LID-DOME-95MM"); cellStyle = noteStyle }
        sampleRow2.createCell(1).apply { setCellValue("Tutup Dome 95mm (3gr)"); cellStyle = noteStyle }
        sampleRow2.createCell(2).apply { setCellValue("TUTUP"); cellStyle = noteStyle }
        sampleRow2.createCell(3).apply { setCellValue("Indopack"); cellStyle = noteStyle }
        sampleRow2.createCell(4).apply { setCellValue("PET"); cellStyle = noteStyle }
        sampleRow2.createCell(5).apply { setCellValue("Dome"); cellStyle = noteStyle }
        sampleRow2.createCell(6).apply { setCellValue("Lid Dome"); cellStyle = noteStyle }
        sampleRow2.createCell(7).apply { setCellValue("95mm"); cellStyle = noteStyle }
        sampleRow2.createCell(8).apply { setCellValue("BENING"); cellStyle = noteStyle }
        sampleRow2.createCell(9).apply { setCellValue(325.0); cellStyle = noteStyle }
        sampleRow2.createCell(10).apply { setCellValue(450.0); cellStyle = noteStyle }
        sampleRow2.createCell(11).apply { setCellValue(5000.0); cellStyle = noteStyle }
        sampleRow2.createCell(12).apply { setCellValue(1000.0); cellStyle = noteStyle }

        // Auto width
        for (c in headers.indices) {
            sheet.setColumnWidth(c, 5200)
        }

        val file = File(context.cacheDir, "Template_Master_Barang_Indopack_${System.currentTimeMillis()}.xlsx")
        FileOutputStream(file).use { out -> workbook.write(out) }
        workbook.close()
        return file
    }

    /**
     * Membaca file Excel import master barang dari pengguna.
     * Mengelompokkan produk menjadi produk baru dan produk yang diperbarui (jika kode sudah ada).
     */
    fun parseImportMasterBarangExcel(
        inputStream: InputStream,
        existingProducts: List<ProductEntity>
    ): ParsedImportMasterBarang {
        val newProducts = mutableListOf<ProductEntity>()
        val updatedProducts = mutableListOf<ProductEntity>()
        val errors = mutableListOf<String>()
        val existingMap = existingProducts.associateBy { it.kodeBarang.trim().lowercase() }

        try {
            val workbook = WorkbookFactory.create(inputStream)
            val sheet = workbook.getSheetAt(0)
            if (sheet.lastRowNum < 1) {
                return ParsedImportMasterBarang(emptyList(), emptyList(), 0, listOf("File Excel tidak memiliki data baris!"))
            }

            var headerRow: Row? = null
            var headerRowIdx = 0
            for (r in 0..minOf(4, sheet.lastRowNum)) {
                val row = sheet.getRow(r) ?: continue
                for (c in 0 until row.lastCellNum) {
                    val cellVal = row.getCell(c)?.toString()?.trim()?.lowercase() ?: ""
                    if (cellVal.contains("kode")) {
                        headerRow = row
                        headerRowIdx = r
                        break
                    }
                }
                if (headerRow != null) break
            }

            if (headerRow == null) {
                return ParsedImportMasterBarang(emptyList(), emptyList(), 0, listOf("Kolom 'Kode Barang' tidak ditemukan pada baris 1-5 Excel!"))
            }

            var colKode = -1
            var colNama = -1
            var colKategori = -1
            var colMerk = -1
            var colMaterial = -1
            var colBottom = -1
            var colModel = -1
            var colUkuran = -1
            var colWarna = -1
            var colHargaBeli = -1
            var colHargaJual = -1
            var colStok = -1
            var colRop = -1

            for (c in 0 until headerRow.lastCellNum) {
                val headerName = headerRow.getCell(c)?.toString()?.trim()?.lowercase() ?: ""
                when {
                    headerName.contains("kode") -> colKode = c
                    headerName.contains("nama") -> colNama = c
                    headerName.contains("kategori") -> colKategori = c
                    headerName.contains("merk") -> colMerk = c
                    headerName.contains("material") || headerName.contains("bahan") -> colMaterial = c
                    headerName.contains("bottom") -> colBottom = c
                    headerName.contains("model") -> colModel = c
                    headerName.contains("ukuran") || headerName.contains("size") -> colUkuran = c
                    headerName.contains("warna") -> colWarna = c
                    headerName.contains("beli") || headerName.contains("modal") || headerName.contains("hpp") -> colHargaBeli = c
                    headerName.contains("jual") || headerName.contains("harga") -> {
                        if (colHargaJual == -1) colHargaJual = c
                    }
                    headerName.contains("stok") || headerName.contains("qty") || headerName.contains("jumlah") -> colStok = c
                    headerName.contains("reorder") || headerName.contains("rop") || headerName.contains("point") -> colRop = c
                }
            }

            if (colKode == -1) {
                return ParsedImportMasterBarang(emptyList(), emptyList(), 0, listOf("Kolom 'Kode Barang' tidak ditemukan di header!"))
            }

            for (r in (headerRowIdx + 1)..sheet.lastRowNum) {
                val row = sheet.getRow(r) ?: continue
                val kodeCell = row.getCell(colKode) ?: continue
                val rawKode = kodeCell.toString().trim()
                if (rawKode.isEmpty() || rawKode.startsWith("contoh", ignoreCase = true)) continue

                val rawNama = if (colNama != -1) row.getCell(colNama)?.toString()?.trim().orEmpty().ifEmpty { rawKode } else rawKode

                val rawKategoriCell = if (colKategori != -1) row.getCell(colKategori)?.toString()?.trim().orEmpty().uppercase() else ""
                val kategori = when {
                    rawKategoriCell.isNotEmpty() -> rawKategoriCell
                    rawKode.startsWith("CAP-", ignoreCase = true) || rawKode.startsWith("LID-", ignoreCase = true) -> "TUTUP"
                    else -> "BODY"
                }

                val rawMerk = if (colMerk != -1) row.getCell(colMerk)?.toString()?.trim().orEmpty().ifEmpty { "Indopack" } else "Indopack"
                val rawMaterial = if (colMaterial != -1) row.getCell(colMaterial)?.toString()?.trim().orEmpty().ifEmpty { "PP" } else "PP"
                val rawBottom = if (colBottom != -1) row.getCell(colBottom)?.toString()?.trim().orEmpty().ifEmpty { "Flat" } else "Flat"
                val rawModel = if (colModel != -1) row.getCell(colModel)?.toString()?.trim().orEmpty().ifEmpty { "-" } else "-"
                val rawUkuran = if (colUkuran != -1) row.getCell(colUkuran)?.toString()?.trim().orEmpty().ifEmpty { "-" } else "-"
                val rawWarna = if (colWarna != -1) row.getCell(colWarna)?.toString()?.trim().orEmpty().ifEmpty { "BENING" } else "BENING"

                fun parseNumericCell(colIdx: Int): Double {
                    if (colIdx == -1) return 0.0
                    val cell = row.getCell(colIdx) ?: return 0.0
                    return when (cell.cellType) {
                        CellType.NUMERIC -> cell.numericCellValue
                        CellType.STRING -> cell.stringCellValue.replace("Rp", "").replace(".", "").replace(",", ".").trim().toDoubleOrNull() ?: 0.0
                        else -> 0.0
                    }
                }

                val hBeli = parseNumericCell(colHargaBeli)
                val hJual = parseNumericCell(colHargaJual)
                val stok = parseNumericCell(colStok).toInt()
                val rop = if (colRop != -1) parseNumericCell(colRop).toInt().takeIf { it > 0 } ?: 1000 else 1000

                val existing = existingMap[rawKode.lowercase()]
                val product = ProductEntity(
                    kodeBarang = rawKode,
                    namaBarang = rawNama,
                    merk = rawMerk,
                    material = rawMaterial,
                    bottomType = rawBottom,
                    model = rawModel,
                    ukuran = rawUkuran,
                    warna = rawWarna,
                    harga = hJual,
                    hargaJual = hJual,
                    hargaBeli = if (hBeli > 0) hBeli else (existing?.hargaBeli ?: 0.0),
                    isHargaBeliEstimasi = false,
                    stockQty = if (colStok != -1) stok else (existing?.stockQty ?: 0),
                    kategori = kategori,
                    reorderPoint = rop,
                    updatedAt = System.currentTimeMillis()
                )

                if (existing != null) {
                    updatedProducts.add(product)
                } else {
                    newProducts.add(product)
                }
            }

            workbook.close()
        } catch (e: Exception) {
            errors.add("Error membaca file Excel: ${e.message}")
        }

        return ParsedImportMasterBarang(
            newProducts = newProducts,
            updatedProducts = updatedProducts,
            totalProcessed = newProducts.size + updatedProducts.size,
            errors = errors
        )
    }
}