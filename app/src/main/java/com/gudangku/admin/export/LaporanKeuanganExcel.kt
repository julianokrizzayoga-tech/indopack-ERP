package com.gudangku.admin.export

import com.gudangku.admin.data.repository.Akun
import com.gudangku.admin.data.repository.LaporanJurnal
import org.apache.poi.ss.usermodel.BorderStyle
import org.apache.poi.ss.usermodel.CellStyle
import org.apache.poi.ss.usermodel.FillPatternType
import org.apache.poi.ss.usermodel.HorizontalAlignment
import org.apache.poi.ss.usermodel.IndexedColors
import org.apache.poi.ss.usermodel.PrintSetup
import org.apache.poi.ss.usermodel.Sheet
import org.apache.poi.ss.util.CellRangeAddress
import org.apache.poi.xssf.usermodel.XSSFWorkbook
import java.time.LocalDate
import java.time.LocalDateTime
import java.time.format.DateTimeFormatter
import java.util.Locale
import kotlin.math.abs

/**
 * Laporan keuangan dari jurnal dengan format laporan akuntan / Odoo: kop perusahaan, judul & periode,
 * kelompok akun bertingkat, subtotal bergaris, total bergaris ganda, angka negatif dalam kurung, siap cetak A4.
 */
object LaporanKeuanganExcel {
    private val ID = Locale("id", "ID")
    private val TGL = DateTimeFormatter.ofPattern("d MMMM yyyy", ID)

    private enum class Jenis { TEKS, TEKS_TEBAL, KEPALA, KELOMPOK, BARIS, SUBTOTAL, TOTAL, KECIL, CEK_OK, CEK_GAGAL }

    /** Gaya sel dibuat sekali per workbook (POI membatasi jumlah gaya). */
    private class Gaya(private val wb: XSSFWorkbook) {
        private val formatAngka = wb.createDataFormat().getFormat("#,##0;(#,##0);\"-\"")
        private val formatPersen = wb.createDataFormat().getFormat("0.0;(0.0);\"-\"")
        private val cache = HashMap<String, CellStyle>()

        fun dapat(jenis: Jenis, angka: Boolean = false, indent: Int = 0, persen: Boolean = false): CellStyle = cache.getOrPut("$jenis-$angka-$indent-$persen") {
            val font = wb.createFont().apply {
                fontName = "Calibri"
                fontHeightInPoints = if (jenis == Jenis.KECIL) 9 else 10
                bold = jenis in setOf(Jenis.TEKS_TEBAL, Jenis.KEPALA, Jenis.KELOMPOK, Jenis.SUBTOTAL, Jenis.TOTAL, Jenis.CEK_OK, Jenis.CEK_GAGAL)
                italic = jenis == Jenis.KECIL
                color = when (jenis) {
                    Jenis.KECIL -> IndexedColors.GREY_50_PERCENT.index
                    Jenis.CEK_OK -> IndexedColors.GREEN.index
                    Jenis.CEK_GAGAL -> IndexedColors.DARK_RED.index
                    else -> IndexedColors.BLACK.index
                }
            }
            wb.createCellStyle().apply {
                setFont(font)
                if (angka || persen) {
                    dataFormat = if (persen) formatPersen else formatAngka
                    alignment = HorizontalAlignment.RIGHT
                }
                if (indent > 0) setIndention(indent.toShort())
                when (jenis) {
                    Jenis.KEPALA -> {
                        fillForegroundColor = IndexedColors.GREY_25_PERCENT.index
                        fillPattern = FillPatternType.SOLID_FOREGROUND
                        borderBottom = BorderStyle.THIN
                        borderTop = BorderStyle.THIN
                    }
                    Jenis.KELOMPOK -> {
                        fillForegroundColor = IndexedColors.GREY_25_PERCENT.index
                        fillPattern = FillPatternType.SOLID_FOREGROUND
                    }
                    Jenis.SUBTOTAL -> if (angka || persen) borderTop = BorderStyle.THIN
                    Jenis.TOTAL -> if (angka || persen) { borderTop = BorderStyle.THIN; borderBottom = BorderStyle.DOUBLE }
                    else -> {}
                }
            }
        }
    }

