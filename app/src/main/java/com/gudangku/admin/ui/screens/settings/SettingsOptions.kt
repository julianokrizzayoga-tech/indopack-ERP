package com.gudangku.admin.ui.screens.settings

import android.content.Context
import org.json.JSONArray

/**
 * Penyimpanan konfigurasi pilihan Cetakan dan Warna.
 *
 * Sengaja menggunakan SharedPreferences agar:
 * - tidak perlu migration Room
 * - tidak mengubah entity/database yang sudah berjalan
 * - aman dipakai langsung dari SettingsScreen dan CreateInvoiceScreen
 *
 * Data invoice lama TIDAK diubah.
 * Yang diatur hanya pilihan yang tersedia untuk invoice baru.
 *
 * CATATAN: file ini murni layer data/logic (SharedPreferences + JSON),
 * tidak ada kode UI di dalamnya, sehingga TIDAK ADA perubahan terkait
 * design system "Industrial Warehouse Precision" (DESIGN.md). Disertakan
 * apa adanya agar SettingsScreen.kt tetap dapat dikompilasi bersama.
 */
object SettingsOptions {

    private const val PREF_NAME = "gudangku_settings_options"

    private const val KEY_PRINT_OPTIONS = "print_options"
    private const val KEY_COLOR_OPTIONS = "color_options"

    data class PrintOption(
        val id: String,
        val nama: String,
        val description: String,
        val isActive: Boolean = true,
        val urutan: Int = 0
    )

    data class ColorOption(
        val id: String,
        val nama: String,
        val hexColor: String,
        val description: String,
        val isActive: Boolean = true,
        val urutan: Int = 0
    )

    // ============================================================
    // DEFAULT PRINT
    // ============================================================

    private val defaultPrintOptions = listOf(
        PrintOption(
            id = "polos",
            nama = "Polos",
            description = "Tanpa cetak / Cup bening original",
            isActive = true,
            urutan = 0
        ),
        PrintOption(
            id = "sablon_1_sisi",
            nama = "Sablon 1 Sisi",
            description = "Cetak logo/desain sisi depan",
            isActive = true,
            urutan = 1
        ),
        PrintOption(
            id = "sablon_2_sisi",
            nama = "Sablon 2 Sisi",
            description = "Cetak logo depan & belakang / keliling",
            isActive = true,
            urutan = 2
        ),
        PrintOption(
            id = "full_roll",
            nama = "Full Roll",
            description = "Cetak full wrap 360 derajat mesin rotary",
            isActive = true,
            urutan = 3
        )
    )

    // ============================================================
    // DEFAULT COLOR
    // ============================================================

    private val defaultColorOptions = listOf(
        ColorOption(
            id = "hitam",
            nama = "Hitam",
            hexColor = "#111827",
            description = "Standar Ink • Hex #111827",
            isActive = true,
            urutan = 0
        ),
        ColorOption(
            id = "putih",
            nama = "Putih",
            hexColor = "#FFFFFF",
            description = "Solid White Opaque • Hex #FFFFFF",
            isActive = true,
            urutan = 1
        ),
        ColorOption(
            id = "merah",
            nama = "Merah",
            hexColor = "#DC2626",
            description = "Pantone 186C Red • Hex #DC2626",
            isActive = true,
            urutan = 2
        ),
        ColorOption(
            id = "emas",
            nama = "Emas",
            hexColor = "#D97706",
            description = "Metallic Gold Special • Hex #D97706",
            isActive = true,
            urutan = 3
        ),
        ColorOption(
            id = "coklat",
            nama = "Coklat",
            hexColor = "#78350F",
            description = "Coffee Tone Brown • Hex #78350F",
            isActive = true,
            urutan = 4
        ),
        ColorOption(
            id = "hijau",
            nama = "Hijau",
            hexColor = "#15803D",
            description = "Matcha / Leaf Green • Hex #15803D",
            isActive = true,
            urutan = 5
        )
    )

    // ============================================================
    // PREFS
    // ============================================================

    private fun prefs(context: Context) =
        context.applicationContext.getSharedPreferences(
            PREF_NAME,
            Context.MODE_PRIVATE
        )

    // ============================================================
    // PRINT OPTIONS
    // ============================================================

    fun getPrintOptions(context: Context): List<PrintOption> {
        val json = prefs(context).getString(KEY_PRINT_OPTIONS, null)

        if (json.isNullOrBlank()) {
            return defaultPrintOptions
        }

        return try {
            val array = JSONArray(json)

            buildList {
                for (i in 0 until array.length()) {
                    val obj = array.getJSONObject(i)

                    add(
                        PrintOption(
                            id = obj.optString("id"),
                            nama = obj.optString("nama"),
                            description = obj.optString("description"),
                            isActive = obj.optBoolean("isActive", true),
                            urutan = obj.optInt("urutan", i)
                        )
                    )
                }
            }.sortedBy { it.urutan }
        } catch (e: Exception) {
            defaultPrintOptions
        }
    }

