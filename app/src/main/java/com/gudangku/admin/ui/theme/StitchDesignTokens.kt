package com.gudangku.admin.ui.theme

import android.content.Context
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import org.json.JSONArray
import org.json.JSONObject

/**
 * ============================================================
 * TOKEN TAMBAHAN — "Industrial Warehouse Precision" (DESIGN.md)
 * ============================================================
 *
 * File ini SENGAJA tidak berisi definisi warna apapun, karena
 * semua warna yang dibutuhkan (ApexRed, StitchTertiary, CardDark,
 * BorderLight, dst) sudah ada di Color.kt project Anda.
 * Mendefinisikan ulang di sini akan menyebabkan error
 * "redeclaration" saat build.
 *
 * File ini hanya menambahkan dua hal yang BELUM ada di project
 * Anda tapi diminta oleh DESIGN.md:
 *   1. Font family IBM Plex Sans & JetBrains Mono
 *   2. Token radius (14/8/6dp) & elevation (0dp) yang dipakai
 *      SettingsScreen.kt agar sesuai spesifikasi Shapes & Elevation
 *      di DESIGN.md
 *
 * CATATAN FONT (STATUS: pakai font sistem sementara):
 * Versi ini SENGAJA belum memanggil R.font.* supaya project bisa
 * compile walau file .ttf belum ditambahkan ke res/font/.
 *
 * Kalau nanti sudah menambahkan file berikut ke res/font/:
 *   ibm_plex_sans_regular.ttf, ibm_plex_sans_medium.ttf,
 *   ibm_plex_sans_semibold.ttf, ibm_plex_sans_bold.ttf,
 *   jetbrains_mono_medium.ttf, jetbrains_mono_semibold.ttf,
 *   jetbrains_mono_bold.ttf
 * ganti isi IBMPlexSans/JetBrainsMono di bawah ini jadi:
 *
 *   import androidx.compose.ui.text.font.Font
 *   import com.gudangku.admin.R
 *
 *   val IBMPlexSans = FontFamily(
 *       Font(R.font.ibm_plex_sans_regular, FontWeight.Normal),
 *       Font(R.font.ibm_plex_sans_medium, FontWeight.Medium),
 *       Font(R.font.ibm_plex_sans_semibold, FontWeight.SemiBold),
 *       Font(R.font.ibm_plex_sans_bold, FontWeight.Bold)
 *   )
 *
 *   val JetBrainsMono = FontFamily(
 *       Font(R.font.jetbrains_mono_medium, FontWeight.Medium),
 *       Font(R.font.jetbrains_mono_semibold, FontWeight.SemiBold),
 *       Font(R.font.jetbrains_mono_bold, FontWeight.Bold)
 *   )
 */

// =====================================================
// FONT FAMILIES — fallback sistem (aman, tanpa R.font.*)
// =====================================================

val IBMPlexSans = FontFamily.Default
val JetBrainsMono = FontFamily.Default

// =====================================================
// MOTION — Anti-Slop Performance (Taste Skill & Vercel Guideline)
// Maksimal 220ms, tanpa bouncy spring berlebih untuk efisiensi gudang
// =====================================================

object StitchMotion {
    const val DURATION_FAST_MS = 180
    const val DURATION_NORMAL_MS = 220
    val EasingFast = androidx.compose.animation.core.FastOutSlowInEasing
}

// =====================================================
// SHAPES — Cockpit Density Level 7
// =====================================================

object StitchRadius {
    val card = 12.dp        // Standard Cards & Data Modules (Tightened for cockpit density)
    val button = 8.dp       // Buttons & Input Fields
    val chipLg = 6.dp       // SKU / Status Chips (atas)
    val chipSm = 4.dp       // SKU / Status Chips (bawah)
    val checkbox = 4.dp
    val fab = 9999.dp       // circular
}

// =====================================================
// ELEVATION — DESIGN.md melarang shadow lembut/dekoratif.
// Dipakai eksplisit di CardDefaults.cardElevation(...) agar
// Material3 tidak menambahkan shadow default-nya sendiri.
// =====================================================

object StitchElevation {
    val level0 = 0.dp
    val level1 = 0.dp
}

// =====================================================
// TEXT STYLES — body pakai IBM Plex Sans,
// data/serial/numerik pakai JetBrains Mono.
// Ini terpisah dari MaterialTheme.typography (Typography.kt)
// Anda — dipakai langsung via style = StitchType.xxx di
// composable tertentu yang butuh mono untuk data.
// =====================================================

object StitchType {
    val headlineLg = TextStyle(fontFamily = IBMPlexSans, fontWeight = FontWeight.Bold, fontSize = 32.sp, lineHeight = 40.sp)
    val headlineLgMobile = TextStyle(fontFamily = IBMPlexSans, fontWeight = FontWeight.Bold, fontSize = 24.sp, lineHeight = 32.sp)
    val headlineMd = TextStyle(fontFamily = IBMPlexSans, fontWeight = FontWeight.SemiBold, fontSize = 22.sp, lineHeight = 28.sp)
    val headlineSm = TextStyle(fontFamily = IBMPlexSans, fontWeight = FontWeight.SemiBold, fontSize = 18.sp, lineHeight = 24.sp)

