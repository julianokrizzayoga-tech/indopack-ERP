package com.gudangku.admin.utils

import org.apache.poi.ss.usermodel.*
import org.apache.poi.ss.util.CellReference

/**
 * Helper styling Excel yang DIPAKAI ULANG oleh semua fitur export di
 * aplikasi (Masterlist HPP BOM, Rekap Mutasi Stok, Kartu Stok, Master
 * Katalog Barang, Buku Kas, Restock Masuk, Stock Opname, Kinerja
 * Operator) supaya hasilnya konsisten & rapi di semua modul laporan.
 *
 * Aturan styling:
 * - TIDAK ADA baris judul laporan di atas tabel. Baris 1 = header
 *   kolom langsung.
 * - POLOS. Tidak ada fill warna sama sekali di header maupun body
 *   (tidak abu-abu, tidak warna apa pun untuk dekorasi). Satu-satunya
 *   pengecualian adalah warningStyle(), dipakai HANYA untuk kasus yang
 *   memang sudah jadi spesifikasi fungsional (stok MINUS, margin
 *   kritis) — bukan untuk mempercantik tampilan biasa.
 * - Header di-bold, border tipis di semua sel data, freeze pane tepat
 *   di bawah header, kolom auto-resize menyesuaikan isi.
 */
object ExcelStyleHelper {

    private const val FONT_NAME = "Calibri"
    const val RUPIAH_FORMAT = "Rp #,##0"
    const val QTY_FORMAT = "#,##0"
    const val PERCENT_FORMAT = "0.0%"
    const val DATE_FORMAT = "dd/mm/yyyy"

    fun headerStyle(wb: Workbook): CellStyle {
        val font = wb.createFont().apply {
            bold = true
            fontName = FONT_NAME
            fontHeightInPoints = 11
            color = IndexedColors.BLACK.index
        }
        val style = wb.createCellStyle().apply {
            setFont(font)
            alignment = HorizontalAlignment.CENTER
            verticalAlignment = VerticalAlignment.CENTER
            wrapText = false
            applyBorder(this)
        }
        if (style is org.apache.poi.xssf.usermodel.XSSFCellStyle) {
            val yellowRgb = byteArrayOf(255.toByte(), 255.toByte(), 0.toByte()) // #FFFF00 Solid Yellow Seragam
            val colorMap = org.apache.poi.xssf.usermodel.DefaultIndexedColorMap()
            style.setFillForegroundColor(org.apache.poi.xssf.usermodel.XSSFColor(yellowRgb, colorMap))
            style.fillPattern = FillPatternType.SOLID_FOREGROUND
        } else {
            style.fillForegroundColor = IndexedColors.YELLOW.index
            style.fillPattern = FillPatternType.SOLID_FOREGROUND
        }
        return style
    }

    fun textStyle(wb: Workbook, align: HorizontalAlignment = HorizontalAlignment.LEFT): CellStyle {
        val font = wb.createFont().apply {
            fontName = FONT_NAME
            fontHeightInPoints = 10
        }
        return wb.createCellStyle().apply {
            setFont(font)
            alignment = align
            verticalAlignment = VerticalAlignment.CENTER
            applyBorder(this)
        }
    }

    fun rupiahStyle(wb: Workbook): CellStyle =
        textStyle(wb, HorizontalAlignment.RIGHT).apply {
            dataFormat = wb.createDataFormat().getFormat(RUPIAH_FORMAT)
        }

    fun qtyStyle(wb: Workbook): CellStyle =
        textStyle(wb, HorizontalAlignment.RIGHT).apply {
            dataFormat = wb.createDataFormat().getFormat(QTY_FORMAT)
        }

    fun percentStyle(wb: Workbook): CellStyle =
        textStyle(wb, HorizontalAlignment.RIGHT).apply {
            dataFormat = wb.createDataFormat().getFormat(PERCENT_FORMAT)
        }

    fun dateStyle(wb: Workbook): CellStyle =
        textStyle(wb, HorizontalAlignment.CENTER).apply {
            dataFormat = wb.createDataFormat().getFormat(DATE_FORMAT)
        }

    /** HANYA untuk kasus warning fungsional yang memang sudah
     * disepakati (contoh: stok MINUS, margin keuntungan < 15%).
     * Jangan dipanggil untuk mempercantik tampilan biasa. */
    fun warningStyle(wb: Workbook, align: HorizontalAlignment = HorizontalAlignment.RIGHT): CellStyle {
        val font = wb.createFont().apply {
            fontName = FONT_NAME
            fontHeightInPoints = 10
            bold = true
        }
        return wb.createCellStyle().apply {
            setFont(font)
            alignment = align
            verticalAlignment = VerticalAlignment.CENTER
            applyBorder(this)
        }
    }

