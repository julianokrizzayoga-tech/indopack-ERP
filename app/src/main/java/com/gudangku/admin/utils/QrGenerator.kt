package com.gudangku.admin.utils

import android.content.Context
import android.graphics.Bitmap
import android.graphics.Color
import android.graphics.Paint
import android.graphics.Typeface
import android.graphics.pdf.PdfDocument
import com.google.zxing.BarcodeFormat
import com.google.zxing.qrcode.QRCodeWriter
import com.gudangku.admin.data.local.entities.ProductEntity
import java.io.File
import java.io.FileOutputStream

object QrGenerator {

    /**
     * Generate Bitmap QR Code offline dengan ZXing
     */
    fun generateQrBitmap(content: String, size: Int = 512): Bitmap {
        val writer = QRCodeWriter()
        val bitMatrix = writer.encode(content, BarcodeFormat.QR_CODE, size, size)
        val width = bitMatrix.width
        val height = bitMatrix.height
        val bitmap = Bitmap.createBitmap(width, height, Bitmap.Config.RGB_565)
        for (x in 0 until width) {
            for (y in 0 until height) {
                bitmap.setPixel(x, y, if (bitMatrix.get(x, y)) Color.BLACK else Color.WHITE)
            }
        }
        return bitmap
    }

    /**
     * Generate PDF Label QR Massal untuk ditempel di rak gudang.
     * Grid 3 kolom x 4 baris per lembar A4.
     */
    fun generateMassQrLabelPdf(context: Context, products: List<ProductEntity>): File {
        val document = PdfDocument()
        val pageWidth = 595
        val pageHeight = 842
        var pageNumber = 1

        val paint = Paint(Paint.ANTI_ALIAS_FLAG)
        val textPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.BLACK
            textSize = 8f
            typeface = Typeface.create(Typeface.DEFAULT, Typeface.BOLD)
            textAlign = Paint.Align.CENTER
        }
        val subTextPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.DKGRAY
            textSize = 7f
            typeface = Typeface.DEFAULT
            textAlign = Paint.Align.CENTER
        }
        val borderPaint = Paint().apply {
            color = Color.LTGRAY
            style = Paint.Style.STROKE
            strokeWidth = 0.5f
        }

        val cols = 3
        val rows = 4
        val itemsPerPage = cols * rows
        val marginX = 25f
        val marginY = 30f
        val cellWidth = (pageWidth - (marginX * 2)) / cols
        val cellHeight = (pageHeight - (marginY * 2)) / rows

        val chunks = products.chunked(itemsPerPage)
        for (chunk in chunks) {
            val pageInfo = PdfDocument.PageInfo.Builder(pageWidth, pageHeight, pageNumber++).create()
            val page = document.startPage(pageInfo)
            val canvas = page.canvas

            chunk.forEachIndexed { index, product ->
                val col = index % cols
                val row = index / cols
                val left = marginX + (col * cellWidth)
                val top = marginY + (row * cellHeight)
                val right = left + cellWidth - 8f
                val bottom = top + cellHeight - 8f

                // Border kartu stiker label
                canvas.drawRoundRect(left, top, right, bottom, 4f, 4f, borderPaint)

                // Render QR Code
                val qrSize = (cellWidth * 0.55f).toInt()
                val qrBitmap = generateQrBitmap(product.kodeBarang, 256)
                val qrLeft = left + (cellWidth - qrSize) / 2f - 4f
                val qrTop = top + 10f
                canvas.drawBitmap(qrBitmap, null, android.graphics.RectF(qrLeft, qrTop, qrLeft + qrSize, qrTop + qrSize), paint)

                // Nama & Kode Barang
                val centerX = left + (cellWidth - 8f) / 2f
                val textY = qrTop + qrSize + 14f
                val cleanName = if (product.namaBarang.length > 25) product.namaBarang.take(23) + ".." else product.namaBarang
                canvas.drawText(cleanName, centerX, textY, textPaint)
                canvas.drawText(product.kodeBarang, centerX, textY + 11f, subTextPaint)
                canvas.drawText("Stok Min: ${product.reorderPoint} PCS", centerX, textY + 20f, subTextPaint)
            }

            document.finishPage(page)
        }

        val outDir = context.getExternalFilesDir("qr_labels") ?: context.filesDir
        if (!outDir.exists()) outDir.mkdirs()
        val outFile = File(outDir, "Label_QR_Gudang_${System.currentTimeMillis()}.pdf")
        FileOutputStream(outFile).use { document.writeTo(it) }
        document.close()
        return outFile
    }
}
