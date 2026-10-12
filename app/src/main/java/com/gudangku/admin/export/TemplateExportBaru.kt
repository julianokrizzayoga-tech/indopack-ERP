package com.gudangku.admin.export

import com.gudangku.admin.utils.ExcelStyleHelper
import org.apache.poi.xssf.usermodel.XSSFWorkbook
import java.io.OutputStream

/**
 * TEMPLATE / POLA BAKU untuk export Excel BARU mana pun di aplikasi
 * ini ke depannya — bukan cuma 8 modul yang sudah ada.
 */
object TemplateExportBaru {

    data class ContohRow(
        val kolomTeks: String,
        val kolomTanggal: java.util.Date,
        val kolomNominal: Long,
        val kolomQty: Int,
    )

    fun exportContohFiturBaru(rows: List<ContohRow>, out: OutputStream) {
        XSSFWorkbook().use { wb ->
            val sheet = wb.createSheet("Nama Sheet Sesuai Fitur")

            // 1) Daftar kolom — urutan sesuai yang ditampilkan ke user
            val columns = listOf("Kolom Teks", "Kolom Tanggal", "Kolom Nominal", "Kolom Qty")

            // 2) Header WAJIB row 0, tanpa judul di atasnya
            ExcelStyleHelper.writeHeader(sheet, columns, wb)

            // 3) Style per tipe kolom, dibuat sekali di luar loop
            val textS = ExcelStyleHelper.textStyle(wb)
            val dateS = ExcelStyleHelper.dateStyle(wb)
            val rupiahS = ExcelStyleHelper.rupiahStyle(wb)
            val qtyS = ExcelStyleHelper.qtyStyle(wb)

            // 4) Tulis data mulai row index 1
            rows.forEachIndexed { idx, r ->
                val row = sheet.createRow(idx + 1)
                row.createCell(0).apply { setCellValue(r.kolomTeks); setCellStyle(textS) }
                row.createCell(1).apply { setCellValue(r.kolomTanggal); setCellStyle(dateS) }
                row.createCell(2).apply { setCellValue(r.kolomNominal.toDouble()); setCellStyle(rupiahS) }
                row.createCell(3).apply { setCellValue(r.kolomQty.toDouble()); setCellStyle(qtyS) }
            }

            // 5) (Opsional) baris TOTAL kalau memang perlu dijumlah
            if (rows.isNotEmpty()) {
                ExcelStyleHelper.writeTotalRow(
                    sheet, wb,
                    totalRowIndex = rows.size + 1,
                    firstDataRow = 1,
                    lastDataRow = rows.size,
                    labelColumn = 0,
                    rupiahColumns = setOf(2),
                    qtyColumns = setOf(3),
                )
            }

            // 6) WAJIB di akhir: autosize kolom, baru write
            ExcelStyleHelper.autosizeColumns(sheet, columns.size)
            wb.write(out)
        }
    }
}
