package com.gudangku.admin

import com.gudangku.admin.utils.ImporMutasiBank
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class ImporMutasiBankTest {

    @Test
    fun readsBcaStyleCsvWithCrDbAndNoYear() {
        val csv = """
            Informasi Rekening - Mutasi Rekening
            Tanggal Transaksi,Keterangan,Cabang,Jumlah,Saldo
            '01/10,TRSF E-BANKING CR KOPI SENJA,0000,"1,250,000.00 CR","5,000,000.00"
            '02/10,BIAYA ADM,0000,"15,000.00 DB","4,985,000.00"
            Saldo Awal,,,,
        """.trimIndent()
        val baris = ImporMutasiBank.bacaBaris(ImporMutasiBank.bacaFile(csv.byteInputStream(), "mutasi.csv"), 2026)
        assertEquals(2, baris.size)
        assertEquals(ImporMutasiBank.Baris("2026-10-01", 1_250_000.0, true, "TRSF E-BANKING CR KOPI SENJA"), baris[0])
        assertEquals(ImporMutasiBank.Baris("2026-10-02", 15_000.0, false, "BIAYA ADM"), baris[1])
    }

    @Test
    fun readsSeparateDebitCreditColumnsWithIndonesianNumbers() {
        val rows = listOf(
            listOf("Tgl", "Uraian", "Debet", "Kredit"),
            listOf("05/10/2026", "Bayar Iqbal", "350.000,00", ""),
            listOf("06/10/2026", "DP Empat Coffee", "", "2.000.000,00")
        )
        val baris = ImporMutasiBank.bacaBaris(rows, 2026)
        assertEquals(listOf(false, true), baris.map { it.masuk })
        assertEquals(listOf(350_000.0, 2_000_000.0), baris.map { it.nominal })
    }

    @Test
    fun unknownFormatGivesNothingInsteadOfWrongData() {
        assertTrue(ImporMutasiBank.bacaBaris(listOf(listOf("a", "b"), listOf("1", "2")), 2026).isEmpty())
    }
}
