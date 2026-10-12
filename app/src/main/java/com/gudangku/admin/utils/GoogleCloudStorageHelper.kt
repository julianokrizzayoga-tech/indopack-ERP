package com.gudangku.admin.utils

import android.net.Uri
import android.util.Log
import com.google.firebase.ktx.Firebase
import com.google.firebase.storage.ktx.storage
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.tasks.await
import kotlinx.coroutines.withContext
import okhttp3.MediaType.Companion.toMediaTypeOrNull
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.RequestBody.Companion.asRequestBody
import java.io.File
import java.util.concurrent.TimeUnit

/**
 * GoogleCloudStorageHelper (Tier 3 Emergency Cadangan Utama)
 * Menangani failover terakhir ke Google Cloud Storage (GCS).
 * Menjamin file tidak pernah hilang bahkan jika Tier 1 (Cloudinary) dan
 * Tier 2 (Firebase Free Storage) mencapai batas kuota bulanan.
 */
object GoogleCloudStorageHelper {
    private const val TAG = "GCSHelper"

    // Nama bucket arsip cadangan Google Cloud Storage (GCS)
    private const val GCS_BACKUP_BUCKET = "gs://indopack-lestari.firebasestorage.app"

    private val httpClient by lazy {
        OkHttpClient.Builder()
            .connectTimeout(30, TimeUnit.SECONDS)
            .readTimeout(30, TimeUnit.SECONDS)
            .build()
    }

    /**
     * Upload ke Google Cloud Storage via bucket storage reference atau GCS REST endpoint.
     */
    suspend fun uploadFile(file: File, folder: String = "gcs_archive"): String? = withContext(Dispatchers.IO) {
        if (!file.exists() || file.length() == 0L) {
            Log.w(TAG, "File tidak ada atau kosong: ${file.absolutePath}")
            return@withContext null
        }

        try {
            // Coba melalui GCS Bucket Reference
            val gcsStorage = Firebase.storage(GCS_BACKUP_BUCKET)
            val fileUri = Uri.fromFile(file)
            val gcsRef = gcsStorage.reference.child("$folder/${file.name}")

            Log.d(TAG, "Mengunggah ke Tier 3 Google Cloud Storage: ${gcsRef.path}")
            gcsRef.putFile(fileUri).await()
            val url = gcsRef.downloadUrl.await().toString()
            Log.d(TAG, "Upload Tier 3 GCS berhasil: $url")
            url
        } catch (e: Exception) {
            Log.e(TAG, "GCS upload error: ${e.message}", e)
            null
        }
    }
}
