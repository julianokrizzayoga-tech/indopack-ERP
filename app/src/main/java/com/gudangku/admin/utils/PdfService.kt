package com.gudangku.admin.utils

import android.content.Context
import android.graphics.*
import android.graphics.pdf.PdfDocument
import com.gudangku.admin.R
import com.gudangku.admin.data.local.entities.*
import com.gudangku.admin.data.repository.InvoiceWithDetails
import java.io.File
import java.io.FileOutputStream

object PdfService {

    private const val PAGE_WIDTH = 595  // Standar A4 72dpi
    private const val PAGE_HEIGHT = 842 // Standar A4 72dpi
    private const val MARGIN_LEFT = 40f
    private const val MARGIN_RIGHT = 40f
    private const val CONTENT_WIDTH = PAGE_WIDTH - MARGIN_LEFT - MARGIN_RIGHT

    // Lebar kolom tabel A4 presisi (Total Content Width = 515f)
    private const val COL_NO = 20f
    private const val COL_KODE = 110f
    private const val COL_KETERANGAN = 160f
    private const val COL_QTY = 36f
    private const val COL_UNIT = 28f
    private const val COL_PRICE = 73f
    private const val COL_TOTAL = 88f

    // Palette & Paint
    private val paintBold = Paint(Paint.ANTI_ALIAS_FLAG).apply { typeface = Typeface.DEFAULT_BOLD; textSize = 9f; color = Color.BLACK }
    private val paintNormal = Paint(Paint.ANTI_ALIAS_FLAG).apply { typeface = Typeface.DEFAULT; textSize = 9f; color = Color.BLACK }
    private val paintTitle = Paint(Paint.ANTI_ALIAS_FLAG).apply { typeface = Typeface.DEFAULT_BOLD; textSize = 16f; color = Color.BLACK }
    private val paintSmall = Paint(Paint.ANTI_ALIAS_FLAG).apply { typeface = Typeface.DEFAULT; textSize = 8f; color = Color.DKGRAY }
    private val linePaint = Paint().apply { color = Color.BLACK; strokeWidth = 0.7f }
    private val dashPaint = Paint().apply {
        color = Color.BLACK; strokeWidth = 0.7f
        pathEffect = DashPathEffect(floatArrayOf(3f, 2f), 0f)
    }
    private val headerFill = Paint().apply { color = Color.parseColor("#F2C230") } // Kuning IndoPack

    // ----------------------------------------------------
    // 1. GENERATE INVOICE PDF (LAYOUT RESMI INDOPACK LESTARI)
    // ----------------------------------------------------
    fun generateInvoicePdf(
        context: Context,
        details: InvoiceWithDetails,
        profile: CompanyProfileEntity? = null
    ): File {
        val document = PdfDocument()
        val pageInfo = PdfDocument.PageInfo.Builder(PAGE_WIDTH, PAGE_HEIGHT, 1).create()
        val page = document.startPage(pageInfo)
        val canvas = page.canvas

        val tpl = InvoiceTemplateSettings.load(context, profile)
        var y = drawHeader(canvas, context, details.invoice, tpl)
        y = drawCustomerBlock(canvas, details.customer, y, details.invoice.alamatTujuan(details.customer))
        y = drawItemTable(canvas, details.items, y)
        y = drawSummaryBlock(canvas, details, tpl, y)
        drawNotesAndSignature(canvas, tpl, y, details.invoice.catatan)

        document.finishPage(page)

        val outDir = context.getExternalFilesDir("invoices") ?: context.filesDir
        if (!outDir.exists()) outDir.mkdirs()
        val safeNomor = details.invoice.nomorInvoice.replace("/", "_").replace("\\", "_")
        val outFile = File(outDir, "INV_${safeNomor}.pdf")
        FileOutputStream(outFile).use { document.writeTo(it) }
        document.close()
        return outFile
    }

