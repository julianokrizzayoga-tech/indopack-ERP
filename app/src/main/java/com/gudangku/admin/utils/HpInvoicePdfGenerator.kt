package com.gudangku.admin.utils

import android.content.Context
import android.graphics.*
import android.graphics.pdf.PdfDocument
import com.gudangku.admin.R
import com.gudangku.admin.data.local.entities.CompanyProfileEntity
import java.io.File
import java.io.FileOutputStream

data class HpInvoiceItem(
    val deskripsi: String,
    val qty: Double = 1.0,
    val satuan: String = "",
    val hargaSatuan: Double = 0.0,
    val isLumpSum: Boolean = false,
    val totalNominal: Double = 0.0
) {
    val subtotal: Double get() = if (isLumpSum) totalNominal else (qty * hargaSatuan)
}

data class HpInvoiceData(
    val nomorInvoice: String,
    val tipe: String, // "PIUTANG" atau "HUTANG"
    val pihak: String,
    val pihakKontak: String = "",
    val pihakAlamat: String = "",
    val tanggal: String,
    val jatuhTempo: String? = null,
    val items: List<HpInvoiceItem>,
    val diskon: Double = 0.0,
    val catatan: String = "",
    val status: String = "Belum Bayar", // "Belum Bayar", "DP", "Lunas"
    val dpNominal: Double = 0.0,
    val dpTanggal: String? = null,
    val pelunasanNominal: Double = 0.0,
    val pelunasanTanggal: String? = null,
    val buktiDpPath: String? = null,
    val buktiPelunasanPath: String? = null
) {
    val subtotal: Double get() = items.sumOf { it.subtotal }
    val total: Double get() = (subtotal - diskon).coerceAtLeast(0.0)
    val totalDibayar: Double get() = dpNominal + pelunasanNominal
    val sisaTagihan: Double get() = (total - totalDibayar).coerceAtLeast(0.0)
}

object HpInvoicePdfGenerator {
    private const val PAGE_WIDTH = 595
    private const val PAGE_HEIGHT = 842
    private const val MARGIN_LEFT = 35f
    private const val MARGIN_RIGHT = 35f
    private const val CONTENT_WIDTH = PAGE_WIDTH - MARGIN_LEFT - MARGIN_RIGHT

