package com.gudangku.admin

import android.app.Application
import com.gudangku.admin.data.local.AppDatabase
import com.gudangku.admin.data.repository.IndopackRepository
import kotlinx.coroutines.launch

class GudangKuApp : Application() {
    val database: AppDatabase by lazy { AppDatabase.getDatabase(this) }
    val repository: IndopackRepository by lazy { IndopackRepository(database) }

    companion object {
        lateinit var instance: GudangKuApp
            private set
    }

    override fun onCreate() {
        super.onCreate()
        instance = this
        com.gudangku.admin.utils.IndopackAlertWorker.setupPeriodicWork(this)
        com.gudangku.admin.utils.BackupData.jadwalkan(this)
        
        // Preload modul Barcode Scanner Play Services agar siap dipakai seketika
        try {
            val moduleInstallClient = com.google.android.gms.common.moduleinstall.ModuleInstall.getClient(this)
            val scanner = com.google.mlkit.vision.codescanner.GmsBarcodeScanning.getClient(this)
            moduleInstallClient.areModulesAvailable(scanner)
                .addOnSuccessListener { response ->
                    if (!response.areModulesAvailable()) {
                        moduleInstallClient.installModules(
                            com.google.android.gms.common.moduleinstall.ModuleInstallRequest.newBuilder()
                                .addApi(scanner)
                                .build()
                        )
                    }
                }
        } catch (_: Exception) { }
        try {
            val appScope = kotlinx.coroutines.CoroutineScope(kotlinx.coroutines.Dispatchers.IO + kotlinx.coroutines.SupervisorJob())
            com.gudangku.admin.sync.FirestoreSyncManager.startRealtimeSync(
                database = database,
                scope = appScope
            )
            com.gudangku.admin.utils.PaymentMethodStore.startSync(this)
            appScope.launch {
                com.gudangku.admin.sync.FirestoreSyncManager.purgeKnownDummyDataIfPresent(database)
                // Tarik seluruh data terbaru dari Cloud agar perangkat langsung sinkron
                com.gudangku.admin.sync.FirestoreSyncManager.pullAllDataFromCloud(database)
                // Harga beli stok yang dulu tertimpa total Resep HPP dikembalikan ke modal cup (sekali, HP Owner)
                if (com.gudangku.admin.auth.FirebaseAuthManager.isOwner()) runCatching {
                    repository.perbaikiModalTercampur()
                    // Sekali per instalasi: resep standar lama di HP ini naik ke cloud (setelahnya ikut sinkron biasa)
                    val prefs = getSharedPreferences("migrasi", MODE_PRIVATE)
                    if (!prefs.getBoolean("resep_standar_diunggah", false)) {
                        repository.unggahResepStandar()
                        prefs.edit().putBoolean("resep_standar_diunggah", true).apply()
                    }
                }
                // Posting jurnal baru dimulai setelah data cloud ditarik, supaya tidak dianggap sumber hilang
                com.gudangku.admin.utils.PencatatJurnal.mulai(database, repository, appScope)
            }
        } catch (e: Exception) {
            android.util.Log.e("GudangKuApp", "Gagal inisialisasi Firestore sync: ${e.message}")
        }
    }
}
