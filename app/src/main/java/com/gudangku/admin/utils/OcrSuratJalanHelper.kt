package com.gudangku.admin.utils

import android.content.Context
import android.net.Uri
import com.google.mlkit.vision.common.InputImage
import com.google.mlkit.vision.text.TextRecognition
import com.google.mlkit.vision.text.latin.TextRecognizerOptions
import com.gudangku.admin.data.local.entities.ProductEntity
import kotlinx.coroutines.suspendCancellableCoroutine
import java.util.UUID
import java.util.regex.Pattern
import kotlin.coroutines.resume

data class OcrSuratJalanLine(
    val id: String = UUID.randomUUID().toString(),
    val rawLineText: String,
    val matchedKodeBarang: String? = null,
    val matchedNamaBarang: String = "",
    val detectedQty: Int = 1,
    val detectedUom: String = "Pcs",
    val isiPerDus: Int? = null,
    val manualSelectedProduct: ProductEntity? = null,
    val hargaBeli: Double = 0.0,
    val hargaBeliPerDus: Double? = null,
    val updateMasterHargaBeli: Boolean = true,
    val isAmbiguous: Boolean = false,
    val matchConfidence: String = "YAKIN" // "YAKIN" or "PERLU_DICEK"
)

data class OcrSuratJalanResult(
    val rawText: String,
    val nomorSuratJalan: String? = null,
    val supplierName: String? = null,
    val tanggal: String? = null,
    val detectedLines: List<OcrSuratJalanLine> = emptyList(),
    val imageUri: Uri? = null
)

object OcrSuratJalanHelper {

    private val recognizer by lazy {
        TextRecognition.getClient(TextRecognizerOptions.DEFAULT_OPTIONS)
    }

    suspend fun parseSuratJalanImage(
        context: Context,
        imageUri: Uri,
        availableProducts: List<ProductEntity>
    ): OcrSuratJalanResult = suspendCancellableCoroutine { continuation ->
        try {
            val inputImage = InputImage.fromFilePath(context, imageUri)
            recognizer.process(inputImage)
                .addOnSuccessListener { visionText ->
                    val result = processExtractedText(visionText.text, availableProducts, imageUri)
                    continuation.resume(result)
                }
                .addOnFailureListener {
                    continuation.resume(
                        OcrSuratJalanResult(
                            rawText = "",
                            nomorSuratJalan = null,
                            supplierName = null,
                            tanggal = null,
                            detectedLines = emptyList(),
                            imageUri = imageUri
                        )
                    )
                }
        } catch (e: Exception) {
            continuation.resume(
                OcrSuratJalanResult(
                    rawText = "",
                    nomorSuratJalan = null,
                    supplierName = null,
                    tanggal = null,
                    detectedLines = emptyList(),
                    imageUri = imageUri
                )
            )
        }
    }