    private fun applyBorder(style: CellStyle) {
        style.borderTop = BorderStyle.THIN
        style.borderBottom = BorderStyle.THIN
        style.borderLeft = BorderStyle.THIN
        style.borderRight = BorderStyle.THIN
    }

    fun sectionHeaderStyle(wb: Workbook): CellStyle {
        val font = wb.createFont().apply {
            bold = true
            fontName = FONT_NAME
            fontHeightInPoints = 11
            color = IndexedColors.BLACK.index
        }
        val style = wb.createCellStyle().apply {
            setFont(font)
            alignment = HorizontalAlignment.LEFT
            verticalAlignment = VerticalAlignment.CENTER
            wrapText = false
            applyBorder(this)
        }
        if (style is org.apache.poi.xssf.usermodel.XSSFCellStyle) {
            val yellowRgb = byteArrayOf(255.toByte(), 255.toByte(), 0.toByte()) // #FFFF00 Solid Yellow Seragam
            val colorMap = org.apache.poi.xssf.usermodel.DefaultIndexedColorMap()
            style.setFillForegroundColor(org.apache.poi.xssf.usermodel.XSSFColor(yellowRgb, colorMap))
            style.fillPattern = FillPatternType.SOLID_FOREGROUND
        } else {
            style.fillForegroundColor = IndexedColors.YELLOW.index
            style.fillPattern = FillPatternType.SOLID_FOREGROUND
        }
        return style
    }

    /** Tulis header kolom di baris ke-2 (ROW index 1, baris 1 kosong sebagai jeda rapi sesuai format user),
     * lalu freeze panes tepat di bawah baris header (baris ke-2). */
    fun writeHeader(sheet: Sheet, columns: List<String>, wb: Workbook, headerRowIndex: Int = 1) {
        val style = headerStyle(wb)
        val row = sheet.createRow(headerRowIndex)
        row.heightInPoints = 28f
        columns.forEachIndexed { i, name ->
            row.createCell(i).apply {
                setCellValue(name)
                cellStyle = style
            }
        }
        // Catatan: createFreezePane sengaja dinonaktifkan agar tidak muncul garis horizontal
        // bawaan Excel yang memanjang ke kolom-kolom kosong sebelah kanan (kolom N, O, P, dst.)
    }

    fun autosizeColumns(sheet: Sheet, columnCount: Int) {
        val numberFormat = java.text.NumberFormat.getNumberInstance(java.util.Locale("id", "ID"))
        for (i in 0 until columnCount) {
            var maxLen = 8
            try {
                val rowCount = minOf(sheet.lastRowNum, 300) // Sample up to 300 rows for accuracy
                for (rowIndex in 0..rowCount) {
                    val row = sheet.getRow(rowIndex) ?: continue
                    val cell = row.getCell(i) ?: continue
                    val cellLen = when (cell.cellType) {
                        CellType.STRING -> {
                            val str = cell.stringCellValue ?: ""
                            if (str.contains("\n")) {
                                str.split("\n").maxOfOrNull { it.length } ?: str.length
                            } else {
                                str.length
                            }
                        }
                        CellType.NUMERIC -> {
                            val num = cell.numericCellValue
                            val fmtStr = cell.cellStyle?.dataFormatString ?: ""
                            if (fmtStr.contains("Rp", ignoreCase = true) || fmtStr.contains("#,##0")) {
                                // Formatted as "Rp 12.345.678"
                                "Rp ".length + numberFormat.format(num.toLong()).length
                            } else if (fmtStr.contains("%")) {
                                String.format(java.util.Locale.US, "%.1f%%", num).length
                            } else if (DateUtil.isCellDateFormatted(cell)) {
                                10 // "dd/MM/yyyy"
                            } else {
                                numberFormat.format(num.toLong()).length
                            }
                        }
                        CellType.BOOLEAN -> cell.booleanCellValue.toString().length
                        CellType.FORMULA -> {
                            try {
                                val s = cell.stringCellValue ?: ""
                                if (s.isNotEmpty()) s.length else 16
                            } catch (_: Throwable) {
                                16 // Formula like SUM or SUMIF currency
                            }
                        }
                        else -> 0
                    }
                    if (cellLen > maxLen) {
                        maxLen = cellLen
                    }
                }
                // Generous padding (+6 chars), minimum 4800 (~18.7 chars), maximum 26000 (~100 chars)
                val calculatedWidth = minOf(maxOf((maxLen + 6) * 256, 4800), 26000)
                sheet.setColumnWidth(i, calculatedWidth)
            } catch (t: Throwable) {
                try {
                    sheet.setColumnWidth(i, 5200)
                } catch (_: Throwable) {}
            }
        }

        // Pastikan formula dievaluasi agar saat file Excel dibuka, nilai SUM langsung tampil (tidak kosong)
        try {
            val wb = sheet.workbook
            wb.setForceFormulaRecalculation(true)
            wb.creationHelper.createFormulaEvaluator().evaluateAll()
        } catch (_: Throwable) {}
    }

