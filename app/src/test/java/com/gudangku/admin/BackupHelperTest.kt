package com.gudangku.admin

import com.gudangku.admin.utils.BackupHelper
import org.junit.Assert.*
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import java.io.ByteArrayInputStream
import java.io.ByteArrayOutputStream
import java.io.File
import java.util.zip.ZipEntry
import java.util.zip.ZipOutputStream

class BackupHelperTest {

    @get:Rule
    val tempFolder = TemporaryFolder()

    @Test
    fun testZipSlipWithDotDotIsRejected() {
        val filesDir = tempFolder.newFolder("filesDir")
        val dbDir = tempFolder.newFolder("dbDir")
        val dbFile = File(dbDir, "indopack_gudang.db")
        val walFile = File(dbDir, "indopack_gudang.db-wal")
        val shmFile = File(dbDir, "indopack_gudang.db-shm")

        // Buat ZIP nakal dengan entry "../evil.txt"
        val baos = ByteArrayOutputStream()
        ZipOutputStream(baos).use { zos ->
            zos.putNextEntry(ZipEntry("indopack_gudang.db"))
            zos.write("database_content".toByteArray())
            zos.closeEntry()

            zos.putNextEntry(ZipEntry("../evil.txt"))
            zos.write("malicious payload".toByteArray())
            zos.closeEntry()
        }

        val zipBytes = baos.toByteArray()

        // 1. Validasi stream harus menolak
        val isValid = BackupHelper.validateBackupStream(ByteArrayInputStream(zipBytes))
        assertFalse("validateBackupStream harus mengembalikan false bila ada entry '..'", isValid)

        // 2. Restore stream harus mengabaikan/menolak entry slip
        val restored = BackupHelper.restoreFromStream(
            ByteArrayInputStream(zipBytes),
            filesDir, dbDir, dbFile, walFile, shmFile
        )

        // File di luar filesDir tidak boleh tercipta
        val evilFile = File(filesDir.parentFile, "evil.txt")
        assertFalse("File jahat di luar target directory tidak boleh dibuat!", evilFile.exists())
    }

    @Test
    fun testEntryStartingWithSlashIsRejected() {
        val filesDir = tempFolder.newFolder("filesDir_slash")
        val dbDir = tempFolder.newFolder("dbDir_slash")
        val dbFile = File(dbDir, "indopack_gudang.db")
        val walFile = File(dbDir, "indopack_gudang.db-wal")
        val shmFile = File(dbDir, "indopack_gudang.db-shm")

        // Buat ZIP dengan entry path absolut "/etc/passwd"
        val baos = ByteArrayOutputStream()
        ZipOutputStream(baos).use { zos ->
            zos.putNextEntry(ZipEntry("indopack_gudang.db"))
            zos.write("database_content".toByteArray())
            zos.closeEntry()

            zos.putNextEntry(ZipEntry("/absolute_file.txt"))
            zos.write("malicious payload".toByteArray())
            zos.closeEntry()
        }

        val zipBytes = baos.toByteArray()

        // 1. Validasi stream harus menolak
        val isValid = BackupHelper.validateBackupStream(ByteArrayInputStream(zipBytes))
        assertFalse("validateBackupStream harus menolak entry berawalan '/'", isValid)

        // 2. Restore stream harus mengabaikan entry absolut
        BackupHelper.restoreFromStream(
            ByteArrayInputStream(zipBytes),
            filesDir, dbDir, dbFile, walFile, shmFile
        )

        val rootFile = File(filesDir.parentFile, "absolute_file.txt")
        assertFalse("Entry dengan slash depan tidak boleh diekstrak!", rootFile.exists())
    }

    @Test
    fun testOldZipWithReceiptsOnlyRestoresSuccessfully() {
        val filesDir = tempFolder.newFolder("filesDir_old")
        val dbDir = tempFolder.newFolder("dbDir_old")
        val dbFile = File(dbDir, "indopack_gudang.db")
        val walFile = File(dbDir, "indopack_gudang.db-wal")
        val shmFile = File(dbDir, "indopack_gudang.db-shm")

        // Buat ZIP format lama (hanya indopack_gudang.db dan receipts/)
        val baos = ByteArrayOutputStream()
        ZipOutputStream(baos).use { zos ->
            zos.putNextEntry(ZipEntry("indopack_gudang.db"))
            zos.write("sqlite_db_content".toByteArray())
            zos.closeEntry()

            zos.putNextEntry(ZipEntry("receipts/struk_lama_1.jpg"))
            zos.write("photo_bytes_dummy".toByteArray())
            zos.closeEntry()
        }

        val zipBytes = baos.toByteArray()

        // Validasi format lama
        val isValid = BackupHelper.validateBackupStream(ByteArrayInputStream(zipBytes))
        assertTrue("Format lama dengan db dan receipts harus valid", isValid)

        // Restore format lama
        val restored = BackupHelper.restoreFromStream(
            ByteArrayInputStream(zipBytes),
            filesDir, dbDir, dbFile, walFile, shmFile
        )
        assertTrue("Proses restore ZIP lama harus berhasil", restored)

        // Verifikasi database dan foto lama pulih
        assertTrue("File database harus dipulihkan", dbFile.exists())
        assertEquals("sqlite_db_content", dbFile.readText())

        val restoredPhoto = File(filesDir, "receipts/struk_lama_1.jpg")
        assertTrue("Foto receipts lama harus dipulihkan", restoredPhoto.exists())
        assertEquals("photo_bytes_dummy", restoredPhoto.readText())
    }

    @Test
    fun testBackupDoesNotFailWhenFoldersMissing() {
        val filesDir = tempFolder.newFolder("filesDir_empty")
        val dbDir = tempFolder.newFolder("dbDir_empty")
        val dbFile = File(dbDir, "indopack_gudang.db").apply { writeText("real_db") }
        val walFile = File(dbDir, "indopack_gudang.db-wal")
        val shmFile = File(dbDir, "indopack_gudang.db-shm")

        // Pastikan tidak ada folder media apapun di filesDir
        // Hanya buat 1 folder (payments), sisanya (receipts, surat_jalan, cashflow, transfers) tidak ada
        val paymentsDir = File(filesDir, "payments").apply { mkdirs() }
        File(paymentsDir, "proof1.jpg").writeText("proof_bytes")

        val baos = ByteArrayOutputStream()
        // Eksekusi penulisan backup tanpa folder lengkap tidak boleh melempar exception
        BackupHelper.writeBackupToStream(baos, filesDir, dbFile, walFile, shmFile)

        val zipBytes = baos.toByteArray()
        assertTrue("File ZIP harus terbuat", zipBytes.isNotEmpty())

        // Cek validasi ZIP hasil backup
        val isValid = BackupHelper.validateBackupStream(ByteArrayInputStream(zipBytes))
        assertTrue("ZIP yang dihasilkan harus valid", isValid)
    }
}
