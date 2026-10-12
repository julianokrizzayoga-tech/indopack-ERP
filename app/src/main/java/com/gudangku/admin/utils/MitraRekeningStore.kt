package com.gudangku.admin.utils

import android.content.Context
import com.google.firebase.firestore.FirebaseFirestore
import com.google.gson.Gson
import com.google.gson.reflect.TypeToken
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow

data class MitraRekening(
    val id: String,
    val namaMitra: String,
    val bank: String,
    val nomorRekening: String,
    val atasNama: String,
    val kategoriDefault: String, // Misal "Biaya Produksi (Jasa)", "Beli Bahan Baku", "Marketing & Komisi", dll.
    val tagLabel: String,        // Label tombol chip, misal "Iqbal"
    val defaultKeterangan: String = "",
    val aktif: Boolean = true
)

object MitraRekeningStore {
    private const val PREF_NAME = "indopack_mitra_rekening"
    private const val KEY_MITRA = "mitra_rekening_json"
    private const val KEY_UPDATED_AT = "updated_at"
    private val gson = Gson()

    private val _mitraFlow = MutableStateFlow<List<MitraRekening>>(emptyList())
    val mitraFlow: StateFlow<List<MitraRekening>> = _mitraFlow.asStateFlow()

    // Data awal mitra IndoPack sesuai file pembukuan bulanan
    private val defaultMitraList = listOf(
        // Jasa & Sablon
        MitraRekening(
            id = "mitra_iqbal",
            namaMitra = "Iqbal",
            bank = "BCA",
            nomorRekening = "",
            atasNama = "Iqbal (Operator Sablon)",
            kategoriDefault = "Biaya Produksi (Jasa)",
            tagLabel = "Iqbal",
            defaultKeterangan = "[Iqbal] Upah Sablon / Ongkir"
        ),
        MitraRekening(
            id = "mitra_engkus",
            namaMitra = "Pak Engkus",
            bank = "BRI",
            nomorRekening = "",
            atasNama = "Pak Engkus (Sablon)",
            kategoriDefault = "Biaya Produksi (Jasa)",
            tagLabel = "Pak Engkus",
            defaultKeterangan = "[Pak Engkus] Jasa Sablon Cup / Kasbon"
        ),

        // Supplier Bahan Baku & Pabrik
        MitraRekening(
            id = "mitra_triguna",
            namaMitra = "Triguna Jaya Sentosa",
            bank = "BCA",
            nomorRekening = "",
            atasNama = "PT Triguna Jaya Sentosa",
            kategoriDefault = "Beli Bahan Baku",
            tagLabel = "Triguna",
            defaultKeterangan = "[Triguna] Pembelian Stok Cup / Papercup"
        ),
        MitraRekening(
            id = "mitra_asaba",
            namaMitra = "Pabrik Asaba",
            bank = "BCA",
            nomorRekening = "",
            atasNama = "Asaba",
            kategoriDefault = "Beli Bahan Baku",
            tagLabel = "Asaba",
            defaultKeterangan = "[Asaba] Stok Cup Datar 12/14/16oz"
        ),
        MitraRekening(
            id = "mitra_horeca",
            namaMitra = "Horeca",
            bank = "Mandiri",
            nomorRekening = "",
            atasNama = "Horeca",
            kategoriDefault = "Beli Bahan Baku",
            tagLabel = "Horeca",
            defaultKeterangan = "[Horeca] Pembelian Bahan Cup & Tutup"
        ),
        MitraRekening(
            id = "mitra_arthamas",
            namaMitra = "Arthamas Putra Makmur",
            bank = "BCA",
            nomorRekening = "",
            atasNama = "Arthamas Putra Makmur",
            kategoriDefault = "Beli Bahan Baku",
            tagLabel = "Arthamas",
            defaultKeterangan = "[Arthamas] Stok Dus & Cup"
        ),

        // Marketing & Komisi
        MitraRekening(
            id = "mitra_diar",
            namaMitra = "Diar",
            bank = "BCA",
            nomorRekening = "",
            atasNama = "Diar",
            kategoriDefault = "Marketing & Komisi",
            tagLabel = "Diar",
            defaultKeterangan = "[Diar] Fee Marketing Pesanan"
        ),
        MitraRekening(
            id = "mitra_rafka",
            namaMitra = "Rafka",
            bank = "BCA",
            nomorRekening = "",
            atasNama = "Rafka Azrul",
            kategoriDefault = "Marketing & Komisi",
            tagLabel = "Rafka",
            defaultKeterangan = "[Rafka] Fee Marketing & Ongkir"
        ),
        MitraRekening(
            id = "mitra_ryan",
            namaMitra = "Ryan",
            bank = "BCA",
            nomorRekening = "",
            atasNama = "Ryan Nicholas",
            kategoriDefault = "Marketing & Komisi",
            tagLabel = "Ryan",
            defaultKeterangan = "[Ryan] Fee Marketing Pesanan"
        ),

        // Pengembalian Modal / Dividen / Pihak Internal
        MitraRekening(
            id = "mitra_chudit",
            namaMitra = "Om Chudit",
            bank = "BCA",
            nomorRekening = "",
            atasNama = "Om Chudit",
            kategoriDefault = "Pengembalian Modal / Dividen",
            tagLabel = "Om Chudit",
            defaultKeterangan = "[Om Chudit] Bagi Hasil / Pembalikan Modal"
        ),
        MitraRekening(
            id = "mitra_andre",
            namaMitra = "Andre",
            bank = "BCA",
            nomorRekening = "",
            atasNama = "Andre",
            kategoriDefault = "Biaya Operasional",
            tagLabel = "Andre",
            defaultKeterangan = "[Andre] Gaji / Reimburse Operasional"
        ),
        MitraRekening(
            id = "mitra_muslim",
            namaMitra = "Muslim",
            bank = "BCA",
            nomorRekening = "",
            atasNama = "Muslim",
            kategoriDefault = "Pengembalian Modal / Dividen",
            tagLabel = "Muslim",
            defaultKeterangan = "[Muslim] Pembalikan Modal / Reimburse"
        )
    )