    private fun drawHeader(
        canvas: Canvas,
        context: Context,
        invoice: InvoiceEntity,
        tpl: InvoiceTemplate
    ): Float {
        val topY = 40f

        // 1. Logo Perusahaan di Kiri Atas
        val logoBitmap = try {
            BitmapFactory.decodeResource(context.resources, R.drawable.logo_ipl)
                ?: BitmapFactory.decodeResource(context.resources, R.drawable.logo_ipl_banner)
        } catch (e: Exception) {
            null
        }

        val logoWidth = 200f
        val logoHeight = if (logoBitmap != null && logoBitmap.width > 0) {
            logoWidth * (logoBitmap.height.toFloat() / logoBitmap.width.toFloat())
        } else {
            45f
        }

        if (logoBitmap != null) {
            canvas.drawBitmap(
                logoBitmap, null,
                RectF(MARGIN_LEFT, topY, MARGIN_LEFT + logoWidth, topY + logoHeight),
                null
            )
        } else {
            val brandPaint = Paint(paintTitle).apply { color = Color.rgb(139, 26, 26) }
            canvas.drawText(tpl.companyName, MARGIN_LEFT, topY + 20f, brandPaint)
        }

        // 2. Judul Dokumen & Metadata di Kanan Atas (Rata Kanan)
        val titleY = topY + 16f
        canvas.drawText(tpl.invoiceTitle, PAGE_WIDTH - MARGIN_RIGHT, titleY, rightAlign(paintTitle))
        canvas.drawText("Tanggal : ${Formatters.formatDateIndo(invoice.tanggal)}", PAGE_WIDTH - MARGIN_RIGHT, titleY + 14f, rightAlign(paintSmall))
        canvas.drawText("No : ${invoice.nomorInvoice}", PAGE_WIDTH - MARGIN_RIGHT, titleY + 25f, rightAlign(paintSmall))

        var y = topY + logoHeight + 10f

        // 3. Alamat Perusahaan
        listOf(tpl.street, tpl.cityPostal).filter { it.isNotBlank() }.forEach { line ->
            canvas.drawText(line.trim(), MARGIN_LEFT, y, paintSmall)
            y += 11f
        }
        y += 6f
        canvas.drawLine(MARGIN_LEFT, y, PAGE_WIDTH - MARGIN_RIGHT, y, linePaint)
        return y + 16f
    }

    private fun drawCustomerBlock(canvas: Canvas, customer: CustomerEntity?, startY: Float, alamatTujuan: String?): Float {
        var y = startY
        val namaLengkap = if (customer == null) {
            "Pelanggan Umum"
        } else if (customer.namaBisnis.isNullOrBlank()) {
            customer.namaCustomer
        } else {
            "${customer.namaCustomer} (${customer.namaBisnis})"
        }

        canvas.drawText("Kepada : ", MARGIN_LEFT, y, paintNormal)
        canvas.drawText(namaLengkap, MARGIN_LEFT + 42f, y, paintBold)
        y += 12f

        val alamat = alamatTujuan ?: "-"
        wrapText(alamat, 85).forEach { line ->
            canvas.drawText(line, MARGIN_LEFT + 15f, y, paintSmall)
            y += 10f
        }
        y += 6f
        canvas.drawLine(MARGIN_LEFT, y, PAGE_WIDTH - MARGIN_RIGHT, y, dashPaint)
        return y + 20f
    }