    fun generatePdf(
        context: Context,
        invoice: HpInvoiceData,
        profile: CompanyProfileEntity? = null
    ): File {
        val document = PdfDocument()
        val pageInfo = PdfDocument.PageInfo.Builder(PAGE_WIDTH, PAGE_HEIGHT, 1).create()
        val page = document.startPage(pageInfo)
        val canvas = page.canvas

        val paintBold = Paint(Paint.ANTI_ALIAS_FLAG).apply { typeface = Typeface.DEFAULT_BOLD; textSize = 9f; color = Color.BLACK }
        val paintNormal = Paint(Paint.ANTI_ALIAS_FLAG).apply { typeface = Typeface.DEFAULT; textSize = 9f; color = Color.BLACK }
        val paintTitle = Paint(Paint.ANTI_ALIAS_FLAG).apply { typeface = Typeface.DEFAULT_BOLD; textSize = 16f; color = Color.BLACK }
        val paintSmall = Paint(Paint.ANTI_ALIAS_FLAG).apply { typeface = Typeface.DEFAULT; textSize = 8f; color = Color.DKGRAY }
        val linePaint = Paint().apply { color = Color.LTGRAY; strokeWidth = 0.8f }
        val dashPaint = Paint().apply {
            color = Color.LTGRAY
            strokeWidth = 0.8f
            pathEffect = DashPathEffect(floatArrayOf(4f, 4f), 0f)
        }
        val headerFill = Paint().apply { color = Color.parseColor("#F2C230") } // Kuning resmi IndoPack Lestari

        fun rightAlign(p: Paint) = Paint(p).apply { textAlign = Paint.Align.RIGHT }

        var topY = 38f

        // 1. Logo Perusahaan di Kiri Atas (Mengikuti Template Resmi IndoPack Lestari)
        val logoBitmap = try {
            BitmapFactory.decodeResource(context.resources, R.drawable.logo_ipl)
                ?: BitmapFactory.decodeResource(context.resources, R.drawable.logo_ipl_banner)
        } catch (e: Exception) {
            null
        }

        val logoWidth = 190f
        val logoHeight = if (logoBitmap != null && logoBitmap.width > 0) {
            logoWidth * (logoBitmap.height.toFloat() / logoBitmap.width.toFloat())
        } else {
            42f
        }

        if (logoBitmap != null) {
            canvas.drawBitmap(
                logoBitmap, null,
                RectF(MARGIN_LEFT, topY, MARGIN_LEFT + logoWidth, topY + logoHeight),
                null
            )
        } else {
            val brandPaint = Paint(paintTitle).apply { color = Color.rgb(139, 26, 26) }
            val namaPerusahaan = profile?.namaPerusahaan?.takeIf { it.isNotBlank() } ?: "PT INDOPACK LESTARI"
            canvas.drawText(namaPerusahaan, MARGIN_LEFT, topY + 20f, brandPaint)
        }

        // 2. Judul Dokumen & Metadata di Kanan Atas
        val docTitle = if (invoice.tipe == "PIUTANG") "INVOICE" else "BUKTI TAGIHAN"
        canvas.drawText(docTitle, PAGE_WIDTH - MARGIN_RIGHT, topY + 16f, rightAlign(paintTitle))
        canvas.drawText("Tanggal : ${invoice.tanggal}", PAGE_WIDTH - MARGIN_RIGHT, topY + 30f, rightAlign(paintSmall))
        canvas.drawText("No : ${invoice.nomorInvoice}", PAGE_WIDTH - MARGIN_RIGHT, topY + 42f, rightAlign(paintBold))
        if (!invoice.jatuhTempo.isNullOrBlank()) {
            canvas.drawText("Jatuh Tempo : ${invoice.jatuhTempo}", PAGE_WIDTH - MARGIN_RIGHT, topY + 54f, rightAlign(paintSmall))
        }

        var y = topY + logoHeight + 8f

        // 3. Alamat & Kontak Perusahaan
        val alamat = profile?.alamat?.takeIf { it.isNotBlank() }
            ?: "Jln Edelweis Blok KA No. 27 Bumi Indah Tahap 5, Sukamantri, Pasarkemis, Tangerang 15560"
        canvas.drawText(alamat, MARGIN_LEFT, y, paintSmall)
        y += 10f
        val kontak = listOfNotNull(profile?.telepon?.takeIf { it.isNotBlank() }, profile?.email?.takeIf { it.isNotBlank() }).joinToString(" • ")
        if (kontak.isNotBlank()) {
            canvas.drawText(kontak, MARGIN_LEFT, y, paintSmall)
            y += 10f
        }
        y += 4f
        canvas.drawLine(MARGIN_LEFT, y, PAGE_WIDTH - MARGIN_RIGHT, y, linePaint)
        y += 14f

        // 4. Blok "Kepada :"
        canvas.drawText(if (invoice.tipe == "PIUTANG") "Kepada : " else "Dari (Supplier) : ", MARGIN_LEFT, y, paintNormal)
        canvas.drawText(invoice.pihak, MARGIN_LEFT + 75f, y, paintBold.apply { textSize = 10f })
        paintBold.textSize = 9f
        y += 12f

        if (invoice.pihakKontak.isNotBlank() || invoice.pihakAlamat.isNotBlank()) {
            val pihakInfo = listOfNotNull(
                invoice.pihakKontak.takeIf { it.isNotBlank() }?.let { "Telp/WA: $it" },
                invoice.pihakAlamat.takeIf { it.isNotBlank() }?.let { "Alamat: $it" }
            ).joinToString(" • ")
            canvas.drawText(pihakInfo, MARGIN_LEFT + 75f, y, paintSmall)
            y += 10f
        }
        y += 4f
        canvas.drawLine(MARGIN_LEFT, y, PAGE_WIDTH - MARGIN_RIGHT, y, dashPaint)
        y += 14f

        // 5. Header Tabel Item (Warna Kuning #F2C230 Sesuai Template Resmi)
        val colNo = 25f
        val colQty = 42f
        val colSatuan = 45f
        val colHarga = 90f
        val colSubtotal = 95f
        val colDeskripsi = CONTENT_WIDTH - (colNo + colQty + colSatuan + colHarga + colSubtotal)

        val headerBoxHeight = 20f
        canvas.drawRect(MARGIN_LEFT, y, PAGE_WIDTH - MARGIN_RIGHT, y + headerBoxHeight, headerFill)

        val headerTextY = y + (headerBoxHeight / 2f) + 3f
        canvas.drawText("No.", MARGIN_LEFT + 4f, headerTextY, paintBold)
        canvas.drawText("Keterangan / Item", MARGIN_LEFT + colNo + 4f, headerTextY, paintBold)
        canvas.drawText("Qty", MARGIN_LEFT + colNo + colDeskripsi + 4f, headerTextY, paintBold)
        canvas.drawText("Unit", MARGIN_LEFT + colNo + colDeskripsi + colQty + 4f, headerTextY, paintBold)
        canvas.drawText("Price", MARGIN_LEFT + colNo + colDeskripsi + colQty + colSatuan + colHarga - 4f, headerTextY, rightAlign(paintBold))
        canvas.drawText("Total", PAGE_WIDTH - MARGIN_RIGHT - 4f, headerTextY, rightAlign(paintBold))

        y += headerBoxHeight + 12f

        // 6. Baris Tabel
        for ((idx, item) in invoice.items.withIndex()) {
            val descLines = wrapText(item.deskripsi, 30)
            val firstLineY = y

            canvas.drawText("${idx + 1}.", MARGIN_LEFT + 4f, firstLineY, paintNormal)
            val qtyText = if (item.isLumpSum) {
                "-"
            } else if (item.qty % 1.0 == 0.0) {
                Formatters.formatNumber(item.qty.toLong())
            } else {
                String.format(java.util.Locale("id", "ID"), "%.2f", item.qty).trimEnd('0').trimEnd(',')
            }
            val unitText = if (item.isLumpSum && item.satuan.isBlank()) "-" else item.satuan.ifBlank { "-" }
            val priceText = if (item.isLumpSum) "-" else Formatters.formatRupiah(item.hargaSatuan)

            canvas.drawText(qtyText, MARGIN_LEFT + colNo + colDeskripsi + 4f, firstLineY, paintNormal)
            canvas.drawText(unitText, MARGIN_LEFT + colNo + colDeskripsi + colQty + 4f, firstLineY, paintNormal)
            canvas.drawText(priceText, MARGIN_LEFT + colNo + colDeskripsi + colQty + colSatuan + colHarga - 4f, firstLineY, rightAlign(paintNormal))
            canvas.drawText(Formatters.formatRupiah(item.subtotal), PAGE_WIDTH - MARGIN_RIGHT - 4f, firstLineY, rightAlign(paintBold))

            var currentDescY = firstLineY
            descLines.forEach { line ->
                canvas.drawText(line, MARGIN_LEFT + colNo + 4f, currentDescY, paintNormal)
                currentDescY += 11f
            }

            y = maxOf(firstLineY + 11f, currentDescY) + 6f
        }

        canvas.drawLine(MARGIN_LEFT, y + 2f, PAGE_WIDTH - MARGIN_RIGHT, y + 2f, dashPaint)
        y += 14f

        // 7. Summary Block & Rekening Bank (Struktur Tepat Sesuai Template)
        val leftX = MARGIN_LEFT
        val rightValX = PAGE_WIDTH - MARGIN_RIGHT
        val summaryLabelX = MARGIN_LEFT + 280f

        val bankName = profile?.namaBank ?: "BCA"
        val atasNama = profile?.atasNama ?: "ANDRIANSYAH"
        val noRek = profile?.nomorRekening ?: "0450940534"

        var rightY = y
        canvas.drawText("SUB TOTAL", summaryLabelX, rightY, paintBold)
        canvas.drawText(Formatters.formatRupiah(invoice.subtotal), rightValX, rightY, rightAlign(paintBold))
        rightY += 13f

        if (invoice.diskon > 0) {
            canvas.drawText("DISKON", summaryLabelX, rightY, paintNormal)
            canvas.drawText("- ${Formatters.formatRupiah(invoice.diskon)}", rightValX, rightY, rightAlign(paintNormal))
            rightY += 13f
        }

        canvas.drawText("TOTAL TAGIHAN", summaryLabelX, rightY, paintBold.apply { textSize = 10f })
        canvas.drawText(Formatters.formatRupiah(invoice.total), rightValX, rightY, rightAlign(paintBold.apply { textSize = 10f }))
        paintBold.textSize = 9f
        rightY += 15f

        if (invoice.dpNominal > 0 || invoice.pelunasanNominal > 0) {
            if (invoice.dpNominal > 0) {
                canvas.drawText("DOWN PAYMENT (${invoice.dpTanggal ?: "-"})", summaryLabelX, rightY, paintNormal)
                canvas.drawText(Formatters.formatRupiah(invoice.dpNominal), rightValX, rightY, rightAlign(paintNormal))
                rightY += 12f
            }
            if (invoice.pelunasanNominal > 0) {
                canvas.drawText("PELUNASAN (${invoice.pelunasanTanggal ?: "-"})", summaryLabelX, rightY, paintNormal)
                canvas.drawText(Formatters.formatRupiah(invoice.pelunasanNominal), rightValX, rightY, rightAlign(paintNormal))
                rightY += 12f
            }
            canvas.drawText("SISA TAGIHAN", summaryLabelX, rightY, paintBold)
            canvas.drawText(Formatters.formatRupiah(invoice.sisaTagihan), rightValX, rightY, rightAlign(paintBold))
            rightY += 14f
        }

        var leftY = y
        canvas.drawText("Pembayaran Transfer :", leftX, leftY, paintBold)
        leftY += 12f
        canvas.drawText("Bank: $bankName", leftX, leftY, paintNormal)
        leftY += 11f
        canvas.drawText("A/N: $atasNama", leftX, leftY, paintNormal)
        leftY += 11f
        canvas.drawText("No. Rek: $noRek", leftX, leftY, paintBold)
        leftY += 14f

        y = maxOf(leftY, rightY) + 6f
        canvas.drawLine(MARGIN_LEFT, y, PAGE_WIDTH - MARGIN_RIGHT, y, dashPaint)
        y += 13f

        // Terbilang
        // Satu baris penuh: label + terbilang; font dikecilkan kalau tidak muat lebar halaman
        val terbilangText = Formatters.formatTerbilangRupiah(invoice.total)
        val terbilangLabelW = paintNormal.measureText("Terbilang : ")
        val terbilangMaxW = PAGE_WIDTH - MARGIN_RIGHT - leftX - terbilangLabelW
        val terbilangPaint = Paint(paintBold).apply { while (measureText(terbilangText) > terbilangMaxW && textSize > 6f) textSize -= 0.25f }
        canvas.drawText("Terbilang :", leftX, y, paintNormal)
        canvas.drawText(terbilangText, leftX + terbilangLabelW, y, terbilangPaint)
        y += 10f
        y += 6f

        canvas.drawLine(MARGIN_LEFT, y, PAGE_WIDTH - MARGIN_RIGHT, y, dashPaint)
        y += 13f

        // Cap Status Pembayaran
        val stampText = if (invoice.sisaTagihan <= 0 && invoice.total > 0) "LUNAS" else if (invoice.dpNominal > 0) "TERBAYAR SEBAGIAN (DP)" else "BELUM BAYAR"
        val stampColor = if (stampText == "LUNAS") Color.parseColor("#15803D") else Color.parseColor("#B91C1C")
        val stampPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = stampColor
            textSize = 12f
            typeface = Typeface.DEFAULT_BOLD
        }
        canvas.drawText("Status: $stampText", leftX, y, stampPaint)