    /** Baris TOTAL di akhir tabel (SUM formula), dengan border ganda bawah & highlight kuning lembut */
    fun writeTotalRow(
        sheet: Sheet,
        wb: Workbook,
        totalRowIndex: Int,
        firstDataRow: Int,
        lastDataRow: Int,
        labelColumn: Int,
        rupiahColumns: Set<Int> = emptySet(),
        qtyColumns: Set<Int> = emptySet(),
    ) {
        val row = sheet.createRow(totalRowIndex)
        row.heightInPoints = 24f
        val maxCol = maxOf(labelColumn, (rupiahColumns + qtyColumns).maxOrNull() ?: labelColumn)

        val boldFont = wb.createFont().apply {
            bold = true
            fontName = FONT_NAME
            fontHeightInPoints = 11
        }

        val totalBaseStyle = wb.createCellStyle().apply {
            setFont(boldFont)
            alignment = HorizontalAlignment.RIGHT
            verticalAlignment = VerticalAlignment.CENTER
            borderTop = BorderStyle.THIN
            borderBottom = BorderStyle.THIN
            borderLeft = BorderStyle.THIN
            borderRight = BorderStyle.THIN
        }
        if (totalBaseStyle is org.apache.poi.xssf.usermodel.XSSFCellStyle) {
            val solidYellow = byteArrayOf(255.toByte(), 255.toByte(), 0.toByte()) // #FFFF00 Solid Yellow Seragam
            val colorMap = org.apache.poi.xssf.usermodel.DefaultIndexedColorMap()
            totalBaseStyle.setFillForegroundColor(org.apache.poi.xssf.usermodel.XSSFColor(solidYellow, colorMap))
            totalBaseStyle.fillPattern = FillPatternType.SOLID_FOREGROUND
        } else {
            totalBaseStyle.fillForegroundColor = IndexedColors.YELLOW.index
            totalBaseStyle.fillPattern = FillPatternType.SOLID_FOREGROUND
        }

        // Tentukan jumlah kolom tabel (ikuti baris header pertama atau kolom terjauh)
        val headerRow = sheet.getRow(firstDataRow - 1)
        val totalCols = maxOf(
            headerRow?.lastCellNum?.toInt() ?: 0,
            maxCol + 1
        )

        // Buat sel berlatar kuning kontinu untuk SELURUH kolom tabel (dari kolom 0 hingga kolom terakhir)
        for (c in 0 until totalCols) {
            val cell = row.createCell(c)
            cell.cellStyle = totalBaseStyle
        }

        row.getCell(labelColumn).setCellValue("TOTAL")

        val evaluator = try {
            wb.creationHelper.createFormulaEvaluator()
        } catch (_: Throwable) {
            null
        }

        (rupiahColumns + qtyColumns).forEach { colIdx ->
            val colLetter = CellReference.convertNumToColString(colIdx)
            val cell = row.getCell(colIdx) ?: row.createCell(colIdx)
            cell.cellFormula = "SUM($colLetter${firstDataRow + 1}:$colLetter${lastDataRow + 1})"

            val totalValueStyle = wb.createCellStyle().apply {
                cloneStyleFrom(totalBaseStyle)
                if (colIdx in rupiahColumns) {
                    dataFormat = wb.createDataFormat().getFormat(RUPIAH_FORMAT)
                } else {
                    dataFormat = wb.createDataFormat().getFormat(QTY_FORMAT)
                }
            }
            cell.cellStyle = totalValueStyle
            try {
                evaluator?.evaluateFormulaCell(cell)
            } catch (_: Throwable) {}
        }
    }
}
