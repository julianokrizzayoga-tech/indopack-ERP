package com.gudangku.admin.utils

import android.util.Log
import androidx.room.InvalidationTracker
import com.gudangku.admin.auth.FirebaseAuthManager
import com.gudangku.admin.data.local.AppDatabase
import com.gudangku.admin.data.repository.IndopackRepository
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

/**
 * Jurnal otomatis, tanpa saklar. Yang membuat jurnal hanya HP Owner yang punya riwayat mutasi stok, yaitu HP yang
 * menjalankan ERP (mutasi stok & batch FIFO hanya ada di HP itu). HP lain cukup menerima jurnal hasil sinkron.
 */
object PencatatJurnal {
    private val sinyal = Channel<Unit>(Channel.CONFLATED)

    // shortcut: HP Owner kedua yang pernah mencatat mutasi stok ikut membuat jurnal; pakai penanda HP utama kalau itu terjadi
    private suspend fun bolehPosting(db: AppDatabase): Boolean =
        FirebaseAuthManager.isOwner() && db.jurnalDao().adaMutasiStok()

    /** Posting ulang setiap ada perubahan di tabel sumber (dikumpulkan beberapa detik supaya tidak berulang-ulang). */
    fun mulai(db: AppDatabase, repository: IndopackRepository, scope: CoroutineScope) {
        db.invalidationTracker.addObserver(object : InvalidationTracker.Observer(
            arrayOf("invoices", "invoice_items", "cashflow_transactions", "hutang_piutang", "stock_movements", "surat_jalan")
        ) {
            override fun onInvalidated(tables: Set<String>) {
                sinyal.trySend(Unit)
            }
        })
        sinyal.trySend(Unit)
        scope.launch {
            for (s in sinyal) {
                delay(3_000)
                try {
                    if (bolehPosting(db)) {
                        repository.keluarkanStokTerkirim() // stok & FIFO pesanan yang surat jalannya sudah berangkat
                        repository.postingJurnal()
                    }
                } catch (e: Exception) {
                    Log.e("PencatatJurnal", "Posting jurnal gagal: ${e.message}")
                }
            }
        }
    }
}
