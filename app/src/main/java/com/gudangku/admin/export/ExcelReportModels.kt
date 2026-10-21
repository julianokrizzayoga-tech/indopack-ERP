package com.gudangku.admin.export

/**
 * Data class per baris untuk tiap-tiap 8 modul laporan Excel.
 * Isi field mengikuti daftar variabel yang sudah disepakati per modul.
 */

data class MasterlistHppBomRow(
    val noOrder: String,
    val tanggalOrder: java.util.Date,
    val deadline: java.util.Date,
    val customer: String,
    val namaBrand: String,
    val lokasiKota: String,
    val materialBody: String,
    val warnaBody: String,
    val materialTutup: String,
    val warnaTutup: String,
    val sizeCup: String,
    val jenisSablon: String,
    val warnaSablon: String = "-",
    val jumlahDus: Int,
    val jumlahQtyPcs: Int,
    val modalCup: Long,
    val modalTutup: Long,
    val modalSablon: Long,
    val feeMarketing: Long,
    val ongkirEkspedisi: Long,
    val diskonItem: Long,
    val pilarKustomTambahan: Long,
    val hargaJualPcs: Long,
    val statusBayar: String,
    val pembayaran1Dp: Long,
    val pembayaran2: Long,
    val pembayaran3: Long = 0L,
    val catatanAnalisis: String? = null,
) {
    val totalHppPerPcs: Long
        get() = modalCup + modalTutup + modalSablon + feeMarketing + ongkirEkspedisi + diskonItem + pilarKustomTambahan
    val totalHppPerDus: Long
        get() = totalHppPerPcs * (jumlahQtyPcs.toLong() / maxOf(jumlahDus, 1))
    val totalModalOrderan: Long
        get() = totalHppPerPcs * jumlahQtyPcs
    val hargaJualDus: Long
        get() = hargaJualPcs * (jumlahQtyPcs.toLong() / maxOf(jumlahDus, 1))
    val omsetOrderan: Long
        get() = hargaJualPcs * jumlahQtyPcs
    val profitPerPcs: Long
        get() = hargaJualPcs - totalHppPerPcs
    val totalProfitOrderan: Long
        get() = profitPerPcs * jumlahQtyPcs
    val marginPersen: Double
        get() = if (omsetOrderan == 0L) 0.0 else totalProfitOrderan.toDouble() / omsetOrderan.toDouble()
    val sisaPiutang: Long
        get() = (omsetOrderan - pembayaran1Dp - pembayaran2 - pembayaran3).coerceAtLeast(0L)
}

data class RekapMutasiStokRow(
    val kodeBarang: String,
    val namaBarang: String,
    val kategori: String,
    val distributor: String = "-",
    val stokAwal: Int,
    val totalMasuk: Int,
    val totalKeluar: Int,
    val hargaBeli: Long,
    val hargaJual: Long,
) {
    val stokAkhir: Int get() = stokAwal + totalMasuk - totalKeluar
    val totalValuasiModal: Long get() = stokAkhir.toLong() * hargaBeli
    val totalPotensiOmset: Long get() = stokAkhir.toLong() * hargaJual
    val potensiMargin: Long get() = totalPotensiOmset - totalValuasiModal
}

data class KartuStokRow(
    val tanggalWaktu: java.util.Date,
    val kodeBarang: String,
    val namaBarang: String,
    val tipeMutasi: String, // MASUK/RESTOCK, KELUAR/KIRIM, KOREKSI OPNAME
    val qty: Int, // + atau -
    val hargaBeli: Long,
    val hargaJual: Long,
    val supplierAsal: String?,
    val customerTujuan: String?,
    val noDokumenRef: String?,
    val keterangan: String?,
    val saldoBerjalan: Int,
) {
    val totalNilaiModal: Long get() = qty.toLong() * hargaBeli
    val totalNilaiJual: Long get() = qty.toLong() * hargaJual
}

data class MasterKatalogBarangRow(
    val kodeBarang: String,
    val namaBarang: String,
    val kategori: String,
    val merk: String?,
    val materialBahan: String,
    val bottomType: String?,
    val model: String,
    val ukuran: String,
    val warna: String,
    val rasioUom: String, // contoh "1:1000"
    val hargaBeli: Long,
    val hargaJual: Long,
    val stokDus: Int,
    val stokPcs: Int,
    val reorderPoint: Int,
    val statusStok: String, // Aman / Menipis / Habis
) {
    val totalValuasi: Long get() = stokPcs.toLong() * hargaBeli
}

data class BukuKasRow(
    val tanggal: java.util.Date,
    val kategori: String,
    val itemKeterangan: String,
    val akunKas: String,
    val debit: Long,
    val kredit: Long,
    val saldoBerjalan: Long,
)

data class RestockBarangMasukRow(
    val tanggalMasuk: java.util.Date,
    val noPo: String,
    val noSuratJalanSupplier: String?,
    val namaSupplier: String,
    val daftarBarang: String,
    val jumlahDus: Int,
    val jumlahPcs: Int,
    val hargaBeliSatuan: Long,
    val metodeBayar: String,
    val tanggalJatuhTempo: java.util.Date?,
    val sumberDanaKas: String?,
    val adminPenerima: String,
) {
    val totalTagihan: Long get() = jumlahPcs.toLong() * hargaBeliSatuan
}

data class StockOpnameRow(
    val tanggalAudit: java.util.Date,
    val kodeBarang: String,
    val namaBarang: String,
    val stokSistemPcs: Int,
    val stokFisikPcs: Int,
    val hppPerPcs: Long,
    val alasanKeterangan: String?,
    val petugas: String,
) {
    val selisih: Int get() = stokFisikPcs - stokSistemPcs
    val dampakFinansial: Long get() = selisih.toLong() * hppPerPcs
}

data class KinerjaOperatorRow(
    val noSpk: String,
    val tanggal: java.util.Date, // deadline
    val namaOperator: String,
    val itemUkuran: String,
    val targetCetakPcs: Int,
    val selesaiPcs: Int,
    val rejectPcs: Int,
    val estScreeningJam: Double,
    val estPrintingJam: Double,
    val jamMulai: String,
    val jamSelesai: String,
    val durasi: String,
    val statusTask: String, // Tepat waktu / Telat / status antrean
    val alasanTelat: String,
)
