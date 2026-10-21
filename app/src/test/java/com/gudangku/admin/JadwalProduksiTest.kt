package com.gudangku.admin

import com.gudangku.admin.utils.JadwalProduksi
import com.gudangku.admin.utils.JadwalProduksi.Aturan
import com.gudangku.admin.utils.JadwalProduksi.Item
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.LocalDate

class JadwalProduksiTest {
    private val a = Aturan()
    private fun d(s: String) = LocalDate.parse(s)

    @Test
    fun jamTaskIsScreeningPlusPrintingAndBowlIsSlower() {
        val cup = JadwalProduksi.kecepatan("PP Inject 14oz", a)
        val bowl = JadwalProduksi.kecepatan("PET Bowl 12 oz", a)
        assertEquals(7.0, JadwalProduksi.jamTask(5000, logoBaru = true, kecepatan = cup, a = a), 1e-9)
        assertEquals(2.0, JadwalProduksi.jamTask(1000, logoBaru = false, kecepatan = cup, a = a), 1e-9)
        assertEquals(3.0, JadwalProduksi.jamTask(1000, logoBaru = false, kecepatan = bowl, a = a), 1e-9)
    }

    @Test
    fun ownerScheduleFor21OctoberIsEightHoursOver() {
        // Rabu 21 Okt 2026: Kumintang 7, Amaka 3, Ini Ruang Kopi 12oz 3 + 16oz 2, Kalu 3 = 18 jam
        val antrean = listOf(7.0, 3.0, 3.0, 2.0, 3.0).mapIndexed { i, jam -> Item("T$i", jam, d("2026-10-21")) }
        val h = JadwalProduksi.susun(antrean, d("2026-10-21"), a)
        assertEquals(10.0, h.beban[d("2026-10-21")]!!, 1e-9)
        assertEquals(8.0, h.beban[d("2026-10-22")]!!, 1e-9)
        assertFalse(h.untuk("T0")!!.telat)
        assertTrue(h.untuk("T4")!!.telat)
        assertEquals(d("2026-10-22"), h.untuk("T4")!!.selesai)
    }

    @Test
    fun bigOrderSpansWorkdaysAndSkipsWeekend() {
        // 2tang 50.000 pcs logo baru = 52 jam, mulai Kamis 15 Okt 2026
        val h = JadwalProduksi.susun(listOf(Item("2TANG", 52.0, d("2026-10-19"))), d("2026-10-15"), a)
        val r = h.untuk("2TANG")!!
        assertEquals(listOf("2026-10-15", "2026-10-16", "2026-10-19", "2026-10-20", "2026-10-21", "2026-10-22").map(::d), r.perHari.keys.toList())
        assertEquals(2.0, r.perHari[d("2026-10-22")]!!, 1e-9)
        assertNull(h.beban[d("2026-10-17")])
        assertTrue(r.telat)
    }

    @Test
    fun overtimeAndExtraDaysChangeCapacity() {
        val lembur = a.copy(jamKhusus = mapOf(d("2026-10-17") to 8.0, d("2026-10-16") to 13.0, d("2026-10-19") to 0.0))
        assertEquals(13.0, JadwalProduksi.kapasitas(d("2026-10-16"), lembur), 1e-9)
        assertEquals(8.0, JadwalProduksi.kapasitas(d("2026-10-17"), lembur), 1e-9) // Sabtu dibuka
        assertEquals(0.0, JadwalProduksi.kapasitas(d("2026-10-18"), lembur), 1e-9) // Minggu libur
        assertEquals(0.0, JadwalProduksi.kapasitas(d("2026-10-19"), lembur), 1e-9) // Senin ditutup
        val h = JadwalProduksi.susun(listOf(Item("A", 25.0, null)), d("2026-10-16"), lembur)
        assertEquals(d("2026-10-20"), h.untuk("A")!!.selesai) // 13 + 8 + 0 + 4
    }

    @Test
    fun parsesAndFormatsSpecialHours() {
        val teks = "2026-10-17=8;2026-10-19=0"
        val m = JadwalProduksi.bacaJamKhusus(teks)
        assertEquals(mapOf(d("2026-10-17") to 8.0, d("2026-10-19") to 0.0), m)
        assertEquals(teks, JadwalProduksi.tulisJamKhusus(m))
        assertTrue(JadwalProduksi.bacaJamKhusus("rusak;2026-13-40=x").isEmpty())
    }

    @Test
    fun noCapacityForAYearMeansNoFinishDate() {
        val tutup = a.copy(jamKerjaPerHari = 0.0)
        val r = JadwalProduksi.susun(listOf(Item("X", 1.0, null)), d("2026-10-21"), tutup).untuk("X")!!
        assertNull(r.selesai)
        assertTrue(r.telat)
    }
}