    private class Penulis(val sheet: Sheet) {
        var baris = 0
        fun tulis(vararg isi: Pair<Any?, CellStyle?>) {
            val row = sheet.createRow(baris++)
            isi.forEachIndexed { i, (v, s) ->
                val c = row.createCell(i)
                when (v) {
                    is Number -> c.setCellValue(v.toDouble())
                    null -> {}
                    else -> c.setCellValue(v.toString())
                }
                s?.let { c.cellStyle = it }
            }
        }
        fun kosong() { baris++ }
    }

    private fun tanggal(s: String) = runCatching { LocalDate.parse(s).format(TGL) }.getOrDefault(s)

    /** Kop laporan: nama perusahaan, judul, periode, waktu cetak. Mengembalikan penulis di baris setelah kop. */
    private fun kop(
        wb: XSSFWorkbook, g: Gaya, perusahaan: String, namaSheet: String, judul: String, periode: String,
        lebar: List<Int>, mendatar: Boolean
    ): Penulis {
        val sheet = wb.createSheet(namaSheet)
        sheet.isDisplayGridlines = false
        lebar.forEachIndexed { i, w -> sheet.setColumnWidth(i, w * 256) }
        sheet.printSetup.apply { paperSize = PrintSetup.A4_PAPERSIZE; landscape = mendatar; fitWidth = 1; fitHeight = 0 }
        sheet.fitToPage = true
        sheet.horizontallyCenter = true
        val p = Penulis(sheet)
        listOf(
            perusahaan.uppercase() to g.dapat(Jenis.TEKS_TEBAL),
            judul.uppercase() to g.dapat(Jenis.TEKS_TEBAL),
            periode to g.dapat(Jenis.TEKS),
            "Dicetak ${LocalDateTime.now().format(DateTimeFormatter.ofPattern("d MMMM yyyy HH:mm", ID))} • dibuat otomatis dari jurnal GudangKu" to g.dapat(Jenis.KECIL)
        ).forEach { (teks, gaya) ->
            p.tulis(teks to gaya)
            sheet.addMergedRegion(CellRangeAddress(p.baris - 1, p.baris - 1, 0, lebar.size - 1))
        }
        p.kosong()
        return p
    }