    fun init(context: Context) {
        val prefs = context.getSharedPreferences(PREF_NAME, Context.MODE_PRIVATE)
        val json = prefs.getString(KEY_MITRA, null)
        if (json.isNullOrBlank()) {
            saveLocal(context, defaultMitraList, System.currentTimeMillis())
        } else {
            try {
                val type = object : TypeToken<List<MitraRekening>>() {}.type
                val list: List<MitraRekening> = gson.fromJson(json, type)
                _mitraFlow.value = if (list.isEmpty()) defaultMitraList else list
            } catch (e: Exception) {
                _mitraFlow.value = defaultMitraList
            }
        }
    }

    fun startSync(context: Context) {
        init(context)
        try {
            val db = FirebaseFirestore.getInstance()
            db.collection("settings").document("mitra_rekening")
                .addSnapshotListener { snapshot, error ->
                    if (error != null || snapshot == null || !snapshot.exists()) return@addSnapshotListener
                    try {
                        val remoteUpdatedAt = snapshot.getLong("updatedAt") ?: 0L
                        val prefs = context.getSharedPreferences(PREF_NAME, Context.MODE_PRIVATE)
                        val localUpdatedAt = prefs.getLong(KEY_UPDATED_AT, 0L)
                        if (remoteUpdatedAt > localUpdatedAt) {
                            val itemsRaw = snapshot.get("items") as? List<Map<String, Any>>
                            if (itemsRaw != null) {
                                val loaded = itemsRaw.map { map ->
                                    MitraRekening(
                                        id = (map["id"] as? String) ?: System.currentTimeMillis().toString(),
                                        namaMitra = (map["namaMitra"] as? String) ?: "",
                                        bank = (map["bank"] as? String) ?: "BCA",
                                        nomorRekening = (map["nomorRekening"] as? String) ?: "",
                                        atasNama = (map["atasNama"] as? String) ?: "",
                                        kategoriDefault = (map["kategoriDefault"] as? String) ?: "",
                                        tagLabel = (map["tagLabel"] as? String) ?: "",
                                        defaultKeterangan = (map["defaultKeterangan"] as? String) ?: "",
                                        aktif = (map["aktif"] as? Boolean) ?: true
                                    )
                                }
                                if (loaded.isNotEmpty()) {
                                    saveLocal(context, loaded, remoteUpdatedAt)
                                }
                            }
                        }
                    } catch (e: Exception) {
                        e.printStackTrace()
                    }
                }
        } catch (e: Exception) {
            e.printStackTrace()
        }
    }

    fun getAll(context: Context): List<MitraRekening> {
        if (_mitraFlow.value.isEmpty()) init(context)
        return _mitraFlow.value
    }

    fun getForCategory(context: Context, categoryName: String): List<MitraRekening> {
        val all = getAll(context).filter { it.aktif }
        val matched = all.filter { it.kategoriDefault.equals(categoryName, ignoreCase = true) }
        return if (matched.isNotEmpty()) matched else all
    }

    fun findByNameOrTag(context: Context, query: String): MitraRekening? {
        val q = query.trim().lowercase()
        return getAll(context).firstOrNull {
            it.tagLabel.lowercase() == q || it.namaMitra.lowercase() == q ||
                    q.contains(it.tagLabel.lowercase()) || q.contains(it.namaMitra.lowercase())
        }
    }

    /**
     * Memperbarui atau menyimpan nomor rekening mitra baru/lama
     */
    fun saveOrUpdateMitra(context: Context, mitra: MitraRekening) {
        val current = getAll(context).toMutableList()
        val idx = current.indexOfFirst { it.id == mitra.id || it.tagLabel.equals(mitra.tagLabel, ignoreCase = true) }
        if (idx >= 0) {
            current[idx] = mitra
        } else {
            current.add(mitra)
        }
        val now = System.currentTimeMillis()
        saveLocal(context, current, now)
        syncToFirestore(current, now)
    }

    private fun saveLocal(context: Context, items: List<MitraRekening>, updatedAt: Long) {
        val prefs = context.getSharedPreferences(PREF_NAME, Context.MODE_PRIVATE)
        prefs.edit()
            .putString(KEY_MITRA, gson.toJson(items))
            .putLong(KEY_UPDATED_AT, updatedAt)
            .apply()
        _mitraFlow.value = items
    }

    private fun syncToFirestore(items: List<MitraRekening>, updatedAt: Long) {
        try {
            val db = FirebaseFirestore.getInstance()
            val data = mapOf(
                "updatedAt" to updatedAt,
                "items" to items.map { m ->
                    mapOf(
                        "id" to m.id,
                        "namaMitra" to m.namaMitra,
                        "bank" to m.bank,
                        "nomorRekening" to m.nomorRekening,
                        "atasNama" to m.atasNama,
                        "kategoriDefault" to m.kategoriDefault,
                        "tagLabel" to m.tagLabel,
                        "defaultKeterangan" to m.defaultKeterangan,
                        "aktif" to m.aktif
                    )
                }
            )
            db.collection("settings").document("mitra_rekening").set(data)
        } catch (e: Exception) {
            e.printStackTrace()
        }
    }
}
