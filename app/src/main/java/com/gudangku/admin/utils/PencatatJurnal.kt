package com.gudangku.admin.utils

import android.content.Context
import android.util.Log
import androidx.room.InvalidationTracker
import com.gudangku.admin.data.local.AppDatabase
import com.gudangku.admin.data.repository.IndopackRepository
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

/**
 * HP pencatat jurnal: hanya HP yang menjalankan ERP yang membuat jurnal (data FIFO & mutasi stok ada di HP itu).
 * HP lain cukup menerima jurnal hasil sinkron.
 */
object PencatatJurnal {
    private const val PREF = "indopack_jurnal"
    private const val KEY = "hp_pencatat"
    private val sinyal = Channel<Unit>(Channel.CONFLATED)

    fun aktif(context: Context): Boolean =
        context.getSharedPreferences(PREF, Context.MODE_PRIVATE).getBoolean(KEY, false)

    fun setAktif(context: Context, aktif: Boolean) {
        context.getSharedPreferences(PREF, Context.MODE_PRIVATE).edit().putBoolean(KEY, aktif).apply()
        if (aktif) sinyal.trySend(Unit)
    }

    /** Posting ulang setiap ada perubahan di tabel sumber (dikumpulkan beberapa detik supaya tidak berulang-ulang). */
    fun mulai(context: Context, db: AppDatabase, repository: IndopackRepository, scope: CoroutineScope) {
        db.invalidationTracker.addObserver(object : InvalidationTracker.Observer(
            arrayOf("invoices", "invoice_items", "cashflow_transactions", "hutang_piutang", "stock_movements")
        ) {
            override fun onInvalidated(tables: Set<String>) {
                sinyal.trySend(Unit)
            }
        })
        sinyal.trySend(Unit)
        scope.launch {
            for (s in sinyal) {
                delay(3_000)
                if (!aktif(context)) continue
                try {
                    repository.postingJurnal()
                } catch (e: Exception) {
                    Log.e("PencatatJurnal", "Posting jurnal gagal: ${e.message}")
                }
            }
        }
    }
}