    fun getActivePrintOptions(context: Context): List<PrintOption> {
        return getPrintOptions(context)
            .filter { it.isActive }
            .sortedBy { it.urutan }
    }

    fun savePrintOptions(
        context: Context,
        options: List<PrintOption>
    ) {
        val array = JSONArray()

        options.forEachIndexed { index, option ->

            val obj = org.json.JSONObject().apply {
                put("id", option.id)
                put("nama", option.nama)
                put("description", option.description)
                put("isActive", option.isActive)
                put("urutan", index)
            }

            array.put(obj)
        }

        prefs(context)
            .edit()
            .putString(KEY_PRINT_OPTIONS, array.toString())
            .apply()
    }

    fun setPrintActive(
        context: Context,
        id: String,
        active: Boolean
    ) {
        val updated = getPrintOptions(context).map {
            if (it.id == id) {
                it.copy(isActive = active)
            } else {
                it
            }
        }

        savePrintOptions(context, updated)
    }

    fun addPrintOption(
        context: Context,
        nama: String,
        description: String
    ) {
        val current = getPrintOptions(context).toMutableList()

        val id = "custom_print_${System.currentTimeMillis()}"

        current.add(
            PrintOption(
                id = id,
                nama = nama.trim(),
                description = description.trim()
                    .ifEmpty { "Pilihan cetakan custom" },
                isActive = true,
                urutan = current.size
            )
        )

        savePrintOptions(context, current)
    }

    fun deletePrintOption(
        context: Context,
        id: String
    ) {
        val current = getPrintOptions(context)

        val updated = current.filterNot {
            it.id == id
        }

        savePrintOptions(context, updated)
    }

    // ============================================================
    // COLOR OPTIONS
    // ============================================================

    fun getColorOptions(context: Context): List<ColorOption> {
        val json = prefs(context).getString(KEY_COLOR_OPTIONS, null)

        if (json.isNullOrBlank()) {
            return defaultColorOptions
        }

        return try {
            val array = JSONArray(json)

            buildList {
                for (i in 0 until array.length()) {

                    val obj = array.getJSONObject(i)

                    add(
                        ColorOption(
                            id = obj.optString("id"),
                            nama = obj.optString("nama"),
                            hexColor = obj.optString(
                                "hexColor",
                                "#9CA3AF"
                            ),
                            description = obj.optString("description"),
                            isActive = obj.optBoolean(
                                "isActive",
                                true
                            ),
                            urutan = obj.optInt(
                                "urutan",
                                i
                            )
                        )
                    )
                }
            }.sortedBy { it.urutan }

        } catch (e: Exception) {
            defaultColorOptions
        }
    }

    fun getActiveColorOptions(context: Context): List<ColorOption> {
        return getColorOptions(context)
            .filter { it.isActive }
            .sortedBy { it.urutan }
    }

    fun saveColorOptions(
        context: Context,
        options: List<ColorOption>
    ) {
        val array = JSONArray()

        options.forEachIndexed { index, option ->

            val obj = org.json.JSONObject().apply {
                put("id", option.id)
                put("nama", option.nama)
                put("hexColor", option.hexColor)
                put("description", option.description)
                put("isActive", option.isActive)
                put("urutan", index)
            }

            array.put(obj)
        }

        prefs(context)
            .edit()
            .putString(KEY_COLOR_OPTIONS, array.toString())
            .apply()
    }

    fun setColorActive(
        context: Context,
        id: String,
        active: Boolean
    ) {
        val updated = getColorOptions(context).map {

            if (it.id == id) {
                it.copy(isActive = active)
            } else {
                it
            }
        }

        saveColorOptions(context, updated)
    }

    fun addColorOption(
        context: Context,
        nama: String,
        hexColor: String,
        description: String
    ) {
        val current = getColorOptions(context).toMutableList()

        val id = "custom_color_${System.currentTimeMillis()}"

        current.add(
            ColorOption(
                id = id,
                nama = nama.trim(),
                hexColor = hexColor.trim()
                    .ifEmpty { "#9CA3AF" },
                description = description.trim()
                    .ifEmpty { "Warna sablon custom" },
                isActive = true,
                urutan = current.size
            )
        )

        saveColorOptions(context, current)
    }

    fun deleteColorOption(
        context: Context,
        id: String
    ) {
        val current = getColorOptions(context)

        val updated = current.filterNot {
            it.id == id
        }

        saveColorOptions(context, updated)
    }

    // ============================================================
    // RESET
    // ============================================================

    fun resetToDefault(context: Context) {
        savePrintOptions(
            context,
            defaultPrintOptions
        )

        saveColorOptions(
            context,
            defaultColorOptions
        )
    }
}