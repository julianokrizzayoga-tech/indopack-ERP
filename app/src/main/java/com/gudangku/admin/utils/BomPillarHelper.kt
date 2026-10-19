package com.gudangku.admin.utils

import org.json.JSONArray
import org.json.JSONObject

/**
 * Helper untuk mengelola kategori pilar biaya modular kustom pada BOM (Bill of Materials).
 * Memungkinkan penambahan pilar biaya dinamis (misal: Dus Master, Sedotan, Plastik Packing, Upah Tenaga Kerja)
 * dan menyimpannya secara terstruktur tanpa merusak skema database yang sudah ada.
 */
object BomPillarHelper {

    private const val TAG_PREFIX = "[CUSTOM_PILLARS:"
    private const val TAG_SUFFIX = "]"

    data class CustomPillar(
        val name: String,
        val amount: Double
    )

    val PRESET_CATEGORIES = listOf(
        "Dus Master / Karton Box",
        "Sedotan / Straw",
        "Plastik Packing / Seal",
        "Upah Tenaga Kerja / Packing",
        "Biaya Listrik & Mesin",
        "Plat Cetak / Film Desain",
        "Lakban & Strapping Band"
    )

    fun parseCustomPillars(catatan: String?): Pair<String, List<CustomPillar>> {
        if (catatan.isNullOrBlank()) return Pair("", emptyList())
        val startIdx = catatan.indexOf(TAG_PREFIX)
        if (startIdx == -1) return Pair(catatan.trim(), emptyList())
        // Isinya array JSON yang juga ditutup "]", jadi penutup tag adalah "]" setelah "]" milik array
        val endIdx = catatan.indexOf("]$TAG_SUFFIX", startIdx).let { if (it == -1) -1 else it + 1 }
        if (endIdx == -1) return Pair(catatan.trim(), emptyList())

        val rawJson = catatan.substring(startIdx + TAG_PREFIX.length, endIdx)
        val cleanNote = (catatan.substring(0, startIdx) + catatan.substring(endIdx + TAG_SUFFIX.length)).trim()

        val list = mutableListOf<CustomPillar>()
        try {
            val jsonArray = JSONArray(rawJson)
            for (i in 0 until jsonArray.length()) {
                val obj = jsonArray.getJSONObject(i)
                val name = obj.optString("name", "").trim()
                val amount = obj.optDouble("amount", 0.0)
                if (name.isNotEmpty()) {
                    list.add(CustomPillar(name = name, amount = amount))
                }
            }
        } catch (_: Exception) {
            // fallback gracefully
        }
        return Pair(cleanNote, list)
    }

    fun encodeCustomPillars(userNote: String, pillars: List<CustomPillar>): String {
        val cleanNote = userNote.trim()
        val validPillars = pillars.filter { it.name.isNotBlank() }
        if (validPillars.isEmpty()) return cleanNote

        val jsonArray = JSONArray()
        for (p in validPillars) {
            val obj = JSONObject()
            obj.put("name", p.name.trim())
            obj.put("amount", p.amount)
            jsonArray.put(obj)
        }
        val encodedTag = "$TAG_PREFIX${jsonArray}$TAG_SUFFIX"
        return if (cleanNote.isEmpty()) encodedTag else "$cleanNote\n$encodedTag"
    }
}
