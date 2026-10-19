package com.gudangku.admin.utils

import android.content.Context
import android.util.Base64
import androidx.work.CoroutineWorker
import androidx.work.ExistingPeriodicWorkPolicy
import androidx.work.PeriodicWorkRequestBuilder
import androidx.work.WorkManager
import androidx.work.WorkerParameters
import com.google.firebase.firestore.FirebaseFirestore
import com.google.firebase.firestore.Query
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.tasks.await
import kotlinx.coroutines.withContext
import okhttp3.MediaType.Companion.toMediaTypeOrNull
import okhttp3.MultipartBody
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.RequestBody.Companion.toRequestBody
import org.json.JSONObject
import java.io.ByteArrayOutputStream
import java.io.File
import java.security.SecureRandom
import java.util.concurrent.TimeUnit
import javax.crypto.Cipher
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec
import javax.crypto.spec.SecretKeySpec

/**
 * Backup otomatis harian memakai format ZIP [BackupHelper] (bisa dipulihkan lewat tombol Restore di Pengaturan).
 * Disimpan di folder aplikasi (bukan cache, 8 salinan terakhir) dan, di HP Owner, juga ke cloud lewat [BackupCloud]
 * supaya data tidak ikut hilang kalau HP hilang atau aplikasi di-uninstall.
 */
object BackupData {
    private const val SIMPAN = 8

    fun folder(context: Context): File = File(context.getExternalFilesDir(null), "Backup").apply { mkdirs() }

    suspend fun buat(context: Context): File = withContext(Dispatchers.IO) {
        val zip = BackupHelper.createBackupZip(context)
        val tujuan = File(folder(context), zip.name)
        zip.copyTo(tujuan, overwrite = true)
        zip.delete()
        folder(context).listFiles()?.sortedByDescending { it.name }?.drop(SIMPAN)?.forEach { it.delete() }
        tujuan
    }

    fun jadwalkan(context: Context) {
        val wm = WorkManager.getInstance(context)
        wm.cancelUniqueWork("backup_mingguan") // jadwal lama
        wm.enqueueUniquePeriodicWork(
            "backup_harian",
            ExistingPeriodicWorkPolicy.KEEP,
            PeriodicWorkRequestBuilder<Pekerja>(1, TimeUnit.DAYS).build()
        )
    }

    class Pekerja(context: Context, params: WorkerParameters) : CoroutineWorker(context, params) {
        override suspend fun doWork(): Result = try {
            buat(applicationContext)
            if (com.gudangku.admin.auth.FirebaseAuthManager.isOwner()) BackupCloud.unggah(applicationContext)
            Result.success()
        } catch (e: Exception) {
            Result.retry()
        }
    }
}

/**
 * Backup data (database saja; foto bukti sudah tersimpan di Cloudinary lewat upload biasa) ke Cloudinary, gratis.
 * Link Cloudinary bisa dibuka siapa pun yang tahu alamatnya, jadi isinya dienkripsi AES-GCM dengan kunci acak yang
 * disimpan di Firestore (system/kunci_backup; hanya staf terdaftar yang bisa membaca). Daftar backup di koleksi "backup".
 */
object BackupCloud {
    private const val UPLOAD_URL = "https://api.cloudinary.com/v1_1/kznivbf4/raw/upload"
    private const val UPLOAD_PRESET = "indopack_upload"
    private const val BATAS_BYTE = 9_500_000 // batas file raw paket gratis Cloudinary 10 MB

    data class Cadangan(val id: String, val tanggal: String, val url: String, val ukuran: Long)

    private val firestore get() = FirebaseFirestore.getInstance()
    private val client by lazy {
        OkHttpClient.Builder().connectTimeout(30, TimeUnit.SECONDS).readTimeout(120, TimeUnit.SECONDS).writeTimeout(120, TimeUnit.SECONDS).build()
    }

    // shortcut: dua HP Owner yang membuat kunci pertama di detik yang sama bisa saling menimpa; pakai transaksi kalau ada >1 HP mesin
    private suspend fun kunci(): SecretKey {
        val ref = firestore.collection("system").document("kunci_backup")
        val tersimpan = ref.get().await().getString("kunci")
        val bytes = tersimpan?.let { Base64.decode(it, Base64.NO_WRAP) }
            ?: ByteArray(32).also { SecureRandom().nextBytes(it); ref.set(mapOf("kunci" to Base64.encodeToString(it, Base64.NO_WRAP))).await() }
        return SecretKeySpec(bytes, "AES")
    }

