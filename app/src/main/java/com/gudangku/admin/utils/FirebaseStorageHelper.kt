package com.gudangku.admin.utils

import android.net.Uri
import android.util.Log
import com.google.firebase.ktx.Firebase
import com.google.firebase.storage.ktx.storage
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.tasks.await
import kotlinx.coroutines.withContext
import java.io.File

/**
 * FirebaseStorageHelper (Tier 2 Cloud Storage)
 * Bertugas mengunggah file media atau dokumen ke Firebase Storage (Google Cloud backend).
 * Aktif otomatis sebagai fallback jika Cloudinary mencapai batas kuota / overcapacity,
 * atau untuk file dokumen non-gambar (seperti backup database & laporan Excel).
 */
object FirebaseStorageHelper {
    private const val TAG = "FirebaseStorageHelper"

    /**
     * Mengunggah file ke Firebase Storage dan mengembalikan Public Download URL.
     * Mengembalikan null jika gagal atau kuota terlampaui.
     */
    suspend fun uploadFile(file: File, folder: String = "documents"): String? = withContext(Dispatchers.IO) {
        if (!file.exists() || file.length() == 0L) {
            Log.w(TAG, "File tidak ditemukan atau kosong: ${file.absolutePath}")
            return@withContext null
        }

        try {
            val storageRef = Firebase.storage.reference
            val fileUri = Uri.fromFile(file)
            val destinationRef = storageRef.child("$folder/${file.name}")

            Log.d(TAG, "Memulai upload ke Firebase Storage: ${destinationRef.path}")
            val uploadTask = destinationRef.putFile(fileUri).await()
            val downloadUrl = destinationRef.downloadUrl.await().toString()

            Log.d(TAG, "Upload Firebase Storage sukses: $downloadUrl (size=${uploadTask.bytesTransferred} bytes)")
            downloadUrl
        } catch (e: Exception) {
            Log.e(TAG, "Gagal upload ke Firebase Storage: ${e.message}", e)
            null
        }
    }
}
