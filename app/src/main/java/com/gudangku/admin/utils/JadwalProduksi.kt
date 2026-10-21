package com.gudangku.admin.utils

import java.time.DayOfWeek
import java.time.LocalDate

/**
 * Jadwal produksi ala Odoo work center: jam task = waktu persiapan (screening) + qty / kecepatan,
 * kapasitas dari kalender kerja (Senin-Jumat, bisa diubah per tanggal), antrean diisi maju mulai hari ini
 * dan pekerjaan panjang menyambung ke hari kerja berikutnya.
 */
object JadwalProduksi {

    data class Aturan(
        val jamKerjaPerHari: Double = 10.0,
        val jamKhusus: Map<LocalDate, Double> = emptyMap(), // lembur / hari dibuka / hari libur per tanggal
        val jamScreenBaru: Double = 2.0,
        val jamScreenAda: Double = 1.0,
        val pcsPerJamCup: Int = 1000,
        val pcsPerJamBowl: Int = 500
    )

    data class Item(val id: String, val jam: Double, val deadline: LocalDate?)

    /** [selesai] null = tidak muat dalam setahun ke depan. */
    data class Rencana(val id: String, val jam: Double, val perHari: Map<LocalDate, Double>, val selesai: LocalDate?, val telat: Boolean)

    data class Hasil(val rencana: List<Rencana>, val beban: Map<LocalDate, Double>) {
        fun untuk(id: String) = rencana.firstOrNull { it.id == id }
    }

    fun isBowl(namaBarang: String) = namaBarang.contains("bowl", ignoreCase = true)

    fun kecepatan(namaBarang: String, a: Aturan) = if (isBowl(namaBarang)) a.pcsPerJamBowl else a.pcsPerJamCup

    fun jamTask(qty: Int, logoBaru: Boolean, kecepatan: Int, a: Aturan): Double =
        (if (logoBaru) a.jamScreenBaru else a.jamScreenAda) + qty.coerceAtLeast(0).toDouble() / kecepatan.coerceAtLeast(1)

    fun kapasitas(tgl: LocalDate, a: Aturan): Double =
        a.jamKhusus[tgl] ?: if (tgl.dayOfWeek == DayOfWeek.SATURDAY || tgl.dayOfWeek == DayOfWeek.SUNDAY) 0.0 else a.jamKerjaPerHari

    fun susun(antrean: List<Item>, dari: LocalDate, a: Aturan, batasHari: Long = 366): Hasil {
        val beban = linkedMapOf<LocalDate, Double>()
        val akhir = dari.plusDays(batasHari)
        var tgl = dari
        var sisaHari = kapasitas(tgl, a)
        val rencana = antrean.map { item ->
            var sisa = item.jam
            val perHari = linkedMapOf<LocalDate, Double>()
            while (sisa > EPS && tgl < akhir) {
                if (sisaHari <= EPS) {
                    tgl = tgl.plusDays(1)
                    sisaHari = kapasitas(tgl, a)
                    continue
                }
                val pakai = minOf(sisa, sisaHari)
                perHari[tgl] = (perHari[tgl] ?: 0.0) + pakai
                beban[tgl] = (beban[tgl] ?: 0.0) + pakai
                sisa -= pakai
                sisaHari -= pakai
            }
            val selesai = if (sisa > EPS) null else perHari.keys.lastOrNull() ?: tgl
            Rencana(item.id, item.jam, perHari, selesai, selesai == null || (item.deadline != null && selesai > item.deadline))
        }
        return Hasil(rencana, beban)
    }

    /** Format simpan: "yyyy-MM-dd=jam;..." (jam 0 = libur). Baris rusak dilewati. */
    fun bacaJamKhusus(teks: String?): Map<LocalDate, Double> =
        teks.orEmpty().split(';').mapNotNull { bagian ->
            val (t, j) = bagian.split('=').takeIf { it.size == 2 } ?: return@mapNotNull null
            val tgl = runCatching { LocalDate.parse(t.trim()) }.getOrNull() ?: return@mapNotNull null
            val jam = j.trim().toDoubleOrNull()?.takeIf { it >= 0 } ?: return@mapNotNull null
            tgl to jam
        }.toMap()

    fun tulisJamKhusus(m: Map<LocalDate, Double>): String =
        m.toSortedMap().entries.joinToString(";") { (t, j) -> "$t=${if (j % 1.0 == 0.0) j.toLong().toString() else j.toString()}" }

    private const val EPS = 1e-9
}
