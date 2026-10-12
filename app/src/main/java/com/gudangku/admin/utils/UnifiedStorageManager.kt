package com.gudangku.admin.utils

import android.content.Context
import android.util.Log
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.io.File

/**
 * UnifiedStorageManager
 * Pengelola arsitektur Multi-Cloud Storage Failover (Tier 1 -> Tier 2 -> Tier 3).
 *
 * Strategi:
 * 1. TIER 1 (Cloudinary): Prioritas utama untuk foto/gambar (bukti transfer, surat jalan, nota fisik).
 *    Kelebihan: Kuota 25 Kredit gratis, auto-compression, rendering cepat.
 *
 * 2. TIER 2 (Firebase Storage): Cadangan otomatis jika Cloudinary overcapacity / error,
 *    dan jalur utama untuk file dokumen (laporan Excel & backup database).
 *    Kelebihan: 1 GB gratis per bulan, integrasi instan dengan security rules.
 *
 * 3. TIER 3 (Google Cloud Storage / GCS): Cadangan darurat skala tak terbatas (Failover Utama).
 *    Jika kuota gratis Tier 1 & Tier 2 habis, data tetap 100% aman tersimpan di Google Cloud.
 *
 * 4. LOCAL FALLBACK: Jika perangkat sedang offline tanpa internet, file tetap aman di memori lokal HP
 *    dan siap disinkronisasi ketika online kembali.
 */
object UnifiedStorageManager {
    private const val TAG = "UnifiedStorageManager"

    enum class StorageProvider {
        CLOUDINARY,
        FIREBASE_STORAGE,
        GOOGLE_CLOUD_STORAGE,
        LOCAL_ONLY
    }

    data class UploadResult(
        val urlOrPath: String,
        val provider: StorageProvider,
        val isRemote: Boolean
    )

    // Status pemantauan kesehatan provider terakhir
    var lastUsedProvider: StorageProvider = StorageProvider.LOCAL_ONLY
        private set

    /**
     * Upload file gambar dengan rantai failover otomatis:
     * Cloudinary -> Firebase Storage -> Google Cloud Storage -> Simpan Lokal
     */
    suspend fun uploadImageWithFailover(
        file: File,
        folder: String = "indopack_media"
    ): UploadResult = withContext(Dispatchers.IO) {
        if (!file.exists() || file.length() == 0L) {
            return@withContext UploadResult(file.absolutePath, StorageProvider.LOCAL_ONLY, false)
        }

        // --- TIER 1: CLOUDINARY ---
        try {
            Log.d(TAG, "Mencoba upload Tier 1 (Cloudinary)...")
            val cloudinaryUrl = CloudinaryHelper.uploadImage(file)
            if (!cloudinaryUrl.isNullOrBlank()) {
                lastUsedProvider = StorageProvider.CLOUDINARY
                Log.i(TAG, "Berhasil upload via Tier 1 [Cloudinary]: $cloudinaryUrl")
                return@withContext UploadResult(cloudinaryUrl, StorageProvider.CLOUDINARY, true)
            }
            Log.w(TAG, "Tier 1 [Cloudinary] gagal/penuh, mengalihkan ke Tier 2 [Firebase Storage]...")
        } catch (e: Exception) {
            Log.w(TAG, "Exception di Tier 1 [Cloudinary]: ${e.message}. Fallback ke Tier 2...")
        }

        // --- TIER 2: FIREBASE STORAGE ---
        try {
            Log.d(TAG, "Mencoba upload Tier 2 (Firebase Storage)...")
            val firebaseUrl = FirebaseStorageHelper.uploadFile(file, folder)
            if (!firebaseUrl.isNullOrBlank()) {
                lastUsedProvider = StorageProvider.FIREBASE_STORAGE
                Log.i(TAG, "Berhasil upload via Tier 2 [Firebase Storage]: $firebaseUrl")
                return@withContext UploadResult(firebaseUrl, StorageProvider.FIREBASE_STORAGE, true)
            }
            Log.w(TAG, "Tier 2 [Firebase Storage] gagal/penuh, mengalihkan ke Tier 3 [Google Cloud Storage]...")
        } catch (e: Exception) {
            Log.w(TAG, "Exception di Tier 2 [Firebase Storage]: ${e.message}. Fallback ke Tier 3...")
        }

        // --- TIER 3: GOOGLE CLOUD STORAGE (CADANGAN TERAKHIR) ---
        try {
            Log.d(TAG, "Mencoba upload Tier 3 (Google Cloud Storage)...")
            val gcsUrl = GoogleCloudStorageHelper.uploadFile(file, folder)
            if (!gcsUrl.isNullOrBlank()) {
                lastUsedProvider = StorageProvider.GOOGLE_CLOUD_STORAGE
                Log.i(TAG, "Berhasil upload via Tier 3 [Google Cloud Storage]: $gcsUrl")
                return@withContext UploadResult(gcsUrl, StorageProvider.GOOGLE_CLOUD_STORAGE, true)
            }
            Log.w(TAG, "Tier 3 [Google Cloud Storage] gagal.")
        } catch (e: Exception) {
            Log.e(TAG, "Exception di Tier 3 [Google Cloud Storage]: ${e.message}")
        }

        // --- FALLBACK LOKAL (OFFLINE / NO INTERNET) ---
        lastUsedProvider = StorageProvider.LOCAL_ONLY
        Log.i(TAG, "Koneksi offline atau semua cloud gagal, menggunakan path lokal: ${file.absolutePath}")
        UploadResult(file.absolutePath, StorageProvider.LOCAL_ONLY, false)
    }

    /**
     * Upload file dokumen (Excel / Database Backup).
     * Jalur langsung ke Firebase Storage -> Google Cloud Storage (melewati Cloudinary yang khusus media gambar).
     */
    suspend fun uploadDocumentWithFailover(
        file: File,
        folder: String = "indopack_docs"
    ): UploadResult = withContext(Dispatchers.IO) {
        if (!file.exists() || file.length() == 0L) {
            return@withContext UploadResult(file.absolutePath, StorageProvider.LOCAL_ONLY, false)
        }

        // 1. Coba Firebase Storage
        try {
            val firebaseUrl = FirebaseStorageHelper.uploadFile(file, folder)
            if (!firebaseUrl.isNullOrBlank()) {
                lastUsedProvider = StorageProvider.FIREBASE_STORAGE
                return@withContext UploadResult(firebaseUrl, StorageProvider.FIREBASE_STORAGE, true)
            }
        } catch (e: Exception) {
            Log.w(TAG, "Gagal upload dokumen ke Firebase Storage: ${e.message}")
        }

        // 2. Coba Google Cloud Storage
        try {
            val gcsUrl = GoogleCloudStorageHelper.uploadFile(file, folder)
            if (!gcsUrl.isNullOrBlank()) {
                lastUsedProvider = StorageProvider.GOOGLE_CLOUD_STORAGE
                return@withContext UploadResult(gcsUrl, StorageProvider.GOOGLE_CLOUD_STORAGE, true)
            }
        } catch (e: Exception) {
            Log.e(TAG, "Gagal upload dokumen ke GCS: ${e.message}")
        }

        // 3. Fallback lokal
        lastUsedProvider = StorageProvider.LOCAL_ONLY
        UploadResult(file.absolutePath, StorageProvider.LOCAL_ONLY, false)
    }
}