    private fun drawItemTable(canvas: Canvas, items: List<InvoiceItemEntity>, startY: Float): Float {
        val xNo = MARGIN_LEFT
        val xKode = xNo + COL_NO
        val xKeterangan = xKode + COL_KODE
        val xQty = xKeterangan + COL_KETERANGAN
        val xUnit = xQty + COL_QTY
        val xPriceRight = xUnit + COL_UNIT + COL_PRICE
        val xTotalRight = PAGE_WIDTH - MARGIN_RIGHT

        // Header tabel warna kuning #F2C230
        val headerBoxHeight = 20f
        val boxTop = startY
        val boxBottom = startY + headerBoxHeight
        canvas.drawRect(MARGIN_LEFT, boxTop, PAGE_WIDTH - MARGIN_RIGHT, boxBottom, headerFill)

        val headerTextY = boxTop + (headerBoxHeight / 2f) + 3f
        canvas.drawText("No.", xNo + 3f, headerTextY, paintBold)
        canvas.drawText("Kode", xKode + 3f, headerTextY, paintBold)
        canvas.drawText("Keterangan", xKeterangan + 3f, headerTextY, paintBold)
        canvas.drawText("Qty", xQty + 3f, headerTextY, paintBold)
        canvas.drawText("Unit", xUnit + 3f, headerTextY, paintBold)
        canvas.drawText("Price", xPriceRight - 3f, headerTextY, rightAlign(paintBold))
        canvas.drawText("Total", xTotalRight - 3f, headerTextY, rightAlign(paintBold))

        var y = boxBottom + 13f
        val lineSpacing = 11f
        val rowPadding = 6f

        // Pisahkan item Body dan item Tutup berpasangan jika ada
        val bodyItems = items.filter { it.itemType.equals("BODY", ignoreCase = true) }
        val nonBodyItems = items.filter { !it.itemType.equals("BODY", ignoreCase = true) }

        var itemIndex = 1

        for (item in bodyItems) {
            val ketSablon = if (!item.printSablon.isNullOrBlank() && item.printSablon != "Polos") {
                val warnaDetail = if (!item.warnaSablon2.isNullOrBlank() && item.warnaSablon2 != "-") {
                    "${item.warnaSablon ?: "-"} + ${item.warnaSablon2}"
                } else {
                    item.warnaSablon ?: ""
                }
                "${item.namaBarang} [${item.printSablon} $warnaDetail]".trim()
            } else {
                item.namaBarang
            }

            val infoTutup = if (!item.warnaTutup.isNullOrBlank() && item.warnaTutup != "-") {
                val qtyStr = if (item.qtyTutup > 0 && item.qtyTutup != item.qty) " ${Formatters.formatNumber(item.qtyTutup)} pcs" else ""
                " [Tutup: ${item.warnaTutup}$qtyStr]"
            } else ""
            val fullDesc = "$ketSablon$infoTutup"

            val descLines = wrapText(fullDesc, 26)
            val firstLineY = y

            canvas.drawText("${itemIndex}.", xNo + 2f, firstLineY, paintNormal)
            canvas.drawText(ellipsizeText(item.kodeBarang, COL_KODE - 6f, paintNormal), xKode + 2f, firstLineY, paintNormal)
            canvas.drawText(Formatters.formatNumber(item.qty), xQty + 2f, firstLineY, paintNormal)
            canvas.drawText(item.unit, xUnit + 2f, firstLineY, paintNormal)
            canvas.drawText(Formatters.formatRupiah(item.hargaSatuan), xPriceRight - 3f, firstLineY, rightAlign(paintNormal))
            canvas.drawText(Formatters.formatRupiah(item.subtotal), xTotalRight - 3f, firstLineY, rightAlign(paintNormal))

            var currentDescY = firstLineY
            descLines.forEach { line ->
                canvas.drawText(line, xKeterangan + 2f, currentDescY, paintNormal)
                currentDescY += lineSpacing
            }

            y = maxOf(firstLineY + lineSpacing, currentDescY) + rowPadding
            itemIndex++

            // Sub-row tutup (jika ada pairedKodeBarang)
            val pairedLid = items.find { it.kodeBarang == item.pairedKodeBarang }
            if (pairedLid != null) {
                val lidDescLines = wrapText("Tutup: ${pairedLid.namaBarang}", 26)
                val lidFirstY = y

                canvas.drawText(ellipsizeText(pairedLid.kodeBarang, COL_KODE - 6f, paintNormal), xKode + 2f, lidFirstY, paintNormal)
                canvas.drawText(Formatters.formatNumber(pairedLid.qty), xQty + 2f, lidFirstY, paintNormal)
                canvas.drawText(pairedLid.unit, xUnit + 2f, lidFirstY, paintNormal)
                canvas.drawText(Formatters.formatRupiah(pairedLid.hargaSatuan), xPriceRight - 3f, lidFirstY, rightAlign(paintNormal))
                canvas.drawText(Formatters.formatRupiah(pairedLid.subtotal), xTotalRight - 3f, lidFirstY, rightAlign(paintNormal))

                var currentLidY = lidFirstY
                lidDescLines.forEach { line ->
                    canvas.drawText(line, xKeterangan + 2f, currentLidY, paintNormal)
                    currentLidY += lineSpacing
                }
                y = maxOf(lidFirstY + lineSpacing, currentLidY) + rowPadding
            }
        }

        // Tampilkan item lain yang belum ditampilkan (misal non-body tanpa pairing)
        val alreadyRenderedPaired = bodyItems.mapNotNull { it.pairedKodeBarang }.toSet()
        for (item in nonBodyItems) {
            if (item.kodeBarang in alreadyRenderedPaired) continue
            val descLines = wrapText(item.namaBarang, 26)
            val firstLineY = y

            canvas.drawText("${itemIndex}.", xNo + 2f, firstLineY, paintNormal)
            canvas.drawText(ellipsizeText(item.kodeBarang, COL_KODE - 6f, paintNormal), xKode + 2f, firstLineY, paintNormal)
            canvas.drawText(Formatters.formatNumber(item.qty), xQty + 2f, firstLineY, paintNormal)
            canvas.drawText(item.unit, xUnit + 2f, firstLineY, paintNormal)
            canvas.drawText(Formatters.formatRupiah(item.hargaSatuan), xPriceRight - 3f, firstLineY, rightAlign(paintNormal))
            canvas.drawText(Formatters.formatRupiah(item.subtotal), xTotalRight - 3f, firstLineY, rightAlign(paintNormal))

            var currentDescY = firstLineY
            descLines.forEach { line ->
                canvas.drawText(line, xKeterangan + 2f, currentDescY, paintNormal)
                currentDescY += lineSpacing
            }
            y = maxOf(firstLineY + lineSpacing, currentDescY) + rowPadding
            itemIndex++
        }

        canvas.drawLine(MARGIN_LEFT, y + 4f, PAGE_WIDTH - MARGIN_RIGHT, y + 4f, dashPaint)
        return y + 18f
    }