    fun processExtractedText(
        raw: String,
        availableProducts: List<ProductEntity>,
        imageUri: Uri? = null
    ): OcrSuratJalanResult {
        val lines = raw.lines().map { it.trim() }.filter { it.isNotBlank() }

        var nomorSuratJalan: String? = null
        var supplierName: String? = null
        var tanggal: String? = null

        val sjPattern = Pattern.compile("(?i)(?:no(?:mor)?\\.?\\s*(?:sj|inv|faktur)?|sj|surat\\s*jalan|do|delivery\\s*order)[\\s:]*([A-Za-z0-9\\/\\-]+)")
        val datePattern = Pattern.compile("(\\b\\d{1,2}[\\/\\-\\.\\s](?:[A-Za-z]+|\\d{1,2})[\\/\\-\\.\\s]\\d{2,4}\\b)")
        val supplierKeywords = listOf("pt", "cv", "ud", "toko", "supplier", "pabrik", "distributor")

        // 1. Ekstraksi Metadata Header
        for ((idx, line) in lines.take(12).withIndex()) {
            val lower = line.lowercase()

            // Cek No SJ / No INV
            val m = sjPattern.matcher(line)
            if (m.find()) {
                val candidate = m.group(1)?.trim()
                if (!candidate.isNullOrBlank() && candidate.length >= 3 && !candidate.equals("inv", true) && !candidate.equals("sj", true)) {
                    val isSJLine = lower.contains("sj") || lower.contains("surat") || candidate.startsWith("sj", ignoreCase = true)
                    if (nomorSuratJalan == null || (isSJLine && !nomorSuratJalan.startsWith("SJ", ignoreCase = true))) {
                        nomorSuratJalan = candidate
                    }
                }
            }

            // Cek Tanggal
            if (tanggal == null) {
                val mDate = datePattern.matcher(line)
                if (mDate.find()) {
                    tanggal = mDate.group(1)?.trim()
                }
            }

            // Cek Supplier Name
            if (supplierName == null) {
                // Jangan ambil judul dokumen umum
                val isTitleWord = lower.contains("invoice") || lower.contains("faktur") || lower.contains("surat jalan") || lower.contains("delivery order")
                if (!isTitleWord) {
                    for (kw in supplierKeywords) {
                        if (lower.startsWith(kw) || lower.contains("dari: $kw") || lower.contains("supplier: $kw")) {
                            supplierName = line.replace(Regex("(?i)^(dari|supplier|pengirim)[\\s:]*"), "").trim()
                            break
                        }
                    }
                    if (supplierName == null && (lower.contains("sentosa") || lower.contains("jaya") || lower.contains("plastik") || lower.contains("packaging") || lower.contains("paper") || lower.contains("anugerah") || lower.contains("sukses") || lower.contains("lestari"))) {
                        supplierName = line.trim()
                    }
                }
            }
        }

        // Fallback supplier: baris pertama jika berupa nama dan bukan judul umum
        if (supplierName == null && lines.isNotEmpty()) {
            val firstLine = lines.first()
            val lower = firstLine.lowercase()
            if (!lower.contains("invoice") && !lower.contains("faktur") && !lower.contains("surat jalan") && firstLine.length in 4..40) {
                supplierName = firstLine
            }
        }

        // 2. Ekstraksi Baris Item / Barang
        val candidateLines = mutableListOf<OcrSuratJalanLine>()
        val ignoreHeaderWords = listOf(
            "no", "no.", "surat", "jalan", "tanggal", "date", "kepada", "penerima", "pengirim", "pemesan",
            "hormat", "total", "sub total", "ttd", "tanda", "tangan", "hal", "lampiran", "terbilang",
            "catatan", "rekening", "bank", "bca", "mandiri", "bri", "bni", "perumahan", "blok", "jl.",
            "jalan", "kec.", "kab.", "kabupaten", "kecamatan", "kelurahan", "order proses", "ambil sendiri",
            "disc", "diskon", "dp", "down payment", "sisa tagihan", "via", "invoice", "faktur", "po.", "po"
        )

        for (line in lines) {
            val lower = line.lowercase().trim()
            if (ignoreHeaderWords.any { lower == it || lower.startsWith("$it ") || lower.startsWith("$it:") || lower.startsWith("$it -") }) {
                continue
            }
            if (line == nomorSuratJalan || line == supplierName || line == tanggal) {
                continue
            }
            // Skip address or contact lines with phone numbers or postal codes
            if (lower.contains("rt.") || lower.contains("rw.") || lower.contains("kel.") || lower.contains("+62") || lower.contains("bca ") || lower.contains("transfer")) {
                continue
            }

            // 2a. Deteksi Isi Per Dus DULU (e.g. "Dus 500pcs", "isi 500 pcs", "500pcs")
            val isiMatch = Regex("(?i)(?:dus|box|karton|isi|pack)[\\s:]*(\\d{2,5})\\s*pcs").find(line)
                ?: Regex("(?i)\\b(\\d{2,5})\\s*pcs\\b").find(line)
            val detectedIsiPerDus = isiMatch?.groupValues?.get(1)?.toIntOrNull()

            // 2b. Deteksi UoM & Kuantitas Presisi (misal: "1 DUS", "2 BOX", "1000 PCS")
            val allUomMatches = Regex("(?i)\\b(\\d{1,5})\\s*(DUS|BOX|CTN|KARTON|PACK|SLOP|IKAT|PCS|ROLL|KG)\\b").findAll(line).toList()
            // Filter match yang bukan sekadar spesifikasi kemasan isi per dus (misal Dus 500pcs)
            val validUomMatches = allUomMatches.filter { match ->
                val qty = match.groupValues[1].toIntOrNull() ?: 0
                val unit = match.groupValues[2].uppercase()
                !(detectedIsiPerDus != null && qty == detectedIsiPerDus && unit == "PCS")
            }

            // Utamakan satuan dus/pack/box jika ada, atau match terakhir (karena kolom qty biasanya di kanan deskripsi)
            val primaryUomMatch = validUomMatches.lastOrNull { it.groupValues[2].uppercase() in listOf("DUS", "BOX", "CTN", "KARTON", "PACK", "SLOP", "ROLL", "KG") }
                ?: validUomMatches.lastOrNull()

            var detectedQty = 1
            var detectedUom = "Pcs"

            if (primaryUomMatch != null) {
                detectedQty = primaryUomMatch.groupValues[1].toIntOrNull() ?: 1
                val rawUom = primaryUomMatch.groupValues[2].uppercase()
                detectedUom = when (rawUom) {
                    "DUS", "BOX", "CTN", "KARTON" -> "Dus"
                    "PACK", "SLOP", "IKAT" -> "Pack"
                    "ROLL" -> "Roll"
                    "KG" -> "Kg"
                    else -> "Pcs"
                }
            } else {
                // Fallback heuristik kuantitas: cari angka bukan tahun dan bukan dimensi
                val cleanFromDims = line.replace(Regex("\\b\\d+x\\d+(?:x\\d+)?\\b"), "")
                    .replace(Regex("\\([A-Za-z0-9\\-]+\\)"), "")
                val numberMatches = Regex("\\b(\\d{1,6})\\b").findAll(cleanFromDims).toList()
                if (numberMatches.isEmpty()) continue

                for (match in numberMatches.reversed()) {
                    val num = match.value.toIntOrNull() ?: continue
                    if (num in 1..99999 && num !in 2020..2030) {
                        detectedQty = num
                        break
                    }
                }
                detectedUom = when {
                    lower.contains("dus") || lower.contains("box") || lower.contains("karton") || lower.contains("ctn") -> "Dus"
                    lower.contains("pack") || lower.contains("slop") || lower.contains("ikat") -> "Pack"
                    lower.contains("roll") -> "Roll"
                    else -> "Pcs"
                }
            }

            // 2c. Deteksi Harga Beli dari Kolom Harga (e.g. "323.642", "121.596")
            val priceMatches = Regex("(?i)(?:rp\\.?\\s*)?\\b(\\d{1,3}(?:\\.\\d{3})+)\\b").findAll(line).toList()
            var detectedHargaBeliPerDus: Double? = null
            var detectedHargaBeli = 0.0

            if (priceMatches.isNotEmpty()) {
                val rawPrice = priceMatches.first().groupValues[1].replace(".", "").toDoubleOrNull() ?: 0.0
                if (rawPrice > 0) {
                    if (detectedUom == "Dus" && detectedIsiPerDus != null && detectedIsiPerDus > 0) {
                        detectedHargaBeliPerDus = rawPrice
                        detectedHargaBeli = Math.round((rawPrice / detectedIsiPerDus) * 100.0) / 100.0
                    } else {
                        detectedHargaBeli = rawPrice
                    }
                }
            }

            // 2d. Matching ke Master Produk dengan Bobot Kata Kunci
            val matchPair = findBestProductMatchWithScore(line, availableProducts)
            val bestMatch = matchPair?.first
            val matchScore = matchPair?.second ?: 0

            val isAmbiguous = bestMatch == null || matchScore < 5 || detectedQty <= 0
            val confidence = if (isAmbiguous) "PERLU_DICEK" else "YAKIN"

            // Jika harga beli tidak terdeteksi dari OCR, gunakan harga beli dari master produk
            if (detectedHargaBeli <= 0.0 && bestMatch != null) {
                detectedHargaBeli = bestMatch.hargaBeli
            }

            if (bestMatch != null || (primaryUomMatch != null && line.length >= 10)) {
                candidateLines.add(
                    OcrSuratJalanLine(
                        rawLineText = line,
                        matchedKodeBarang = bestMatch?.kodeBarang,
                        matchedNamaBarang = bestMatch?.namaBarang ?: line,
                        detectedQty = detectedQty,
                        detectedUom = detectedUom,
                        isiPerDus = detectedIsiPerDus ?: bestMatch?.uomDusToPcs,
                        manualSelectedProduct = bestMatch,
                        hargaBeli = detectedHargaBeli,
                        hargaBeliPerDus = detectedHargaBeliPerDus,
                        updateMasterHargaBeli = true,
                        isAmbiguous = isAmbiguous,
                        matchConfidence = confidence
                    )
                )
            }
        }

        return OcrSuratJalanResult(
            rawText = raw,
            nomorSuratJalan = nomorSuratJalan,
            supplierName = supplierName,
            tanggal = tanggal,
            detectedLines = candidateLines,
            imageUri = imageUri
        )
    }

