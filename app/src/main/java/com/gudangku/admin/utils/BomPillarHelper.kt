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

    /** Komponen bahan produksi per pcs (Odoo: baris BoM), misalnya cat 0,25 gram per pcs. */
    data class BahanResep(val kode: String, val perPcs: Double)

    private const val BAHAN_PREFIX = "[BAHAN:"

    /** Teks [catatan] tanpa tag bahan. */
    fun tanpaBahan(catatan: String?): String {
        if (catatan.isNullOrBlank()) return ""
        val a = catatan.indexOf(BAHAN_PREFIX)
        if (a == -1) return catatan
        val b = catatan.indexOf("]$TAG_SUFFIX", a).let { if (it == -1) catatan.length else it + 2 }
        return (catatan.substring(0, a) + catatan.substring(b)).trim()
    }

    fun parseBahan(catatan: String?): List<BahanResep> {
        if (catatan.isNullOrBlank()) return emptyList()
        val a = catatan.indexOf(BAHAN_PREFIX)
        if (a == -1) return emptyList()
        val b = catatan.indexOf("]$TAG_SUFFIX", a).takeIf { it != -1 } ?: return emptyList()
        return try {
            val arr = JSONArray(catatan.substring(a + BAHAN_PREFIX.length, b + 1))
            (0 until arr.length()).map { arr.getJSONObject(it) }
                .map { BahanResep(it.optString("kode"), it.optDouble("perPcs", 0.0)) }
                .filter { it.kode.isNotBlank() && it.perPcs > 0.0 }
        } catch (_: Exception) {
            emptyList()
        }
    }

    /** Tulis ulang tag bahan di [catatan] (tag lama diganti). */
    fun encodeBahan(catatan: String, bahan: List<BahanResep>): String {
        val dasar = tanpaBahan(catatan)
        val valid = bahan.filter { it.kode.isNotBlank() && it.perPcs > 0.0 }
        if (valid.isEmpty()) return dasar
        val arr = JSONArray()
        valid.forEach { arr.put(JSONObject().put("kode", it.kode).put("perPcs", it.perPcs)) }
        val tag = "$BAHAN_PREFIX$arr$TAG_SUFFIX"
        return if (dasar.isEmpty()) tag else "$dasar\n$tag"
    }

    fun parseCustomPillars(catatanAsli: String?): Pair<String, List<CustomPillar>> {
        val catatan = tanpaBahan(catatanAsli)
        if (catatan.isBlank()) return Pair("", emptyList())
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
