package com.gudangku.admin.pdf

import android.content.Context
import android.graphics.*
import android.graphics.pdf.PdfDocument
import com.gudangku.admin.R
import java.io.File
import java.io.FileOutputStream
import java.text.NumberFormat
import java.util.Locale

/**
 * Generate PDF Surat Jalan dengan identitas visual yang sama persis
 * dengan InvoicePdfGenerator (logo, header kuning, font, spacing),
 * tapi isinya disesuaikan: tanpa harga/subtotal/terbilang, ditambah
 * field khusus surat jalan (kurir, plat, jam datang/keluar, kotak
 * perhatian, tanda tangan 4 kolom).
 *
 * Cara pakai:
 *   val file = SuratJalanPdfGenerator(context).generate(data, "SJ-001.pdf")
 */
class SuratJalanPdfGenerator(private val context: Context) {

    companion object {
        private const val PAGE_WIDTH = 595
        private const val PAGE_HEIGHT = 842
        private const val MARGIN_LEFT = 42f
        private const val MARGIN_RIGHT = 42f
        private const val CONTENT_WIDTH = PAGE_WIDTH - MARGIN_LEFT - MARGIN_RIGHT

        private const val COL_NO = 28f
        private const val COL_KODE = 122f
        private const val COL_KETERANGAN = 220f
        // sisanya untuk kolom Qty (rata kanan) dan Unit
    }