    private fun drawSummaryBlock(
        canvas: Canvas,
        details: InvoiceWithDetails,
        tpl: InvoiceTemplate,
        startY: Float
    ): Float {
        var y = startY
        val leftX = MARGIN_LEFT
        val rightValueX = PAGE_WIDTH - MARGIN_RIGHT
        val summaryLabelX = MARGIN_LEFT + 290f

        val bankName = tpl.bankName
        val atasNama = tpl.accountHolder
        val noRek = tpl.accountNumber

        // Bagian Kanan: Subtotal & Diskon
        var rightY = y
        canvas.drawText("SUB TOTAL", summaryLabelX, rightY, paintBold)
        canvas.drawText(Formatters.formatRupiah(details.invoice.subtotal), rightValueX, rightY, rightAlign(paintBold))
        rightY += 14f

        if (details.invoice.diskonPersen > 0) {
            canvas.drawText("DISKON (${details.invoice.diskonPersen}%)", summaryLabelX, rightY, paintNormal)
            canvas.drawText("- ${Formatters.formatRupiah(details.invoice.diskonNominal)}", rightValueX, rightY, rightAlign(paintNormal))
            rightY += 14f
        }

        canvas.drawText("TOTAL ${tpl.invoiceTitle}", summaryLabelX, rightY, paintBold)
        canvas.drawText(Formatters.formatRupiah(details.invoice.totalAkhir), rightValueX, rightY, rightAlign(paintBold))
        rightY += 14f

        if (details.invoice.downPayment > 0 || details.totalPaid > 0) {
            val dpPaid = if (details.invoice.downPayment > 0) details.invoice.downPayment else details.totalPaid
            canvas.drawText("DOWN PAYMENT", summaryLabelX, rightY, paintNormal)
            canvas.drawText(Formatters.formatRupiah(dpPaid), rightValueX, rightY, rightAlign(paintNormal))
            rightY += 14f
            canvas.drawText("SISA TAGIHAN", summaryLabelX, rightY, paintBold)
            canvas.drawText(Formatters.formatRupiah(details.remainingBalance), rightValueX, rightY, rightAlign(paintBold))
            rightY += 14f
        }

        // Bagian Kiri: Info Bank Rekening
        var leftY = y
        canvas.drawText("Pembayaran Transfer :", leftX, leftY, paintBold)
        leftY += 12f
        canvas.drawText("Bank: $bankName", leftX, leftY, paintNormal)
        leftY += 11f
        canvas.drawText("A/N: $atasNama", leftX, leftY, paintNormal)
        leftY += 11f
        canvas.drawText("No. Rek: $noRek", leftX, leftY, paintBold)
        leftY += 14f

        // Letakkan Terbilang di bawah setelah posisi terendah antara kiri & kanan agar tidak menabrak
        y = maxOf(leftY, rightY) + 6f
        canvas.drawLine(MARGIN_LEFT, y, PAGE_WIDTH - MARGIN_RIGHT, y, dashPaint)
        y += 13f

        // Satu baris penuh: label + terbilang; font dikecilkan kalau tidak muat lebar halaman
        val terbilangText = Formatters.formatTerbilangRupiah(details.invoice.totalAkhir)
        val terbilangLabelW = paintNormal.measureText("Terbilang : ")
        val terbilangMaxW = PAGE_WIDTH - MARGIN_RIGHT - leftX - terbilangLabelW
        val terbilangPaint = Paint(paintBold).apply { while (measureText(terbilangText) > terbilangMaxW && textSize > 6f) textSize -= 0.25f }
        canvas.drawText("Terbilang :", leftX, y, paintNormal)
        canvas.drawText(terbilangText, leftX + terbilangLabelW, y, terbilangPaint)
        y += 10f
        y += 4f
        canvas.drawLine(MARGIN_LEFT, y, PAGE_WIDTH - MARGIN_RIGHT, y, dashPaint)
        return y + 16f
    }