    val bodyLg = TextStyle(fontFamily = IBMPlexSans, fontWeight = FontWeight.Normal, fontSize = 16.sp, lineHeight = 24.sp)
    val bodyMd = TextStyle(fontFamily = IBMPlexSans, fontWeight = FontWeight.Normal, fontSize = 14.sp, lineHeight = 20.sp)
    val bodySm = TextStyle(fontFamily = IBMPlexSans, fontWeight = FontWeight.Normal, fontSize = 12.sp, lineHeight = 16.sp)

    // Mono — SKU, bin, pallet ID, timestamp, jumlah, kode HEX, versi
    val labelLg = TextStyle(fontFamily = JetBrainsMono, fontWeight = FontWeight.SemiBold, fontSize = 14.sp, lineHeight = 18.sp)
    val labelMd = TextStyle(fontFamily = JetBrainsMono, fontWeight = FontWeight.Medium, fontSize = 12.sp, lineHeight = 16.sp)
    val labelSm = TextStyle(fontFamily = JetBrainsMono, fontWeight = FontWeight.Medium, fontSize = 10.sp, lineHeight = 14.sp)

    // Numeric Tabular — Angka Rupiah, invoice totals, dan kalkulasi saldo tanpa jitter alignment
    val numericLg = TextStyle(fontFamily = JetBrainsMono, fontWeight = FontWeight.Bold, fontSize = 20.sp, lineHeight = 26.sp)
    val numericMd = TextStyle(fontFamily = JetBrainsMono, fontWeight = FontWeight.SemiBold, fontSize = 15.sp, lineHeight = 20.sp)
    val numericSm = TextStyle(fontFamily = JetBrainsMono, fontWeight = FontWeight.Medium, fontSize = 13.sp, lineHeight = 18.sp)
}

// =====================================================
// OPSI CETAKAN & WARNA — dipakai oleh CreateInvoiceScreen.kt
// dan diatur lewat SettingsScreen.kt.
//
// Disimpan sebagai JSON di SharedPreferences
// "gudangku_settings_options", key "print_options" & "color_options",
// supaya kedua layar otomatis sinkron.
// =====================================================

data class StitchOption(
    val nama: String,
    val isActive: Boolean = true,
    val hexColor: String = "" // hanya dipakai untuk opsi warna
)

object StitchDesignTokens {

    private const val PREFS_NAME = "gudangku_settings_options"
    private const val KEY_PRINT = "print_options"
    private const val KEY_COLOR = "color_options"

    // Nilai default kalau belum pernah diatur di SettingsScreen (Mesin sablon 1 warna fisik konfirmasi owner)
    private val defaultPrintOptions = listOf(
        StitchOption(nama = "Polos", isActive = true),
        StitchOption(nama = "Sablon 1 Warna", isActive = true),
        StitchOption(nama = "Sablon 2 Warna", isActive = false),
        StitchOption(nama = "Sablon Gold Foil", isActive = true)
    )

    private val defaultColorOptions = listOf(
        StitchOption(nama = "Merah", hexColor = "#B61722", isActive = true),
        StitchOption(nama = "Hitam", hexColor = "#000000", isActive = true),
        StitchOption(nama = "Putih", hexColor = "#FFFFFF", isActive = true),
        StitchOption(nama = "Emas", hexColor = "#D4AF37", isActive = true)
    )

    fun getPrintOptions(context: Context): List<StitchOption> =
        readOptions(context, KEY_PRINT, defaultPrintOptions)

    fun getColorOptions(context: Context): List<StitchOption> =
        readOptions(context, KEY_COLOR, defaultColorOptions)

    fun savePrintOptions(context: Context, options: List<StitchOption>) =
        writeOptions(context, KEY_PRINT, options)

    fun saveColorOptions(context: Context, options: List<StitchOption>) =
        writeOptions(context, KEY_COLOR, options)

    /** Tambah warna sablon dari form invoice; nama yang sudah ada (beda huruf besar/kecil) cukup diaktifkan lagi. */
    fun withColor(options: List<StitchOption>, nama: String, hexColor: String): List<StitchOption> {
        val bersih = nama.trim()
        val ada = options.indexOfFirst { it.nama.equals(bersih, ignoreCase = true) }
        return if (ada >= 0) {
            options.mapIndexed { i, o -> if (i == ada) o.copy(isActive = true) else o }
        } else {
            options + StitchOption(nama = bersih, isActive = true, hexColor = hexColor)
        }
    }

    private fun readOptions(
        context: Context,
        key: String,
        default: List<StitchOption>
    ): List<StitchOption> {

        val prefs = context.applicationContext
            .getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)

        val json = prefs.getString(key, null) ?: return default

        return try {
            val arr = JSONArray(json)
            val list = mutableListOf<StitchOption>()

            for (i in 0 until arr.length()) {
                val obj = arr.getJSONObject(i)
                list.add(
                    StitchOption(
                        nama = obj.optString("nama"),
                        isActive = obj.optBoolean("isActive", true),
                        hexColor = obj.optString("hexColor", "")
                    )
                )
            }

            if (list.isEmpty()) default else list
        } catch (e: Exception) {
            default
        }
    }

    private fun writeOptions(
        context: Context,
        key: String,
        options: List<StitchOption>
    ) {

        val prefs = context.applicationContext
            .getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)

        val arr = JSONArray()

        options.forEach { opt ->
            val obj = JSONObject()
            obj.put("nama", opt.nama)
            obj.put("isActive", opt.isActive)
            obj.put("hexColor", opt.hexColor)
            arr.put(obj)
        }

        prefs.edit().putString(key, arr.toString()).apply()
    }
}