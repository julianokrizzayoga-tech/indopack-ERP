package com.gudangku.admin.pdf

data class SuratJalanData(
    val nomorSuratJalan: String,
    val tanggal: String,
    val nomorInvoiceRef: String?,
    val namaPelanggan: String,
    val namaBisnisPelanggan: String?,
    val alamatPelanggan: String,
    val items: List<SuratJalanItem>,
    val catatan: String?,
    val kurirSudahDiisi: Boolean,
    val namaKurir: String?,
    val nomorPolisi: String?,
    val teksPerhatian: String = "Barang yang sudah diterima tidak dapat ditukar / dikembalikan. Klaim hanya dilayani dalam waktu 3 (Tiga) hari setelah barang diterima"
)

data class SuratJalanItem(
    val kodeBarang: String,
    val keterangan: String,
    val qty: Int,
    val unit: String,
    val tutup: SuratJalanItemTutup? = null
)

data class SuratJalanItemTutup(
    val kodeBarang: String,
    val keterangan: String,
    val qty: Int,
    val unit: String
)