    fun tulis(wb: XSSFWorkbook, lj: LaporanJurnal, perusahaan: String) {
        val g = Gaya(wb)
        val lap = lj.laporan
        val periode = "Periode ${tanggal(lap.dari)} s.d. ${tanggal(lap.sampai)}"
        val perTanggal = "Per ${tanggal(lap.sampai)}"
        fun nama(akun: String) = Akun.NAMA[akun] ?: akun
        val kepala = g.dapat(Jenis.KEPALA)
        val kepalaAngka = g.dapat(Jenis.KEPALA, angka = true)
        val teks = g.dapat(Jenis.BARIS)
        val angka = g.dapat(Jenis.BARIS, angka = true)
        val kel = g.dapat(Jenis.KELOMPOK)

        // ---------------- LABA RUGI ----------------
        run {
            val p = kop(wb, g, perusahaan, "Laba Rugi", "Laporan Laba Rugi", periode, listOf(9, 44, 18, 10), false)
            p.tulis("Kode" to kepala, "Keterangan" to kepala, "Jumlah (Rp)" to kepalaAngka, "% Penjualan" to kepalaAngka)
            p.sheet.createFreezePane(0, p.baris)
            val pendapatan = lap.pendapatan
            fun persen(v: Double) = if (abs(pendapatan) > 0.5) v / pendapatan * 100 else null
            fun kelompok(judul: String, awalan: Set<Char>, tanda: Double, labelTotal: String): Double {
                p.tulis(null to kel, judul to kel, null to kel, null to kel)
                val akun = lap.labaRugi.filter { it.akun.first() in awalan && abs(it.saldo) > 0.005 }
                akun.forEach { p.tulis(it.akun to teks, nama(it.akun) to g.dapat(Jenis.BARIS, indent = 1), it.saldo * tanda to angka, persen(it.saldo * tanda) to g.dapat(Jenis.BARIS, persen = true)) }
                if (akun.isEmpty()) p.tulis(null to null, "Tidak ada transaksi" to g.dapat(Jenis.KECIL, indent = 1))
                val total = akun.sumOf { it.saldo * tanda }
                p.tulis(null to null, labelTotal to g.dapat(Jenis.SUBTOTAL), total to g.dapat(Jenis.SUBTOTAL, angka = true), persen(total) to g.dapat(Jenis.SUBTOTAL, persen = true))
                p.kosong()
                return total
            }
            kelompok("PENDAPATAN", setOf('4'), -1.0, "Total Pendapatan")
            val hpp = kelompok("HARGA POKOK PENJUALAN", setOf('5'), 1.0, "Total Harga Pokok Penjualan")
            p.tulis(null to null, "LABA KOTOR" to g.dapat(Jenis.SUBTOTAL), pendapatan - hpp to g.dapat(Jenis.SUBTOTAL, angka = true), persen(pendapatan - hpp) to g.dapat(Jenis.SUBTOTAL, persen = true))
            p.kosong()
            kelompok("BEBAN OPERASIONAL", setOf('6', '7', '8', '9'), 1.0, "Total Beban Operasional")
            p.tulis(null to null, "LABA (RUGI) BERSIH" to g.dapat(Jenis.TOTAL), lap.labaPeriode to g.dapat(Jenis.TOTAL, angka = true), persen(lap.labaPeriode) to g.dapat(Jenis.TOTAL, persen = true))
        }

        // ---------------- NERACA ----------------
        run {
            val p = kop(wb, g, perusahaan, "Neraca", "Neraca (Laporan Posisi Keuangan)", perTanggal, listOf(9, 48, 18), false)
            p.tulis("Kode" to kepala, "Keterangan" to kepala, "Jumlah (Rp)" to kepalaAngka)
            p.sheet.createFreezePane(0, p.baris)
            val saldo = lap.neracaSaldo.associateBy { it.akun }
            val semuaAkun = lap.neracaSaldo.map { it.akun }
            fun grup(judul: String, daftar: List<String>, tanda: Double, labelTotal: String, tambahan: List<Pair<String, Double>> = emptyList()): Double {
                p.tulis(null to null, judul to g.dapat(Jenis.TEKS_TEBAL, indent = 1))
                val akun = daftar.mapNotNull { a -> saldo[a]?.takeIf { abs(it.saldo) > 0.005 } }
                akun.forEach { p.tulis(it.akun to teks, nama(it.akun) to g.dapat(Jenis.BARIS, indent = 2), it.saldo * tanda to angka) }
                tambahan.forEach { (label, nilai) -> p.tulis(null to null, label to g.dapat(Jenis.BARIS, indent = 2), nilai to angka) }
                val total = akun.sumOf { it.saldo * tanda } + tambahan.sumOf { it.second }
                p.tulis(null to null, labelTotal to g.dapat(Jenis.SUBTOTAL, indent = 1), total to g.dapat(Jenis.SUBTOTAL, angka = true))
                return total
            }

            p.tulis(null to kel, "ASET" to kel, null to kel)
            val lancar = grup("Aset Lancar", semuaAkun.filter { it.startsWith("1") && !it.startsWith("14") }, 1.0, "Total Aset Lancar")
            val tetap = grup("Aset Tetap", semuaAkun.filter { it.startsWith("14") }, 1.0, "Total Aset Tetap (setelah penyusutan)")
            p.tulis(null to null, "TOTAL ASET" to g.dapat(Jenis.TOTAL), lancar + tetap to g.dapat(Jenis.TOTAL, angka = true))
            p.kosong()

            p.tulis(null to kel, "KEWAJIBAN DAN EKUITAS" to kel, null to kel)
            val kewajiban = grup("Kewajiban", semuaAkun.filter { it.startsWith("2") }, -1.0, "Total Kewajiban")
            val ekuitas = grup(
                "Ekuitas", semuaAkun.filter { it.startsWith("3") }, -1.0, "Total Ekuitas",
                tambahan = listOf("Laba ditahan s.d. periode lalu" to (lap.labaDitahan - lap.labaPeriode), "Laba (rugi) periode berjalan" to lap.labaPeriode)
            )
            p.tulis(null to null, "TOTAL KEWAJIBAN DAN EKUITAS" to g.dapat(Jenis.TOTAL), kewajiban + ekuitas to g.dapat(Jenis.TOTAL, angka = true))
            p.kosong()
            val selisih = (lancar + tetap) - (kewajiban + ekuitas)
            if (abs(selisih) < 1.0) p.tulis(null to null, "Neraca seimbang (Aset = Kewajiban + Ekuitas)" to g.dapat(Jenis.CEK_OK))
            else p.tulis(null to null, "TIDAK SEIMBANG, selisih" to g.dapat(Jenis.CEK_GAGAL), selisih to g.dapat(Jenis.CEK_GAGAL, angka = true))
        }

        // ---------------- NERACA SALDO (trial balance Odoo: saldo awal, mutasi, saldo akhir) ----------------
        run {
            val p = kop(wb, g, perusahaan, "Neraca Saldo", "Neraca Saldo", periode, listOf(9, 34, 15, 15, 15, 15, 15, 15), true)
            p.tulis(null to kepala, null to kepala, "Saldo Awal" to kepala, null to kepala, "Mutasi Periode" to kepala, null to kepala, "Saldo Akhir" to kepala, null to kepala)
            listOf(2, 4, 6).forEach { c -> p.sheet.addMergedRegion(CellRangeAddress(p.baris - 1, p.baris - 1, c, c + 1)) }
            p.tulis("Kode" to kepala, "Nama Akun" to kepala, "Debit" to kepalaAngka, "Kredit" to kepalaAngka, "Debit" to kepalaAngka, "Kredit" to kepalaAngka, "Debit" to kepalaAngka, "Kredit" to kepalaAngka)
            p.sheet.createFreezePane(2, p.baris)
            val mutasi = lj.jurnal.flatMap { it.baris }.groupBy { it.akun }
                .mapValues { (_, b) -> b.sumOf { it.debit } to b.sumOf { it.kredit } }
            val total = DoubleArray(6)
            for (a in (lj.saldoAwal.keys + mutasi.keys).toSortedSet()) {
                val awal = lj.saldoAwal[a] ?: 0.0
                val (md, mk) = mutasi[a] ?: (0.0 to 0.0)
                val akhir = awal + md - mk
                if (listOf(awal, md, mk, akhir).all { abs(it) < 0.005 }) continue
                val nilai = doubleArrayOf(maxOf(awal, 0.0), maxOf(-awal, 0.0), md, mk, maxOf(akhir, 0.0), maxOf(-akhir, 0.0))
                nilai.forEachIndexed { i, v -> total[i] += v }
                p.tulis(a to teks, nama(a) to teks, *nilai.map { it to angka }.toTypedArray())
            }
            val tot = g.dapat(Jenis.TOTAL, angka = true)
            p.tulis(null to null, "TOTAL" to g.dapat(Jenis.TOTAL), *total.map { it to tot }.toTypedArray())
            p.kosong()
            val seimbang = abs(total[4] - total[5]) < 1.0
            p.tulis(null to null, (if (seimbang) "Debit = Kredit (seimbang)" else "Debit tidak sama dengan Kredit, periksa jurnal") to g.dapat(if (seimbang) Jenis.CEK_OK else Jenis.CEK_GAGAL))
        }

        // ---------------- JURNAL UMUM ----------------
        run {
            val p = kop(wb, g, perusahaan, "Jurnal Umum", "Jurnal Umum", periode, listOf(16, 26, 18, 44, 9, 30, 15, 15), true)
            p.tulis("Tanggal" to kepala, "No. Jurnal" to kepala, "Referensi" to kepala, "Keterangan" to kepala, "Kode" to kepala, "Nama Akun" to kepala, "Debit" to kepalaAngka, "Kredit" to kepalaAngka)
            p.sheet.createFreezePane(0, p.baris)
            p.sheet.setAutoFilter(CellRangeAddress(p.baris - 1, p.baris - 1, 0, 7))
            p.sheet.setRepeatingRows(CellRangeAddress(p.baris - 1, p.baris - 1, -1, -1))
            var td = 0.0
            var tk = 0.0
            val tebal = g.dapat(Jenis.TEKS_TEBAL)
            for (j in lj.jurnal.sortedWith(compareBy({ it.jurnal.tanggal }, { it.jurnal.createdAt }))) {
                // Gaya akuntan: baris debit dulu, akun kredit menjorok ke kanan
                j.baris.sortedByDescending { it.debit }.forEachIndexed { i, b ->
                    td += b.debit
                    tk += b.kredit
                    val akunGaya = g.dapat(Jenis.BARIS, indent = if (b.kredit > 0) 2 else 0)
                    if (i == 0) p.tulis(tanggal(j.jurnal.tanggal) to teks, j.jurnal.id to tebal, j.jurnal.referensi to teks, j.jurnal.keterangan to teks, b.akun to teks, nama(b.akun) to akunGaya, b.debit to angka, b.kredit to angka)
                    else p.tulis(null to null, null to null, null to null, null to null, b.akun to teks, nama(b.akun) to akunGaya, b.debit to angka, b.kredit to angka)
                }
            }
            val tot = g.dapat(Jenis.TOTAL, angka = true)
            p.tulis(null to null, null to null, null to null, null to null, null to null, "TOTAL" to g.dapat(Jenis.TOTAL), td to tot, tk to tot)
        }

        // ---------------- BUKU BESAR ----------------
        run {
            val p = kop(wb, g, perusahaan, "Buku Besar", "Buku Besar", periode, listOf(16, 26, 50, 15, 15, 17), true)
            p.tulis("Tanggal" to kepala, "No. Jurnal" to kepala, "Keterangan" to kepala, "Debit" to kepalaAngka, "Kredit" to kepalaAngka, "Saldo" to kepalaAngka)
            p.sheet.createFreezePane(0, p.baris)
            p.sheet.setRepeatingRows(CellRangeAddress(p.baris - 1, p.baris - 1, -1, -1))
            val perAkun = lj.jurnal.flatMap { j -> j.baris.map { j.jurnal to it } }.groupBy { it.second.akun }
            for (akun in (perAkun.keys + lj.saldoAwal.keys).toSortedSet()) {
                var saldo = lj.saldoAwal[akun] ?: 0.0
                val baris = perAkun[akun].orEmpty().sortedWith(compareBy({ it.first.tanggal }, { it.first.createdAt }))
                if (baris.isEmpty() && abs(saldo) < 0.005) continue
                p.tulis("$akun  ${nama(akun)}" to kel, null to kel, null to kel, null to kel, null to kel, null to kel)
                p.sheet.addMergedRegion(CellRangeAddress(p.baris - 1, p.baris - 1, 0, 5))
                p.tulis(tanggal(lap.dari) to teks, null to null, "Saldo awal" to g.dapat(Jenis.KECIL), null to null, null to null, saldo to angka)
                var d = 0.0
                var k = 0.0
                for ((j, b) in baris) {
                    saldo += b.debit - b.kredit
                    d += b.debit
                    k += b.kredit
                    p.tulis(tanggal(j.tanggal) to teks, j.id to teks, j.keterangan to teks, b.debit to angka, b.kredit to angka, saldo to angka)
                }
                val sub = g.dapat(Jenis.SUBTOTAL, angka = true)
                p.tulis(null to null, null to null, "Saldo akhir" to g.dapat(Jenis.SUBTOTAL), d to sub, k to sub, saldo to sub)
                p.kosong()
            }
        }

        // ---------------- CEK KONSISTENSI ----------------
        run {
            val p = kop(wb, g, perusahaan, "Cek Konsistensi", "Pencocokan Jurnal dengan Data Operasional", perTanggal, listOf(34, 17, 17, 15, 11, 60), true)
            p.tulis("Pemeriksaan" to kepala, "Menurut Jurnal" to kepalaAngka, "Menurut Data" to kepalaAngka, "Selisih" to kepalaAngka, "Status" to kepala, "Catatan" to kepala)
            lj.cek.forEach {
                p.tulis(
                    it.nama to teks, it.menurutJurnal to angka, it.menurutData to angka, it.selisih to angka,
                    (if (it.cocok) "Cocok" else "Periksa") to g.dapat(if (it.cocok) Jenis.CEK_OK else Jenis.CEK_GAGAL), it.catatan to g.dapat(Jenis.KECIL)
                )
            }
        }
    }
}
