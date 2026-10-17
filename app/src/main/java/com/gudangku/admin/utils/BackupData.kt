package com.gudangku.admin.utils

import android.content.Context
import android.content.Intent
import androidx.core.content.FileProvider
import androidx.work.CoroutineWorker
import androidx.work.ExistingPeriodicWorkPolicy
import androidx.work.PeriodicWorkRequestBuilder
import androidx.work.WorkManager
import androidx.work.WorkerParameters
import com.gudangku.admin.data.local.AppDatabase
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.io.File
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.concurrent.TimeUnit

/**
 * Backup database lokal: salinan otomatis tiap minggu (8 terakhir disimpan) + backup manual yang bisa dibagikan
 * (WA / Google Drive). Data juga tersinkron di Firestore; backup ini cadangan kalau cloud bermasalah.
 */
object BackupData {
    private const val SIMPAN = 8

    fun folder(context: Context): File = File(context.getExternalFilesDir(null), "Backup").apply { mkdirs() }

    fun terakhir(context: Context): File? = folder(context).listFiles()?.maxByOrNull { it.name }

    suspend fun buat(context: Context): File = withContext(Dispatchers.IO) {
        val db = AppDatabase.getDatabase(context)
        // Pindahkan isi WAL ke file utama supaya salinan lengkap
        db.openHelper.writableDatabase.query("PRAGMA wal_checkpoint(FULL)").use { it.moveToFirst() }
        val sumber = context.getDatabasePath(db.openHelper.databaseName ?: "indopack_gudang.db")
        val tujuan = File(folder(context), "gudangku-${SimpleDateFormat("yyyyMMdd-HHmm", Locale.US).format(Date())}.db")
        sumber.copyTo(tujuan, overwrite = true)
        folder(context).listFiles()?.sortedByDescending { it.name }?.drop(SIMPAN)?.forEach { it.delete() }
        tujuan
    }

    /** Intent share untuk file backup (simpan ke Drive / kirim WA). */
    fun intentBagikan(context: Context, file: File): Intent {
        val uri = FileProvider.getUriForFile(context, "${context.packageName}.provider", file)
        return Intent.createChooser(
            Intent(Intent.ACTION_SEND).apply {
                type = "application/octet-stream"
                putExtra(Intent.EXTRA_STREAM, uri)
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            },
            "Simpan backup GudangKu"
        )
    }

    fun jadwalkan(context: Context) {
        WorkManager.getInstance(context).enqueueUniquePeriodicWork(
            "backup_mingguan",
            ExistingPeriodicWorkPolicy.KEEP,
            PeriodicWorkRequestBuilder<Pekerja>(7, TimeUnit.DAYS).build()
        )
    }

    class Pekerja(context: Context, params: WorkerParameters) : CoroutineWorker(context, params) {
        override suspend fun doWork(): Result = try {
            buat(applicationContext)
            Result.success()
        } catch (e: Exception) {
            Result.retry()
        }
    }
}