    private fun drawNotesAndSignature(canvas: Canvas, tpl: InvoiceTemplate, startY: Float, catatanInvoice: String?) {
        var y = startY
        // Catatan yang dicentang di invoice ini; invoice lama (null) memakai catatan default Pengaturan
        val notes = catatanInvoice?.lines()?.map { it.trim() }?.filter { it.isNotEmpty() } ?: tpl.noteList
        if (notes.isNotEmpty()) {
            canvas.drawText("Note", MARGIN_LEFT, y, paintNormal)
            canvas.drawText(":", MARGIN_LEFT + 28f, y, paintNormal)
        }

        val noteListX = MARGIN_LEFT + 36f

        notes.forEachIndexed { i, note ->
            canvas.drawText("${i + 1}. $note", noteListX, y, paintSmall)
            y += 11f
        }

        y += 45f
        canvas.drawText("Yang Menerima (Nama Jelas)", MARGIN_LEFT, y, paintNormal)
        canvas.drawText("Bagian Penjualan", PAGE_WIDTH - MARGIN_RIGHT - 110f, y, paintNormal)
        y += 65f
        canvas.drawLine(MARGIN_LEFT, y, MARGIN_LEFT + 160f, y, linePaint)
        canvas.drawLine(PAGE_WIDTH - MARGIN_RIGHT - 160f, y, PAGE_WIDTH - MARGIN_RIGHT, y, linePaint)
    }

