package com.gudangku.admin.utils

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.net.Uri
import com.google.mlkit.vision.common.InputImage
import com.google.mlkit.vision.text.TextRecognition
import com.google.mlkit.vision.text.latin.TextRecognizerOptions
import kotlinx.coroutines.suspendCancellableCoroutine
import java.io.File
import java.io.FileOutputStream
import java.text.SimpleDateFormat
import java.util.*
import java.util.regex.Pattern
import kotlin.coroutines.resume

data class OcrReceiptResult(
    val rawText: String,
    val nominal: Double?,
    val tanggal: String?,
    val bankName: String?,
    val nomorReferensi: String?,
    val confidenceAccurate: Boolean
)

object OcrReceiptHelper {

    private val recognizer by lazy {
        TextRecognition.getClient(TextRecognizerOptions.DEFAULT_OPTIONS)
    }

    /**
     * Compress bitmap to JPEG 75% & resize max width 1080px, saved to internal context.filesDir/receipts
     */
    fun saveAndCompressReceiptImage(context: Context, sourceBitmap: Bitmap): String {
        val outDir = File(context.filesDir, "receipts")
        if (!outDir.exists()) outDir.mkdirs()

        val fileName = "REC_${UUID.randomUUID()}.jpg"
        val outFile = File(outDir, fileName)

        val maxWidth = 1080
        val scaledBitmap = if (sourceBitmap.width > maxWidth) {
            val ratio = maxWidth.toFloat() / sourceBitmap.width
            val targetHeight = (sourceBitmap.height * ratio).toInt()
            Bitmap.createScaledBitmap(sourceBitmap, maxWidth, targetHeight, true)
        } else {
            sourceBitmap
        }

        FileOutputStream(outFile).use { out ->
            scaledBitmap.compress(Bitmap.CompressFormat.JPEG, 75, out)
        }
        return outFile.absolutePath
    }

    /**
     * Memproses gambar bukti transfer offline dengan ML Kit
     */
    suspend fun parseReceiptImage(context: Context, imageUri: Uri): OcrReceiptResult =
        suspendCancellableCoroutine { continuation ->
            try {
                val inputImage = InputImage.fromFilePath(context, imageUri)
                recognizer.process(inputImage)
                    .addOnSuccessListener { visionText ->
                        val result = parseExtractedText(visionText.text)
                        continuation.resume(result)
                    }
                    .addOnFailureListener {
                        continuation.resume(
                            OcrReceiptResult(
                                rawText = "",
                                nominal = null,
                                tanggal = null,
                                bankName = null,
                                nomorReferensi = null,
                                confidenceAccurate = false
                            )
                        )
                    }
            } catch (e: Exception) {
                continuation.resume(
                    OcrReceiptResult(
                        rawText = "",
                        nominal = null,
                        tanggal = null,
                        bankName = null,
                        nomorReferensi = null,
                        confidenceAccurate = false
                    )
                )
            }
        }

    /** "2.175.000,00" (gaya Indonesia) maupun "2,175,000.00" (gaya m-banking) -> 2175000.0; 2 digit terakhir setelah pemisah = sen. */
    fun parseAngkaRupiah(raw: String): Double? {
        val sen = Regex("""[.,](\d{2})$""").find(raw)
        val bulat = if (sen != null) raw.substring(0, sen.range.first) else raw
        val digit = bulat.filter { it.isDigit() }
        if (digit.isEmpty()) return null
        return "$digit.${sen?.groupValues?.get(1) ?: "0"}".toDoubleOrNull()
    }

    fun parseExtractedText(raw: String): OcrReceiptResult {
        var nominal: Double? = null
        var tanggal: String? = null
        var bankName: String? = null
        var refNumber: String? = null

        val lines = raw.lines().map { it.trim() }

        // 1. Deteksi Bank Umum Indonesia
        val banks = listOf("BCA", "MANDIRI", "BRI", "BNI", "BSI", "PERMATA", "CIMB", "JAGO", "DANA", "OVO", "GOPAY", "QRIS")
        for (line in lines) {
            val upper = line.uppercase()
            for (b in banks) {
                if (upper.contains(b)) {
                    bankName = when (b) {
                        "BCA" -> "Transfer Bank BCA"
                        "MANDIRI" -> "Transfer Mandiri"
                        "BRI" -> "Transfer BRI"
                        "BNI" -> "Transfer BNI"
                        "BSI" -> "Bank Syariah Indonesia (BSI)"
                        "QRIS" -> "QRIS Dinamis"
                        else -> b
                    }
                    break
                }
            }
            if (bankName != null) break
        }

        // 2. Deteksi Nominal: Pola Rp, IDR, atau angka ribuan
        val nominalRegex = Pattern.compile("""(?:RP|IDR|JUMLAH|TOTAL|NOMINAL)?\s*[:=]?\s*([0-9]{1,3}(?:[.,][0-9]{3})*(?:[.,][0-9]{2})?)""", Pattern.CASE_INSENSITIVE)
        for (line in lines) {
            val upper = line.uppercase()
            if (upper.contains("RP") || upper.contains("IDR") || upper.contains("TOTAL") || upper.contains("JUMLAH") || upper.contains("NOMINAL") || upper.contains("TRANSFER")) {
                val matcher = nominalRegex.matcher(line)
                if (matcher.find()) {
                    val parsed = matcher.group(1)?.let { parseAngkaRupiah(it) }
                    if (parsed != null && parsed >= 1000) {
                        nominal = parsed
                        break
                    }
                }
            }
        }

        // 3. Deteksi Tanggal (DD/MM/YYYY atau YYYY-MM-DD atau DD MMM YYYY)
        val dateRegex = Pattern.compile("""(\d{1,2})[\/\-\.](\d{1,2}|[A-Za-z]{3,9})[\/\-\.](\d{2,4})""")
        for (line in lines) {
            val matcher = dateRegex.matcher(line)
            if (matcher.find()) {
                tanggal = matcher.group(0)
                break
            }
        }

        // 4. Deteksi No Referensi
        val refRegex = Pattern.compile("""(?:REFF?|REF|NO\.?\s*TRANS|REFERENSI)\s*[:=]?\s*([A-Za-z0-9\-]{6,25})""", Pattern.CASE_INSENSITIVE)
        for (line in lines) {
            val matcher = refRegex.matcher(line)
            if (matcher.find()) {
                refNumber = matcher.group(1)
                break
            }
        }

        val isAccurate = nominal != null && bankName != null
        return OcrReceiptResult(
            rawText = raw,
            nominal = nominal,
            tanggal = tanggal ?: Formatters.getCurrentDateStr(),
            bankName = bankName,
            nomorReferensi = refNumber,
            confidenceAccurate = isAccurate
        )
    }
}
