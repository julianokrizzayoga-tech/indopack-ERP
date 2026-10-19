package com.gudangku.admin

import com.gudangku.admin.utils.BackupCloud
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertThrows
import org.junit.Test
import javax.crypto.spec.SecretKeySpec

class BackupCloudTest {
    private val kunci = SecretKeySpec(ByteArray(32) { it.toByte() }, "AES")

    @Test
    fun encryptedBackupRoundTripsAndRejectsTampering() {
        val zip = "isi database backup".toByteArray()
        val terkunci = BackupCloud.enkripsi(zip, kunci)
        assertArrayEquals(zip, BackupCloud.dekripsi(terkunci, kunci))

        terkunci[terkunci.size - 1] = (terkunci.last() + 1).toByte() // file diubah di cloud
        assertThrows(Exception::class.java) { BackupCloud.dekripsi(terkunci, kunci) }
    }
}
