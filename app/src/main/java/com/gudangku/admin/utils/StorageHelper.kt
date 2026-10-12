package com.gudangku.admin.utils

import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Matrix
import android.media.ExifInterface
import android.content.Context
import android.net.Uri
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.io.File
import java.io.IOException
import java.util.UUID

/**
 * StorageHelper
 * Menyimpan file media/gambar dari URI sementara (Photo Picker / GMS Camera Scanner)
 * ke penyimpanan internal permanen aplikasi (context.filesDir) dengan kompresi cerdas
 * (Smart Image Compression) agar hemat penyimpanan hingga ~95% tanpa mengurangi keterbacaan teks nota.
 */
object StorageHelper {

    suspend fun saveUriToInternalStorage(
        context: Context,
        uri: Uri,
        subDir: String,
        prefix: String = "doc"
    ): String? = withContext(Dispatchers.IO) {
        val inputStream = try {
            context.contentResolver.openInputStream(uri)
        } catch (e: SecurityException) {
            return@withContext null
        } catch (e: IOException) {
            return@withContext null
        } ?: return@withContext null

        var destFile: File? = null
        var tempFile: File? = null
        try {
            val dir = File(context.filesDir, subDir)
            if (!dir.exists() && !dir.mkdirs()) {
                inputStream.close()
                return@withContext null
            }

            val uniqueFileName = "${prefix}_${UUID.randomUUID()}.jpg"
            destFile = File(dir, uniqueFileName)
            tempFile = File(dir, "temp_${UUID.randomUUID()}.tmp")

            // 1. Simpan stream asli sementara
            val bytesCopied = inputStream.use { input ->
                tempFile.outputStream().use { output ->
                    input.copyTo(output)
                }
            }

            if (bytesCopied <= 0 || !tempFile.exists() || tempFile.length() <= 0) {
                tempFile.delete()
                return@withContext null
            }

            // 2. Decode batas dimensi (inJustDecodeBounds)
            val boundsOptions = BitmapFactory.Options().apply { inJustDecodeBounds = true }
            BitmapFactory.decodeFile(tempFile.absolutePath, boundsOptions)
            val origWidth = boundsOptions.outWidth
            val origHeight = boundsOptions.outHeight

            val maxDimension = 1440 // Standar dokumen tajam Full-HD
            var inSampleSize = 1
            if (origWidth > maxDimension || origHeight > maxDimension) {
                val halfHeight = origHeight / 2
                val halfWidth = origWidth / 2
                while ((halfHeight / inSampleSize) >= maxDimension && (halfWidth / inSampleSize) >= maxDimension) {
                    inSampleSize *= 2
                }
            }

            // 3. Decode Bitmap dengan subsampling
            val decodeOptions = BitmapFactory.Options().apply {
                this.inSampleSize = inSampleSize
            }
            val rawBitmap = BitmapFactory.decodeFile(tempFile.absolutePath, decodeOptions)

            if (rawBitmap != null) {
                // Periksa orientasi EXIF agar foto kamera tidak miring/terbalik
                val orientation = try {
                    val exif = ExifInterface(tempFile.absolutePath)
                    exif.getAttributeInt(ExifInterface.TAG_ORIENTATION, ExifInterface.ORIENTATION_NORMAL)
                } catch (e: Exception) {
                    ExifInterface.ORIENTATION_NORMAL
                }

                val matrix = Matrix()
                when (orientation) {
                    ExifInterface.ORIENTATION_ROTATE_90 -> matrix.postRotate(90f)
                    ExifInterface.ORIENTATION_ROTATE_180 -> matrix.postRotate(180f)
                    ExifInterface.ORIENTATION_ROTATE_270 -> matrix.postRotate(270f)
                }

                // Hitung skala jika masih melebihi maxDimension setelah subsampling
                val currentWidth = rawBitmap.width
                val currentHeight = rawBitmap.height
                if (currentWidth > maxDimension || currentHeight > maxDimension) {
                    val maxSide = maxOf(currentWidth, currentHeight).toFloat()
                    val scaleFactor = maxDimension.toFloat() / maxSide
                    matrix.postScale(scaleFactor, scaleFactor)
                }

                val finalBitmap = Bitmap.createBitmap(
                    rawBitmap, 0, 0, rawBitmap.width, rawBitmap.height, matrix, true
                )

                // 4. Kompresi JPEG kualitas 82% (Sweet spot teks tajam + hemat memori 95%)
                destFile.outputStream().use { out ->
                    finalBitmap.compress(Bitmap.CompressFormat.JPEG, 82, out)
                }

                if (finalBitmap != rawBitmap) {
                    finalBitmap.recycle()
                }
                rawBitmap.recycle()
                tempFile.delete()
            } else {
                // Fallback jika bukan format gambar biasa: gunakan file langsung
                tempFile.renameTo(destFile)
            }

            if (destFile.exists() && destFile.length() > 0) {
                destFile.absolutePath
            } else {
                if (destFile.exists()) destFile.delete()
                null
            }
        } catch (e: Exception) {
            tempFile?.let { if (it.exists()) it.delete() }
            destFile?.let { if (it.exists()) it.delete() }
            null
        }
    }

    /**
     * Menyimpan file ke penyimpanan internal permanen, kemudian mengunggahnya
     * melalui rantai failover cerdas: Cloudinary -> Firebase Storage -> Google Cloud Storage (GCS).
     * Mengembalikan URL Cloud aman (HTTPS) agar dapat diakses dari perangkat lain,
     * atau path lokal jika sedang offline.
     */
    suspend fun saveAndUploadImage(
        context: Context,
        uri: Uri,
        subDir: String,
        prefix: String = "doc"
    ): String? = withContext(Dispatchers.IO) {
        val localPath = saveUriToInternalStorage(context, uri, subDir, prefix) ?: return@withContext null
        try {
            val localFile = File(localPath)
            val uploadResult = UnifiedStorageManager.uploadImageWithFailover(localFile, subDir)
            if (uploadResult.urlOrPath.isNotBlank()) {
                return@withContext uploadResult.urlOrPath
            }
        } catch (e: Exception) {
            // Jika seluruh cloud gagal / offline, gunakan path lokal
        }
        localPath
    }
}
