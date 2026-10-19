package com.gudangku.admin.utils

import org.apache.poi.ss.usermodel.DataFormatter
import org.apache.poi.ss.usermodel.WorkbookFactory
import java.io.InputStream

/**
 * Baca file mutasi rekening dari internet banking (CSV atau Excel) seperti impor rekening koran di Odoo.
 * Kolom dikenali dari judulnya: tanggal, keterangan, lalu nominal satu kolom (tanda CR/DB atau minus) atau
 * kolom debit & kredit terpisah. Format yang tidak dikenali menghasilkan daftar kosong, bukan data salah.
 */
object ImporMutasiBank {

    /** Satu baris mutasi. [masuk] = uang masuk ke rekening (kredit di rekening koran). */
    data class Baris(val tanggal: String, val nominal: Double, val masuk: Boolean, val keterangan: String)

    fun bacaFile(input: InputStream, namaFile: String): List<List<String>> =
        if (namaFile.endsWith(".csv", ignoreCase = true) || namaFile.endsWith(".txt", ignoreCase = true)) {
            val teks = input.bufferedReader().readText()
            val awal = teks.lineSequence().take(5).joinToString("")
            val pemisah = if (awal.count { it == ';' } > awal.count { it == ',' }) ';' else ','
            teks.lineSequence().filter { it.isNotBlank() }.map { pecahCsv(it, pemisah) }.toList()
        } else {
            val fmt = DataFormatter()
            WorkbookFactory.create(input).use { wb ->
                wb.getSheetAt(0).map { row -> (0 until row.lastCellNum.coerceAtLeast(0)).map { i -> row.getCell(i)?.let { fmt.formatCellValue(it) }.orEmpty().trim() } }
            }
        }

    private fun pecahCsv(baris: String, pemisah: Char): List<String> {
        val hasil = mutableListOf<String>()
        val sb = StringBuilder()
        var dalamKutip = false
        for (c in baris) when {
            c == '"' -> dalamKutip = !dalamKutip
            c == pemisah && !dalamKutip -> { hasil += sb.toString().trim(); sb.clear() }
            else -> sb.append(c)
        }
        hasil += sb.toString().trim()
        return hasil
    }

    fun bacaBaris(rows: List<List<String>>, tahunDefault: Int): List<Baris> {
        val iHeader = rows.indexOfFirst { r -> r.any { val k = it.lowercase(); k.contains("tanggal") || k.contains("tgl") || k == "date" } }
        if (iHeader < 0) return emptyList()
        val h = rows[iHeader].map { it.lowercase() }
        fun kolom(vararg kata: String) = h.indexOfFirst { judul -> kata.any { judul.contains(it) } }
        val cTanggal = kolom("tanggal", "tgl", "date")
        val cKet = kolom("keterangan", "deskripsi", "description", "uraian", "remark")
        val cDebit = kolom("debit", "debet", "keluar")
        val cKredit = kolom("kredit", "credit", "masuk")
        val cJumlah = kolom("jumlah", "nominal", "amount", "mutasi")
        if (cTanggal < 0 || (cJumlah < 0 && (cDebit < 0 || cKredit < 0))) return emptyList()

        return rows.drop(iHeader + 1).mapNotNull { r ->
            val tanggal = tanggalIso(r.getOrNull(cTanggal).orEmpty(), tahunDefault) ?: return@mapNotNull null
            val ket = r.getOrNull(cKet).orEmpty()
            val (nominal, masuk) = if (cJumlah < 0) {
                val k = angka(r.getOrNull(cKredit).orEmpty()) ?: 0.0
                val d = angka(r.getOrNull(cDebit).orEmpty()) ?: 0.0
                if (k > 0.0) k to true else d to false
            } else {
                val teks = r.getOrNull(cJumlah).orEmpty()
                val n = angka(teks) ?: return@mapNotNull null
                val keluar = teks.uppercase().contains("DB") || n < 0
                kotlin.math.abs(n) to !keluar
            }
            if (nominal <= 0.0) null else Baris(tanggal, nominal, masuk, ket)
        }
    }

    /** "1.250.000,00" / "1,250,000.00" / "1250000 CR" / "-50.000" -> angka */
    fun angka(s: String): Double? {
        var t = s.uppercase().replace("CR", "").replace("DB", "").replace("RP", "").replace(" ", "").trim()
        if (t.isEmpty()) return null
        val minus = t.startsWith("-") || (t.startsWith("(") && t.endsWith(")"))
        t = t.trim('-', '(', ')')
        val koma = t.lastIndexOf(','); val titik = t.lastIndexOf('.')
        t = when {
            koma > titik && t.length - koma == 3 -> t.replace(".", "").replace(',', '.')   // 1.250.000,00
            titik > koma && t.length - titik == 3 -> t.replace(",", "")                     // 1,250,000.00
            else -> t.replace(".", "").replace(",", "")                                      // 1.250.000 / 1,250,000
        }
        return t.toDoubleOrNull()?.let { if (minus) -it else it }
    }

    /** dd/MM/yyyy, dd-MM-yyyy, yyyy-MM-dd, atau dd/MM (tahun dari [tahunDefault], seperti rekening koran BCA). */
    fun tanggalIso(s: String, tahunDefault: Int): String? {
        val t = s.trim().removePrefix("'")
        Regex("""^(\d{4})-(\d{1,2})-(\d{1,2})""").find(t)?.let { m ->
            val (y, mo, d) = m.destructured; return "$y-${mo.padStart(2, '0')}-${d.padStart(2, '0')}"
        }
        Regex("""^(\d{1,2})[/-](\d{1,2})(?:[/-](\d{2,4}))?""").find(t)?.let { m ->
            val (d, mo, yRaw) = m.destructured
            if ((mo.toIntOrNull() ?: 0) !in 1..12) return null
            val y = when { yRaw.isEmpty() -> tahunDefault.toString(); yRaw.length == 2 -> "20$yRaw"; else -> yRaw }
            return "$y-${mo.padStart(2, '0')}-${d.padStart(2, '0')}"
        }
        return null
    }
}
