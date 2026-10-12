package com.gudangku.admin.utils

import android.util.Log
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import okhttp3.MediaType.Companion.toMediaTypeOrNull
import okhttp3.MultipartBody
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.RequestBody.Companion.asRequestBody
import org.json.JSONObject
import java.io.File
import java.util.concurrent.TimeUnit

/**
 * CloudinaryHelper
 * Mengunggah file gambar (bukti transfer, surat jalan, foto opname)
 * ke Cloudinary secara direct unsigned upload.
 * URL aman HTTPS (https://res.cloudinary.com/...) akan disimpan di database
 * sehingga semua perangkat yang terhubung langsung bisa melihat foto yang sama.
 */
object CloudinaryHelper {
    private const val TAG = "CloudinaryHelper"
    private const val CLOUD_NAME = "kznivbf4"
    private const val UPLOAD_PRESET = "indopack_upload"
    private const val UPLOAD_URL = "https://api.cloudinary.com/v1_1/$CLOUD_NAME/image/upload"

    private val client by lazy {
        OkHttpClient.Builder()
            .connectTimeout(30, TimeUnit.SECONDS)
            .readTimeout(30, TimeUnit.SECONDS)
            .writeTimeout(30, TimeUnit.SECONDS)
            .build()
    }

    /**
     * Upload file gambar ke Cloudinary.
     * Mengembalikan URL HTTPS Cloudinary jika berhasil, atau null jika gagal/offline.
     */
    suspend fun uploadImage(file: File): String? = withContext(Dispatchers.IO) {
        if (!file.exists() || file.length() == 0L) {
            Log.w(TAG, "File tidak ada atau kosong: ${file.absolutePath}")
            return@withContext null
        }

        try {
            val requestBody = MultipartBody.Builder()
                .setType(MultipartBody.FORM)
                .addFormDataPart("upload_preset", UPLOAD_PRESET)
                .addFormDataPart(
                    "file",
                    file.name,
                    file.asRequestBody("image/*".toMediaTypeOrNull())
                )
                .build()

            val request = Request.Builder()
                .url(UPLOAD_URL)
                .post(requestBody)
                .build()

            val response = client.newCall(request).execute()
            val responseBody = response.body?.string()

            if (response.isSuccessful && !responseBody.isNullOrBlank()) {
                val json = JSONObject(responseBody)
                val secureUrl = json.optString("secure_url")
                if (secureUrl.isNotEmpty()) {
                    Log.d(TAG, "Upload Cloudinary berhasil: $secureUrl")
                    return@withContext secureUrl
                }
            } else {
                Log.e(TAG, "Upload Cloudinary gagal: code=${response.code}, body=$responseBody")
            }
        } catch (e: Exception) {
            Log.e(TAG, "Exception saat upload Cloudinary: ${e.message}", e)
        }
        return@withContext null
    }
}