    private fun findBestProductMatchWithScore(line: String, availableProducts: List<ProductEntity>): Pair<ProductEntity, Int>? {
        if (availableProducts.isEmpty()) return null

        val cleanLine = line.lowercase().replace(Regex("[^a-z0-9\\s]"), " ")
        val tokens = cleanLine.split("\\s+".toRegex()).filter { it.length >= 2 }
        if (tokens.isEmpty()) return null

        var bestProduct: ProductEntity? = null
        var highestScore = 0

        val highValueTokens = setOf("16oz", "14oz", "12oz", "22oz", "8oz", "500ml", "360ml", "700ml")
        val categoryTokens = setOf("injection", "thinwall", "tutup", "lid", "cup", "paper", "bowl", "straw", "sedotan")

        for (prod in availableProducts) {
            val prodTokens = (prod.namaBarang + " " + prod.kodeBarang).lowercase()
                .replace(Regex("[^a-z0-9\\s]"), " ")
                .split("\\s+".toRegex())
                .filter { it.length >= 2 }

            var score = 0
            for (token in tokens) {
                if (prodTokens.contains(token)) {
                    score += when {
                        highValueTokens.contains(token) -> 5
                        categoryTokens.contains(token) -> 4
                        token.all { it.isDigit() } -> 3
                        else -> 2
                    }
                }
            }

            // Bonus jika kodeBarang langsung ada di baris
            if (cleanLine.contains(prod.kodeBarang.lowercase())) {
                score += 12
            }

            if (score > highestScore && score >= 3) {
                highestScore = score
                bestProduct = prod
            }
        }

        return if (bestProduct != null) Pair(bestProduct, highestScore) else null
    }
}
