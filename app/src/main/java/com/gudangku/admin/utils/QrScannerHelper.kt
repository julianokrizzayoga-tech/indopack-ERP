package com.gudangku.admin.utils

import android.app.Activity
import android.content.Context
import android.content.ContextWrapper
import android.widget.Toast
import com.google.mlkit.vision.barcode.common.Barcode
import com.google.mlkit.vision.codescanner.GmsBarcodeScannerOptions
import com.google.mlkit.vision.codescanner.GmsBarcodeScanning

object QrScannerHelper {

    private fun Context.findActivity(): Activity? {
        var current = this
        while (current is ContextWrapper) {
            if (current is Activity) return current
            current = current.baseContext
        }
        return null
    }

    /**
     * Membuka Google Play Services Code Scanner UI.
     * Menggunakan scanner bawaan Google Play Services:
     * - Tanpa perlu izin manual CAMERA (di-handle oleh Google Play Services).
     * - Mendukung auto-zoom, senter (flash), dan getaran haptic saat scan berhasil.
     * - Mendukung QR Code dan Barcode standar (Code 128, Code 39, EAN).
     */
    fun scanBarcode(
        context: Context,
        onScanned: (String) -> Unit,
        onError: (String) -> Unit = { msg ->
            Toast.makeText(context, msg, Toast.LENGTH_SHORT).show()
        }
    ) {
        try {
            val options = GmsBarcodeScannerOptions.Builder()
                .setBarcodeFormats(Barcode.FORMAT_ALL_FORMATS)
                .enableAutoZoom()
                .build()

            val activity = context.findActivity() ?: run {
                onError("Gagal membuka kamera: Tampilan belum siap. Silakan ketik kode manual.")
                return
            }
            val scanner = GmsBarcodeScanning.getClient(activity, options)

            // Cek ketersediaan modul di awal agar tidak error 16
            val moduleInstallClient = com.google.android.gms.common.moduleinstall.ModuleInstall.getClient(activity)
            moduleInstallClient.areModulesAvailable(scanner)
                .addOnSuccessListener { resp ->
                    if (!resp.areModulesAvailable()) {
                        moduleInstallClient.installModules(
                            com.google.android.gms.common.moduleinstall.ModuleInstallRequest.newBuilder()
                                .addApi(scanner)
                                .build()
                        )
                    }
                }

            scanner.startScan()
                .addOnSuccessListener { barcode ->
                    val rawValue = barcode.rawValue ?: barcode.displayValue
                    if (!rawValue.isNullOrBlank()) {
                        // Bersihkan spasi, enter, line break dan karakter non-print
                        val sanitized = rawValue.replace("\r", "").replace("\n", "").trim()
                        if (sanitized.isNotEmpty()) {
                            onScanned(sanitized)
                        }
                    }
                }
                .addOnCanceledListener {
                    // Pengguna membatalkan scanner secara sadar
                }
                .addOnFailureListener { e ->
                    val errorMsg = e.localizedMessage ?: "Gagal memindai kode"
                    try {
                        com.google.android.gms.common.moduleinstall.ModuleInstall.getClient(activity)
                            .installModules(
                                com.google.android.gms.common.moduleinstall.ModuleInstallRequest.newBuilder()
                                    .addApi(scanner)
                                    .build()
                            )
                    } catch (_: Exception) { }

                    if (errorMsg.contains("waiting", ignoreCase = true) ||
                        errorMsg.contains("download", ignoreCase = true) ||
                        errorMsg.contains("module", ignoreCase = true) ||
                        errorMsg.contains("unavailable", ignoreCase = true) ||
                        errorMsg.contains("16", ignoreCase = true)
                    ) {
                        onError("Modul scanner Play Services sedang diunduh di latar belakang. Silakan klik sekali lagi dalam beberapa detik.")
                    } else {
                        onError("Scanner: $errorMsg. Anda juga bisa ketik kode secara manual.")
                    }
                }
        } catch (e: Exception) {
            onError("Scanner kamera tidak dapat dibuka: ${e.localizedMessage}")
        }
    }

    /**
     * Memindai barcode/QR dari gambar bitmap/URI secara offline murni dengan ML Kit
     */
    fun scanBarcodeFromImage(
        context: Context,
        imageUri: android.net.Uri,
        onScanned: (String) -> Unit,
        onError: (String) -> Unit
    ) {
        try {
            val inputImage = com.google.mlkit.vision.common.InputImage.fromFilePath(context, imageUri)
            val scanner = com.google.mlkit.vision.barcode.BarcodeScanning.getClient()
            scanner.process(inputImage)
                .addOnSuccessListener { barcodes ->
                    val found = barcodes.firstOrNull { !it.rawValue.isNullOrBlank() }
                    if (found != null) {
                        val code = found.rawValue ?: found.displayValue ?: ""
                        onScanned(code.trim())
                    } else {
                        onError("Tidak ada barcode/QR yang terbaca dari foto ini")
                    }
                }
                .addOnFailureListener { e ->
                    onError("Gagal membaca barcode: ${e.localizedMessage}")
                }
        } catch (e: Exception) {
            onError("Gagal membuka gambar: ${e.localizedMessage}")
        }
    }
}