    private val paintBold = Paint(Paint.ANTI_ALIAS_FLAG).apply { typeface = Typeface.DEFAULT_BOLD; textSize = 9f; color = Color.BLACK }
    private val paintNormal = Paint(Paint.ANTI_ALIAS_FLAG).apply { typeface = Typeface.DEFAULT; textSize = 9f; color = Color.BLACK }
    private val paintTitle = Paint(Paint.ANTI_ALIAS_FLAG).apply { typeface = Typeface.DEFAULT_BOLD; textSize = 16f; color = Color.BLACK }
    private val paintSmall = Paint(Paint.ANTI_ALIAS_FLAG).apply { typeface = Typeface.DEFAULT; textSize = 8f; color = Color.DKGRAY }
    private val linePaint = Paint().apply { color = Color.BLACK; strokeWidth = 0.8f }
    private val dashPaint = Paint().apply {
        color = Color.BLACK; strokeWidth = 0.7f
        pathEffect = DashPathEffect(floatArrayOf(3f, 2f), 0f)
    }
    private val headerFill = Paint().apply { color = Color.parseColor("#F2C230") }
    private val warningFill = Paint().apply { color = Color.parseColor("#FEF3C7") }
    private val warningText = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        typeface = Typeface.DEFAULT_BOLD; textSize = 8f; color = Color.parseColor("#B45309")
    }

    fun generate(data: SuratJalanData, fileName: String): File {
        val document = PdfDocument()
        val page = document.startPage(PdfDocument.PageInfo.Builder(PAGE_WIDTH, PAGE_HEIGHT, 1).create())
        val canvas = page.canvas

        var y = drawHeader(canvas, data)
        y = drawCustomerBlock(canvas, data, y)
        y = drawItemTable(canvas, data, y)
        y = drawCatatanDanKurir(canvas, data, y)
        y = drawSignatureBlock(canvas, y)
        drawPerhatianBox(canvas, data, y)

        document.finishPage(page)
        val outDir = context.getExternalFilesDir("surat_jalan") ?: context.filesDir
        if (!outDir.exists()) outDir.mkdirs()
        val outFile = File(outDir, fileName)
        FileOutputStream(outFile).use { document.writeTo(it) }
        document.close()
        return outFile
    }

    // ---------- Header: logo penuh + judul SURAT JALAN + ref invoice ----------
    private fun drawHeader(canvas: Canvas, data: SuratJalanData): Float {
        val topY = 40f
        val logo = try {
            BitmapFactory.decodeResource(context.resources, R.drawable.logo_ipl)
        } catch (e: Exception) {
            null
        }
        val logoWidth = 180f
        val logoHeight = if (logo != null && logo.width > 0) {
            logoWidth * (logo.height.toFloat() / logo.width.toFloat())
        } else {
            45f
        }
        if (logo != null) {
            canvas.drawBitmap(
                logo, null,
                RectF(MARGIN_LEFT, topY, MARGIN_LEFT + logoWidth, topY + logoHeight),
                null
            )
        }

        val titleY = topY + (logoHeight / 2f) - 6f
        canvas.drawText("SURAT JALAN", PAGE_WIDTH - MARGIN_RIGHT, titleY, rightAlign(paintTitle))
        canvas.drawText("Tanggal : ${data.tanggal}", PAGE_WIDTH - MARGIN_RIGHT, titleY + 14f, rightAlign(paintSmall))
        canvas.drawText("No : ${data.nomorSuratJalan}", PAGE_WIDTH - MARGIN_RIGHT, titleY + 25f, rightAlign(paintSmall))
        if (!data.nomorInvoiceRef.isNullOrBlank()) {
            canvas.drawText("Ref. Invoice : ${data.nomorInvoiceRef}", PAGE_WIDTH - MARGIN_RIGHT, titleY + 36f, rightAlign(paintSmall))
        }

        var y = topY + logoHeight - 5f
        canvas.drawText("Jln Edelweis Blok KA No 27 Bumi Indah Tahap 5", MARGIN_LEFT, y, paintSmall)
        y += 11f
        canvas.drawText("Kelurahan Sukamantri, Pasarkemis, Kab.Tanggerang 15560", MARGIN_LEFT, y, paintSmall)
        y += 14f
        canvas.drawLine(MARGIN_LEFT, y, PAGE_WIDTH - MARGIN_RIGHT, y, linePaint)
        return y + 20f
    }

    // ---------- Blok "Kepada" ----------
    private fun drawCustomerBlock(canvas: Canvas, data: SuratJalanData, startY: Float): Float {
        var y = startY
        val namaLengkap = if (data.namaBisnisPelanggan.isNullOrBlank())
            data.namaPelanggan
        else
            "${data.namaPelanggan} (${data.namaBisnisPelanggan})"

        canvas.drawText("Kepada :", MARGIN_LEFT, y, paintNormal)
        canvas.drawText(namaLengkap, MARGIN_LEFT + 46f, y, paintBold)
        y += 12f
        wrapText(data.alamatPelanggan, 85).forEach { line ->
            canvas.drawText(line, MARGIN_LEFT + 18f, y, paintSmall)
            y += 10f
        }
        y += 10f
        canvas.drawLine(MARGIN_LEFT, y, PAGE_WIDTH - MARGIN_RIGHT, y, dashPaint)
        return y + 24f
    }

    // ---------- Tabel item + tutup (TANPA kolom harga/total) ----------
    private fun drawItemTable(canvas: Canvas, data: SuratJalanData, startY: Float): Float {
        val xNo = MARGIN_LEFT
        val xKode = xNo + COL_NO
        val xKeterangan = xKode + COL_KODE
        val xQtyRight = PAGE_WIDTH - MARGIN_RIGHT - 60f
        val xUnit = PAGE_WIDTH - MARGIN_RIGHT - 38f

        val headerBoxHeight = 20f
        val boxBottom = startY
        val boxTop = boxBottom + headerBoxHeight
        canvas.drawRect(MARGIN_LEFT, boxBottom, PAGE_WIDTH - MARGIN_RIGHT, boxTop, headerFill)
        val headerTextY = boxBottom + (headerBoxHeight / 2f) + 3f
        canvas.drawText("No.", xNo + 3f, headerTextY, paintBold)
        canvas.drawText("Kode", xKode + 3f, headerTextY, paintBold)
        canvas.drawText("Keterangan", xKeterangan + 3f, headerTextY, paintBold)
        canvas.drawText("Qty", xQtyRight, headerTextY, rightAlign(paintBold))
        canvas.drawText("Unit", xUnit, headerTextY, paintBold)

        var y = boxTop + 15f
        val lineSpacing = 11f
        val rowPadding = 5f

        data.items.forEachIndexed { index, item ->
            val descLines = wrapText(item.keterangan, 32)
            val firstLineY = y

            canvas.drawText("${index + 1}.", xNo + 3f, firstLineY, paintNormal)
            canvas.drawText(ellipsizeText(item.kodeBarang, COL_KODE - 6f, paintNormal), xKode + 3f, firstLineY, paintNormal)
            canvas.drawText(formatQty(item.qty), xQtyRight, firstLineY, rightAlign(paintNormal))
            canvas.drawText(item.unit, xUnit, firstLineY, paintNormal)

            var currentDescY = firstLineY
            descLines.forEach { line ->
                canvas.drawText(line, xKeterangan + 3f, currentDescY, paintNormal)
                currentDescY += lineSpacing
            }

            y = maxOf(firstLineY + lineSpacing, currentDescY) + rowPadding

            item.tutup?.let { tutup ->
                val tutupDescLines = wrapText("Tutup: ${tutup.keterangan}", 32)
                val tutupFirstY = y

                canvas.drawText(ellipsizeText(tutup.kodeBarang, COL_KODE - 6f, paintNormal), xKode + 3f, tutupFirstY, paintNormal)
                canvas.drawText(formatQty(tutup.qty), xQtyRight, tutupFirstY, rightAlign(paintNormal))
                canvas.drawText(tutup.unit, xUnit, tutupFirstY, paintNormal)

                var currentTutupY = tutupFirstY
                tutupDescLines.forEach { line ->
                    canvas.drawText(line, xKeterangan + 3f, currentTutupY, paintNormal)
                    currentTutupY += lineSpacing
                }

                y = maxOf(tutupFirstY + lineSpacing, currentTutupY) + rowPadding
            }
        }

        y += 4f
        canvas.drawLine(MARGIN_LEFT, y, PAGE_WIDTH - MARGIN_RIGHT, y, dashPaint)
        return y + 18f
    }

    // ---------- Catatan + Kurir/Plat ----------
    private fun drawCatatanDanKurir(canvas: Canvas, data: SuratJalanData, startY: Float): Float {
        var y = startY
        if (!data.catatan.isNullOrBlank()) {
            canvas.drawText("Catatan", MARGIN_LEFT, y, paintNormal)
            canvas.drawText(":", MARGIN_LEFT + 42f, y, paintNormal)
            wrapText(data.catatan, 95).forEachIndexed { i, line ->
                canvas.drawText(line, MARGIN_LEFT + 52f, y + (i * 11f), Paint(paintSmall).apply { textSize = 8.2f })
            }
            y += 11f * wrapText(data.catatan, 95).size + 10f
        }

        // Kurir — kalau belum diisi, tampilkan placeholder jelas (bukan baris kosong)
        canvas.drawText("Kurir / Ekspedisi", MARGIN_LEFT, y, paintNormal)
        if (data.kurirSudahDiisi) {
            canvas.drawText(": ${data.namaKurir}", MARGIN_LEFT + 92f, y, paintNormal)
        } else {
            canvas.drawText(": — (belum diisi)", MARGIN_LEFT + 92f, y, Paint(paintNormal).apply { color = Color.parseColor("#B45309") })
        }
        if (!data.nomorPolisi.isNullOrBlank()) {
            canvas.drawText("No. Polisi", MARGIN_LEFT + 270f, y, paintNormal)
            canvas.drawText(": ${data.nomorPolisi}", MARGIN_LEFT + 330f, y, paintNormal)
        }
        y += 16f
        canvas.drawLine(MARGIN_LEFT, y, PAGE_WIDTH - MARGIN_RIGHT, y, dashPaint)
        return y + 30f
    }

    // ---------- Tanda tangan: 4 kolom (konvensi surat jalan, beda dari invoice yg 2 kolom) ----------
    private fun drawSignatureBlock(canvas: Canvas, startY: Float): Float {
        var y = startY
        val labels = listOf("Penerima", "TTD Pengangkut", "Kepala Gudang", "Hormat Kami\nIndopack Lestari")
        val colWidth = CONTENT_WIDTH / 4f

        labels.forEachIndexed { k, label ->
            val cx = MARGIN_LEFT + colWidth * k + colWidth / 2f
            label.split("\n").forEachIndexed { li, line ->
                canvas.drawText(line, cx, y + (li * 10f), centerAlign(paintSmall))
            }
        }
        val sigLineY = y + 55f
        for (k in 0 until 4) {
            val cx = MARGIN_LEFT + colWidth * k + colWidth / 2f
            canvas.drawLine(cx - 42f, sigLineY, cx + 42f, sigLineY, linePaint)
        }

        y = sigLineY + 24f
        canvas.drawText("Jam Datang :", MARGIN_LEFT, y, paintSmall)
        canvas.drawLine(MARGIN_LEFT + 58f, y + 1f, MARGIN_LEFT + 130f, y + 1f, linePaint)
        y += 16f
        canvas.drawText("Jam Keluar :", MARGIN_LEFT, y, paintSmall)
        canvas.drawLine(MARGIN_LEFT + 58f, y + 1f, MARGIN_LEFT + 130f, y + 1f, linePaint)
        return y + 30f
    }

    // ---------- Kotak "Perhatian" ----------
    private fun drawPerhatianBox(canvas: Canvas, data: SuratJalanData, startY: Float) {
        val lines = wrapText(data.teksPerhatian, 82)
        val lineHeight = 11.5f
        val paddingH = 12f
        val paddingV = 8f
        val titleHeight = 13f
        val boxHeight = titleHeight + (lines.size * lineHeight) + (paddingV * 2)
        val boxWidth = CONTENT_WIDTH
        val boxLeft = MARGIN_LEFT

        val bgPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            style = Paint.Style.FILL
            color = Color.parseColor("#F9FAFB")
        }
        val borderPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            style = Paint.Style.STROKE
            strokeWidth = 0.75f
            color = Color.parseColor("#9CA3AF")
        }

        val rectF = RectF(boxLeft, startY, boxLeft + boxWidth, startY + boxHeight)
        canvas.drawRoundRect(rectF, 4f, 4f, bgPaint)
        canvas.drawRoundRect(rectF, 4f, 4f, borderPaint)

        val titlePaint = Paint(paintBold).apply {
            textSize = 8.5f
            color = Color.BLACK
        }
        canvas.drawText("PERHATIAN :", boxLeft + paddingH, startY + paddingV + 9f, titlePaint)

        val textPaint = Paint(paintSmall).apply {
            textSize = 8f
            color = Color.parseColor("#1F2937")
        }
        var curY = startY + paddingV + titleHeight + 7f
        lines.forEach { line ->
            canvas.drawText(line, boxLeft + paddingH, curY, textPaint)
            curY += lineHeight
        }
    }

    // ---------- Helper ----------
    private fun formatQty(n: Int): String = NumberFormat.getNumberInstance(Locale("in", "ID")).format(n)
    private fun rightAlign(paint: Paint): Paint = Paint(paint).apply { textAlign = Paint.Align.RIGHT }
    private fun centerAlign(paint: Paint): Paint = Paint(paint).apply { textAlign = Paint.Align.CENTER }

    private fun wrapTextByWidth(text: String, maxWidth: Float, paint: Paint): List<String> {
        if (text.isBlank()) return listOf("")
        if (paint.measureText(text) <= maxWidth) return listOf(text)

        val words = text.split(" ")
        val lines = mutableListOf<String>()
        var current = StringBuilder()

        for (w in words) {
            val candidate = if (current.isEmpty()) w else "${current} $w"
            if (paint.measureText(candidate) <= maxWidth) {
                current.append(if (current.isEmpty()) "" else " ").append(w)
            } else {
                if (current.isNotEmpty()) {
                    lines.add(current.toString())
                    current = StringBuilder()
                }
                if (paint.measureText(w) > maxWidth) {
                    var remaining = w
                    while (paint.measureText(remaining) > maxWidth && remaining.isNotEmpty()) {
                        var cut = remaining.length
                        while (cut > 0 && paint.measureText(remaining.substring(0, cut)) > maxWidth) {
                            cut--
                        }
                        if (cut == 0) cut = 1
                        lines.add(remaining.substring(0, cut))
                        remaining = remaining.substring(cut)
                    }
                    if (remaining.isNotEmpty()) {
                        current.append(remaining)
                    }
                } else {
                    current.append(w)
                }
            }
        }
        if (current.isNotBlank()) lines.add(current.toString().trim())
        return if (lines.isEmpty()) listOf(text) else lines
    }

    private fun wrapText(text: String, maxChars: Int): List<String> {
        return wrapTextByWidth(text, COL_KETERANGAN - 8f, paintNormal)
    }

    private fun ellipsizeText(text: String, maxWidth: Float, paint: Paint): String {
        if (paint.measureText(text) <= maxWidth) return text
        val ellipsis = "..."
        val ellipsisWidth = paint.measureText(ellipsis)
        if (maxWidth <= ellipsisWidth) return ""
        val availableWidth = maxWidth - ellipsisWidth
        var low = 0
        var high = text.length
        var bestIndex = 0
        while (low <= high) {
            val mid = (low + high) / 2
            val sub = text.substring(0, mid)
            if (paint.measureText(sub) <= availableWidth) {
                bestIndex = mid
                low = mid + 1
            } else {
                high = mid - 1
            }
        }
        return text.substring(0, bestIndex) + ellipsis
    }
}
