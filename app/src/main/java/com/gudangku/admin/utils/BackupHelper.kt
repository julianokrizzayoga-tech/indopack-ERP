package com.gudangku.admin.utils

import android.content.Context
import android.content.Intent
import android.net.Uri
import com.gudangku.admin.GudangKuApp
import java.io.File
import java.io.FileInputStream
import java.io.FileOutputStream
import java.io.InputStream
import java.io.OutputStream
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.zip.ZipEntry
import java.util.zip.ZipInputStream
import java.util.zip.ZipOutputStream

object BackupHelper {

    private const val PREFS_NAME = "indopack_backup_prefs"
    private const val KEY_LAST_BACKUP = "last_backup_timestamp"

    // Daftar 5 subfolder foto internal yang dicadangkan & dipulihkan
    val MEDIA_FOLDERS = listOf("receipts", "payments", "surat_jalan", "cashflow", "transfers")

    fun getLastBackupTimestamp(context: Context): String? {
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        return prefs.getString(KEY_LAST_BACKUP, null)
    }

    fun setLastBackupTimestamp(context: Context, timestamp: String) {
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        prefs.edit().putString(KEY_LAST_BACKUP, timestamp).apply()
    }

    /**
     * Membuat file backup ZIP dari database Room dan 5 folder media internal.
     */
    fun createBackupZip(context: Context): File {
        // 1. Force WAL checkpoint agar seluruh mutasi SQLite masuk ke database utama
        try {
            val app = context.applicationContext as? GudangKuApp
            app?.database?.openHelper?.writableDatabase?.query("PRAGMA wal_checkpoint(FULL)")?.close()
        } catch (_: Exception) {}

        val dbFile = context.getDatabasePath("indopack_gudang.db")
        val walFile = File(dbFile.parentFile, "indopack_gudang.db-wal")
        val shmFile = File(dbFile.parentFile, "indopack_gudang.db-shm")

        val timeStamp = SimpleDateFormat("yyyyMMdd_HHmmss", Locale.getDefault()).format(Date())
        val backupDir = File(context.cacheDir, "backups").apply { mkdirs() }
        val zipFile = File(backupDir, "backup_indopack_$timeStamp.zip")

        FileOutputStream(zipFile).use { fos ->
            writeBackupToStream(fos, context.filesDir, dbFile, walFile, shmFile)
        }

        val displayTime = SimpleDateFormat("dd/MM/yyyy HH:mm", Locale.getDefault()).format(Date())
        setLastBackupTimestamp(context, displayTime)

        return zipFile
    }

    /**
     * Inti proses penulisan ZIP backup (stream-based untuk memudahkan unit test JVM).
     */
    fun writeBackupToStream(
        outStream: OutputStream,
        filesDir: File,
        dbFile: File,
        walFile: File,
        shmFile: File
    ) {
        ZipOutputStream(outStream).use { zos ->
            // Simpan file database Room
            listOf(dbFile, walFile, shmFile).forEach { file ->
                if (file.exists() && file.length() > 0) {
                    zos.putNextEntry(ZipEntry(file.name))
                    FileInputStream(file).use { fis -> fis.copyTo(zos) }
                    zos.closeEntry()
                }
            }

            // Simpan foto dari 5 subfolder media (bila foldernya ada)
            MEDIA_FOLDERS.forEach { folderName ->
                val dir = File(filesDir, folderName)
                if (dir.exists() && dir.isDirectory) {
                    dir.listFiles()?.forEach { photo ->
                        if (photo.isFile && photo.length() > 0) {
                            zos.putNextEntry(ZipEntry("$folderName/${photo.name}"))
                            FileInputStream(photo).use { fis -> fis.copyTo(zos) }
                            zos.closeEntry()
                        }
                    }
                }
            }
        }
    }

    /**
     * Memvalidasi file ZIP cadangan terhadap Zip Slip dan integritas database.
     */
    fun validateBackupZip(context: Context, zipUri: Uri): Boolean {
        return try {
            context.contentResolver.openInputStream(zipUri)?.use { inputStream ->
                validateBackupStream(inputStream)
            } ?: false
        } catch (_: Exception) {
            false
        }
    }

    fun validateBackupStream(inputStream: InputStream): Boolean {
        var hasDb = false
        ZipInputStream(inputStream).use { zis ->
            var entry = zis.nextEntry
            while (entry != null) {
                // Tolak jika terindikasi Zip Slip atau format anomali
                if (entry.name.contains("..") || entry.name.startsWith("/") || entry.name.startsWith("\\")) {
                    return false
                }
                if (entry.name == "indopack_gudang.db" || entry.name.endsWith("/indopack_gudang.db")) {
                    hasDb = true
                }
                zis.closeEntry()
                entry = zis.nextEntry
            }
        }
        return hasDb
    }

