package com.gudangku.admin.utils

import android.content.Context
import com.google.firebase.firestore.FirebaseFirestore
import com.google.gson.Gson
import com.google.gson.reflect.TypeToken
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow

data class PaymentMethod(
    val id: String,
    val nama: String,
    val tipe: String, // "MASUK", "KELUAR", "SEMUA"
    val jenis: String, // "TUNAI", "BANK", "EWALLET", "QRIS", "LAINNYA"
    val nomorRekening: String = "",
    val atasNama: String = "",
    val aktif: Boolean = true,
    val utama: Boolean = false // rekening default: terpilih otomatis & tercetak di invoice
)

object PaymentMethodStore {
    private const val PREF_NAME = "indopack_payment_methods"
    private const val KEY_METHODS = "methods_json"
    private const val KEY_UPDATED_AT = "updated_at"
    private val gson = Gson()

    private val _methodsFlow = MutableStateFlow<List<PaymentMethod>>(emptyList())
    val methodsFlow: StateFlow<List<PaymentMethod>> = _methodsFlow.asStateFlow()

    private val defaultMethods = listOf(
        PaymentMethod(id = "tunai_default", nama = "Kas Tunai", tipe = "SEMUA", jenis = "TUNAI"),
        PaymentMethod(id = "bca_default", nama = "BCA Operasional", tipe = "SEMUA", jenis = "BANK", nomorRekening = "", atasNama = "PT IndoPack Lestari"),
        PaymentMethod(id = "mandiri_default", nama = "Mandiri Bisnis", tipe = "SEMUA", jenis = "BANK", nomorRekening = "", atasNama = "PT IndoPack Lestari"),
        PaymentMethod(id = "qris_default", nama = "QRIS", tipe = "MASUK", jenis = "QRIS")
    )

    fun init(context: Context) {
        val prefs = context.getSharedPreferences(PREF_NAME, Context.MODE_PRIVATE)
        val json = prefs.getString(KEY_METHODS, null)
        if (json.isNullOrBlank()) {
            saveLocal(context, defaultMethods, System.currentTimeMillis())
        } else {
            try {
                val type = object : TypeToken<List<PaymentMethod>>() {}.type
                val list: List<PaymentMethod> = gson.fromJson(json, type)
                _methodsFlow.value = if (list.isEmpty()) defaultMethods else list
            } catch (e: Exception) {
                _methodsFlow.value = defaultMethods
            }
        }
    }

    fun startSync(context: Context) {
        init(context)
        try {
            val db = FirebaseFirestore.getInstance()
            db.collection("settings").document("payment_methods")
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
                                    PaymentMethod(
                                        id = (map["id"] as? String) ?: System.currentTimeMillis().toString(),
                                        nama = (map["nama"] as? String) ?: "",
                                        tipe = (map["tipe"] as? String) ?: "SEMUA",
                                        jenis = (map["jenis"] as? String) ?: "LAINNYA",
                                        nomorRekening = (map["nomorRekening"] as? String) ?: "",
                                        atasNama = (map["atasNama"] as? String) ?: "",
                                        aktif = (map["aktif"] as? Boolean) ?: true,
                                        utama = (map["utama"] as? Boolean) ?: false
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

    fun getAll(context: Context): List<PaymentMethod> {
        if (_methodsFlow.value.isEmpty()) init(context)
        return _methodsFlow.value
    }

    /** Rekening Utama yang aktif (satu untuk semua HP), null kalau belum ditandai. */
    fun utama(context: Context): PaymentMethod? = getAll(context).firstOrNull { it.utama && it.aktif }

    fun methodsFor(context: Context, tipe: String): List<PaymentMethod> {
        return getAll(context).filter { it.aktif && (it.tipe == "SEMUA" || it.tipe.equals(tipe, ignoreCase = true)) }
    }

    fun saveMethods(context: Context, methods: List<PaymentMethod>) {
        val now = System.currentTimeMillis()
        saveLocal(context, methods, now)
        syncToFirestore(methods, now)
    }

    private fun saveLocal(context: Context, methods: List<PaymentMethod>, updatedAt: Long) {
        val prefs = context.getSharedPreferences(PREF_NAME, Context.MODE_PRIVATE)
        prefs.edit()
            .putString(KEY_METHODS, gson.toJson(methods))
            .putLong(KEY_UPDATED_AT, updatedAt)
            .apply()
        _methodsFlow.value = methods
    }

    private fun syncToFirestore(methods: List<PaymentMethod>, updatedAt: Long) {
        try {
            val db = FirebaseFirestore.getInstance()
            val data = mapOf(
                "updatedAt" to updatedAt,
                "items" to methods.map { m ->
                    mapOf(
                        "id" to m.id,
                        "nama" to m.nama,
                        "tipe" to m.tipe,
                        "jenis" to m.jenis,
                        "nomorRekening" to m.nomorRekening,
                        "atasNama" to m.atasNama,
                        "aktif" to m.aktif,
                        "utama" to m.utama
                    )
                }
            )
            db.collection("settings").document("payment_methods").set(data)
        } catch (e: Exception) {
            e.printStackTrace()
        }
    }
}