        if (invoice.catatan.isNotBlank()) {
            y += 13f
            canvas.drawText("Catatan: ${invoice.catatan}", leftX, y, paintSmall)
        }

        // 8. Tanda Tangan (Mengikuti Template Resmi IndoPack Lestari)
        y = maxOf(y + 25f, 720f)
        canvas.drawText("Yang Menerima (Nama Jelas)", MARGIN_LEFT, y, paintNormal)
        canvas.drawText("Bagian Keuangan / Penjualan", PAGE_WIDTH - MARGIN_RIGHT - 140f, y, paintNormal)
        y += 50f
        canvas.drawLine(MARGIN_LEFT, y, MARGIN_LEFT + 150f, y, linePaint)
        canvas.drawLine(PAGE_WIDTH - MARGIN_RIGHT - 150f, y, PAGE_WIDTH - MARGIN_RIGHT, y, linePaint)

        document.finishPage(page)

        // Halaman 2: Lampiran Foto Bukti Transfer (jika ada DP / Pelunasan)
        val dpFile = invoice.buktiDpPath?.let { File(it) }?.takeIf { it.exists() && it.isFile }
        val lunasFile = invoice.buktiPelunasanPath?.let { File(it) }?.takeIf { it.exists() && it.isFile }

        if (dpFile != null || lunasFile != null) {
            val pageInfo2 = PdfDocument.PageInfo.Builder(PAGE_WIDTH, PAGE_HEIGHT, 2).create()
            val page2 = document.startPage(pageInfo2)
            val canvas2 = page2.canvas
            var y2 = 45f

            canvas2.drawText("LAMPIRAN BUKTI TRANSFER PEMBAYARAN", MARGIN_LEFT, y2, paintTitle)
            y2 += 16f
            canvas2.drawText("No. Invoice: ${invoice.nomorInvoice} • Pihak: ${invoice.pihak}", MARGIN_LEFT, y2, paintSmall)
            y2 += 14f
            canvas2.drawLine(MARGIN_LEFT, y2, PAGE_WIDTH - MARGIN_RIGHT, y2, linePaint)
            y2 += 18f

            fun drawProofSection(label: String, file: File, maxHeight: Float) {
                canvas2.drawText(label, MARGIN_LEFT, y2, paintBold)
                y2 += 12f
                try {
                    val bmp = BitmapFactory.decodeFile(file.absolutePath)
                    if (bmp != null) {
                        val maxW = CONTENT_WIDTH
                        val scale = minOf(maxW / bmp.width.toFloat(), maxHeight / bmp.height.toFloat(), 1.0f)
                        val drawW = bmp.width * scale
                        val drawH = bmp.height * scale
                        val dstRect = RectF(MARGIN_LEFT, y2, MARGIN_LEFT + drawW, y2 + drawH)
                        canvas2.drawBitmap(bmp, null, dstRect, null)
                        bmp.recycle()
                        y2 += drawH + 18f
                    }
                } catch (e: Exception) {
                    canvas2.drawText("Gagal memuat gambar: ${e.message}", MARGIN_LEFT, y2, paintSmall)
                    y2 += 14f
                }
            }

            if (dpFile != null && lunasFile != null) {
                drawProofSection(
                    "1. Bukti Pembayaran DP (${Formatters.formatRupiah(invoice.dpNominal)} • Tanggal: ${invoice.dpTanggal ?: "-"})",
                    dpFile,
                    280f
                )
                drawProofSection(
                    "2. Bukti Pembayaran Pelunasan (${Formatters.formatRupiah(invoice.pelunasanNominal)} • Tanggal: ${invoice.pelunasanTanggal ?: "-"})",
                    lunasFile,
                    280f
                )
            } else if (dpFile != null) {
                drawProofSection(
                    "Bukti Pembayaran DP (${Formatters.formatRupiah(invoice.dpNominal)} • Tanggal: ${invoice.dpTanggal ?: "-"})",
                    dpFile,
                    600f
                )
            } else if (lunasFile != null) {
                drawProofSection(
                    "Bukti Pembayaran Pelunasan (${Formatters.formatRupiah(invoice.pelunasanNominal)} • Tanggal: ${invoice.pelunasanTanggal ?: "-"})",
                    lunasFile,
                    600f
                )
            }

            document.finishPage(page2)
        }