    /**
     * Memulihkan data dari file ZIP cadangan.
     */
    fun restoreBackupZip(context: Context, zipUri: Uri): Boolean {
        val dbFile = context.getDatabasePath("indopack_gudang.db")
        val dbDir = dbFile.parentFile ?: return false

        // 1. Tutup koneksi Room database
        try {
            val app = context.applicationContext as? GudangKuApp
            app?.database?.close()
        } catch (_: Exception) {}

        // 2. Bersihkan WAL & SHM lama
        val walFile = File(dbDir, "indopack_gudang.db-wal")
        val shmFile = File(dbDir, "indopack_gudang.db-shm")
        if (walFile.exists()) walFile.delete()
        if (shmFile.exists()) shmFile.delete()

        val restoredDb = try {
            context.contentResolver.openInputStream(zipUri)?.use { inputStream ->
                restoreFromStream(inputStream, context.filesDir, dbDir, dbFile, walFile, shmFile)
            } ?: false
        } catch (e: Exception) {
            e.printStackTrace()
            false
        }

        if (restoredDb) {
            val displayTime = SimpleDateFormat("dd/MM/yyyy HH:mm", Locale.getDefault()).format(Date())
            setLastBackupTimestamp(context, "Dipulihkan: $displayTime")
        }
        return restoredDb
    }

    /**
     * Inti proses ekstraksi ZIP restore dengan proteksi canonicalPath Zip Slip
     * dan backward compatibility terhadap ZIP lama.
     */
    fun restoreFromStream(
        inStream: InputStream,
        filesDir: File,
        dbDir: File,
        dbFile: File,
        walFile: File,
        shmFile: File
    ): Boolean {
        // Buat folder-folder media target
        MEDIA_FOLDERS.forEach { folderName ->
            File(filesDir, folderName).mkdirs()
        }
        dbDir.mkdirs()

        val canonicalFilesDir = filesDir.canonicalPath
        val canonicalDbDir = dbDir.canonicalPath

        var restoredDb = false

        ZipInputStream(inStream).use { zis ->
            var entry = zis.nextEntry
            while (entry != null) {
                val name = entry.name

                // Proteksi awal Zip Slip: tolak jika ada .. atau slash depan
                if (name.contains("..") || name.startsWith("/") || name.startsWith("\\")) {
                    zis.closeEntry()
                    entry = zis.nextEntry
                    continue
                }

                // Cek folder media (mendukung receipts/ lama dan 5 folder baru)
                val matchedFolder = MEDIA_FOLDERS.find { name.startsWith("$it/") }
                if (matchedFolder != null) {
                    val relativePhotoName = name.removePrefix("$matchedFolder/")
                    if (relativePhotoName.isNotBlank()) {
                        val targetDir = File(filesDir, matchedFolder)
                        val targetPhoto = File(targetDir, relativePhotoName)

                        // Proteksi canonicalPath: target file HARUS berada di dalam folder targetDir
                        val canonicalTarget = targetPhoto.canonicalPath
                        val canonicalDir = targetDir.canonicalPath
                        if (canonicalTarget.startsWith(canonicalDir + File.separator) || canonicalTarget == canonicalDir) {
                            targetPhoto.parentFile?.mkdirs()
                            FileOutputStream(targetPhoto).use { fos -> zis.copyTo(fos) }
                        }
                    }
                } else if (name == "indopack_gudang.db" || name.endsWith("/indopack_gudang.db")) {
                    val canonicalTarget = dbFile.canonicalPath
                    if (canonicalTarget.startsWith(canonicalDbDir + File.separator) || canonicalTarget.startsWith(canonicalDbDir)) {
                        FileOutputStream(dbFile).use { fos -> zis.copyTo(fos) }
                        restoredDb = true
                    }
                } else if (name == "indopack_gudang.db-wal") {
                    val canonicalTarget = walFile.canonicalPath
                    if (canonicalTarget.startsWith(canonicalDbDir + File.separator) || canonicalTarget.startsWith(canonicalDbDir)) {
                        FileOutputStream(walFile).use { fos -> zis.copyTo(fos) }
                    }
                } else if (name == "indopack_gudang.db-shm") {
                    val canonicalTarget = shmFile.canonicalPath
                    if (canonicalTarget.startsWith(canonicalDbDir + File.separator) || canonicalTarget.startsWith(canonicalDbDir)) {
                        FileOutputStream(shmFile).use { fos -> zis.copyTo(fos) }
                    }
                }

                zis.closeEntry()
                entry = zis.nextEntry
            }
        }

        return restoredDb
    }

    fun restartApp(context: Context) {
        val packageManager = context.packageManager
        val intent = packageManager.getLaunchIntentForPackage(context.packageName)
        val componentName = intent?.component
        val restartIntent = Intent.makeRestartActivityTask(componentName)
        context.startActivity(restartIntent)
        Runtime.getRuntime().exit(0)
    }
}