    // ----------------------------------------------------
    // 2. GENERATE SURAT JALAN PDF (1 INVOICE = 1 SURAT JALAN)
    // ----------------------------------------------------
    fun generateSuratJalanPdf(
        context: Context,
        suratJalan: SuratJalanEntity,
        invoice: InvoiceEntity,
        customer: CustomerEntity?,
        items: List<InvoiceItemEntity>,
        profile: CompanyProfileEntity? = null
    ): File {
        val safeNomor = suratJalan.nomorSuratJalan.replace("/", "_").replace("\\", "_")

        // Parse nama kurir dan plat
        val rawKurir = suratJalan.namaKurir?.trim()
        val kurirSudahDiisi = !rawKurir.isNullOrBlank()
        var namaKurir: String? = null
        var nomorPolisi: String? = null
        if (kurirSudahDiisi) {
            val validRaw = rawKurir!!
            if (validRaw.contains(" - Plat: ")) {
                val parts = validRaw.split(" - Plat: ")
                namaKurir = parts[0].trim()
                nomorPolisi = parts.getOrNull(1)?.trim()
            } else if (validRaw.contains(" Plat: ")) {
                val parts = validRaw.split(" Plat: ")
                namaKurir = parts[0].trim()
                nomorPolisi = parts.getOrNull(1)?.trim()
            } else {
                namaKurir = validRaw
            }
        }

        // Pisahkan item Body dan item Tutup sesuai relasi pairedKodeBarang atau itemType
        val bodyItems = items.filter { it.itemType.equals("BODY", ignoreCase = true) }
        val pairedTutupCodes = mutableSetOf<String>()
        val resultItems = mutableListOf<com.gudangku.admin.pdf.SuratJalanItem>()

        for (body in bodyItems) {
            val pairedLid = items.find {
                it.kodeBarang == body.pairedKodeBarang ||
                (it.itemType.equals("TUTUP", ignoreCase = true) && !pairedTutupCodes.contains(it.kodeBarang))
            }
            val tutupItem = if (pairedLid != null && !pairedTutupCodes.contains(pairedLid.kodeBarang)) {
                pairedTutupCodes.add(pairedLid.kodeBarang)
                com.gudangku.admin.pdf.SuratJalanItemTutup(
                    kodeBarang = pairedLid.kodeBarang,
                    keterangan = pairedLid.namaBarang,
                    qty = if (pairedLid.qtyTutup > 0) pairedLid.qtyTutup else pairedLid.qty,
                    unit = pairedLid.unit
                )
            } else if (!body.warnaTutup.isNullOrBlank() && body.warnaTutup != "-") {
                val effectiveQtyTutup = if (body.qtyTutup > 0) body.qtyTutup else body.qty
                com.gudangku.admin.pdf.SuratJalanItemTutup(
                    kodeBarang = "LID-${body.warnaTutup}",
                    keterangan = "Tutup Lid ${body.warnaTutup}",
                    qty = effectiveQtyTutup,
                    unit = "PCS"
                )
            } else null

            val ketSablon = if (!body.printSablon.isNullOrBlank() && body.printSablon != "Polos") {
                val warnaDetail = if (!body.warnaSablon2.isNullOrBlank() && body.warnaSablon2 != "-") {
                    "${body.warnaSablon ?: "-"} + ${body.warnaSablon2}"
                } else {
                    body.warnaSablon ?: ""
                }
                "${body.namaBarang} [Sablon: ${body.printSablon} $warnaDetail]".trim()
            } else {
                body.namaBarang
            }

            resultItems.add(
                com.gudangku.admin.pdf.SuratJalanItem(
                    kodeBarang = body.kodeBarang,
                    keterangan = ketSablon,
                    qty = body.qty,
                    unit = body.unit,
                    tutup = tutupItem
                )
            )
        }

        // Tambahkan item non-body yang belum di-pair
        for (item in items) {
            if (item.itemType.equals("BODY", ignoreCase = true)) continue
            if (pairedTutupCodes.contains(item.kodeBarang)) continue

            resultItems.add(
                com.gudangku.admin.pdf.SuratJalanItem(
                    kodeBarang = item.kodeBarang,
                    keterangan = item.namaBarang,
                    qty = item.qty,
                    unit = item.unit,
                    tutup = null
                )
            )
        }

        val catatanStr = if (suratJalan.catatan == "CLOSED" || suratJalan.catatan.isNullOrBlank()) {
            "Mohon dicek jumlah & kondisi barang saat serah terima."
        } else {
            suratJalan.catatan
        }

        val data = com.gudangku.admin.pdf.SuratJalanData(
            nomorSuratJalan = suratJalan.nomorSuratJalan,
            tanggal = Formatters.formatDateIndo(suratJalan.tanggal),
            nomorInvoiceRef = invoice.nomorInvoice,
            namaPelanggan = customer?.namaCustomer ?: "Pelanggan Umum",
            namaBisnisPelanggan = customer?.namaBisnis,
            alamatPelanggan = invoice.alamatTujuan(customer) ?: "-",
            items = resultItems,
            catatan = catatanStr,
            kurirSudahDiisi = kurirSudahDiisi,
            namaKurir = namaKurir,
            nomorPolisi = nomorPolisi
        )

        val generator = com.gudangku.admin.pdf.SuratJalanPdfGenerator(context)
        return generator.generate(data, "SJ_${safeNomor}.pdf")
    }

    private fun rightAlign(paint: Paint): Paint = Paint(paint).apply { textAlign = Paint.Align.RIGHT }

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
                // Jika satu kata sendiri lebih lebar dari maxWidth, potong paksa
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
        return wrapTextByWidth(text, COL_KETERANGAN - 6f, paintNormal)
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
