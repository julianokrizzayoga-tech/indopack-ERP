package com.gudangku.admin.utils

import android.content.Context
import androidx.work.CoroutineWorker
import androidx.work.ExistingPeriodicWorkPolicy
import androidx.work.PeriodicWorkRequestBuilder
import androidx.work.WorkManager
import androidx.work.WorkerParameters
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.io.File
import java.util.concurrent.TimeUnit

/**
 * Backup otomatis mingguan memakai format ZIP [BackupHelper] (bisa dipulihkan lewat tombol Restore di Pengaturan).
 * Disimpan di folder aplikasi (bukan cache) dan 8 salinan terakhir dipertahankan.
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