        val outDir = File(context.cacheDir, "invoices_hp").apply { mkdirs() }
        val outFile = File(outDir, "${invoice.nomorInvoice.replace('/', '_')}_${System.currentTimeMillis()}.pdf")
        FileOutputStream(outFile).use { out -> document.writeTo(out) }
        document.close()
        return outFile
    }

    fun sharePdf(context: Context, file: File, title: String = "Bagikan Invoice") {
        try {
            val uri = androidx.core.content.FileProvider.getUriForFile(
                context,
                "${context.packageName}.provider",
                file
            )
            val intent = android.content.Intent(android.content.Intent.ACTION_SEND).apply {
                type = "application/pdf"
                putExtra(android.content.Intent.EXTRA_STREAM, uri)
                addFlags(android.content.Intent.FLAG_GRANT_READ_URI_PERMISSION)
                addFlags(android.content.Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            val chooser = android.content.Intent.createChooser(intent, title).apply {
                addFlags(android.content.Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            context.startActivity(chooser)
        } catch (e: Exception) {
            android.widget.Toast.makeText(context, "Gagal membagikan PDF: ${e.message}", android.widget.Toast.LENGTH_SHORT).show()
        }
    }

    fun openPdf(context: Context, file: File) {
        try {
            val uri = androidx.core.content.FileProvider.getUriForFile(
                context,
                "${context.packageName}.provider",
                file
            )
            val intent = android.content.Intent(android.content.Intent.ACTION_VIEW).apply {
                setDataAndType(uri, "application/pdf")
                addFlags(android.content.Intent.FLAG_GRANT_READ_URI_PERMISSION)
                addFlags(android.content.Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            val chooser = android.content.Intent.createChooser(intent, "Buka Invoice").apply {
                addFlags(android.content.Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            context.startActivity(chooser)
        } catch (e: Exception) {
            android.widget.Toast.makeText(context, "Tidak ada aplikasi pembuka PDF: ${e.message}", android.widget.Toast.LENGTH_SHORT).show()
        }
    }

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
        val colNo = 25f
        val colQty = 42f
        val colSatuan = 45f
        val colHarga = 90f
        val colSubtotal = 95f
        val colDeskripsi = CONTENT_WIDTH - (colNo + colQty + colSatuan + colHarga + colSubtotal)
        val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply { typeface = Typeface.DEFAULT; textSize = 9f }
        return wrapTextByWidth(text, colDeskripsi - 8f, paint)
    }
}