    fun enkripsi(data: ByteArray, key: SecretKey): ByteArray {
        val iv = ByteArray(12).also { SecureRandom().nextBytes(it) }
        val c = Cipher.getInstance("AES/GCM/NoPadding").apply { init(Cipher.ENCRYPT_MODE, key, GCMParameterSpec(128, iv)) }
        return iv + c.doFinal(data)
    }

    fun dekripsi(data: ByteArray, key: SecretKey): ByteArray {
        val c = Cipher.getInstance("AES/GCM/NoPadding").apply { init(Cipher.DECRYPT_MODE, key, GCMParameterSpec(128, data, 0, 12)) }
        return c.doFinal(data, 12, data.size - 12)
    }

    /** ZIP berisi database saja (format yang sama dengan backup biasa, jadi restore memakai jalur yang sama). */
    private fun zipDatabase(context: Context): ByteArray {
        try {
            (context.applicationContext as? com.gudangku.admin.GudangKuApp)?.database?.openHelper?.writableDatabase
                ?.query("PRAGMA wal_checkpoint(FULL)")?.close()
        } catch (_: Exception) {}
        val dbFile = context.getDatabasePath("indopack_gudang.db")
        val tanpaFoto = File(context.cacheDir, "kosong").apply { mkdirs() }
        return ByteArrayOutputStream().also {
            BackupHelper.writeBackupToStream(it, tanpaFoto, dbFile, File(dbFile.parentFile, "indopack_gudang.db-wal"), File(dbFile.parentFile, "indopack_gudang.db-shm"))
        }.toByteArray()
    }

    /** Enkripsi + unggah. Mengembalikan tanggal backup, atau melempar error dengan pesan yang bisa ditampilkan. */
    suspend fun unggah(context: Context): String = withContext(Dispatchers.IO) {
        val terenkripsi = enkripsi(zipDatabase(context), kunci())
        check(terenkripsi.size <= BATAS_BYTE) { "Backup ${terenkripsi.size / 1_000_000} MB melebihi batas gratis Cloudinary 10 MB" }
        val tanggal = Formatters.getCurrentDateTimeStr()
        val nama = "backup_indopack_${System.currentTimeMillis()}.bin"
        val body = MultipartBody.Builder().setType(MultipartBody.FORM)
            .addFormDataPart("upload_preset", UPLOAD_PRESET)
            .addFormDataPart("file", nama, terenkripsi.toRequestBody("application/octet-stream".toMediaTypeOrNull()))
            .build()
        val url = client.newCall(Request.Builder().url(UPLOAD_URL).post(body).build()).execute().use { resp ->
            val teks = resp.body?.string().orEmpty()
            check(resp.isSuccessful) { "Upload backup gagal (${resp.code})" }
            JSONObject(teks).optString("secure_url").ifBlank { error("Upload backup gagal: tidak ada alamat file") }
        }
        firestore.collection("backup").document(nama.removeSuffix(".bin"))
            .set(mapOf("tanggal" to tanggal, "url" to url, "ukuran" to terenkripsi.size.toLong(), "dibuat" to System.currentTimeMillis())).await()
        tanggal
    }

    suspend fun daftar(): List<Cadangan> = withContext(Dispatchers.IO) {
        firestore.collection("backup").orderBy("dibuat", Query.Direction.DESCENDING).limit(15).get().await().documents.mapNotNull { d ->
            val url = d.getString("url") ?: return@mapNotNull null
            Cadangan(d.id, d.getString("tanggal") ?: d.id, url, d.getLong("ukuran") ?: 0L)
        }
    }

    /** Unduh + dekripsi ke file ZIP sementara, siap dipulihkan lewat BackupHelper.restoreBackupZip. */
    suspend fun unduh(context: Context, c: Cadangan): File = withContext(Dispatchers.IO) {
        val data = client.newCall(Request.Builder().url(c.url).build()).execute().use { resp ->
            check(resp.isSuccessful) { "Gagal mengunduh backup (${resp.code})" }
            resp.body!!.bytes()
        }
        File(context.cacheDir, "pulihkan_${c.id}.zip").apply { writeBytes(dekripsi(data, kunci())) }
    }
}
