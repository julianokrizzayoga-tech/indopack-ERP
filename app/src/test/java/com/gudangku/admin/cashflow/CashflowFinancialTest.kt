package com.gudangku.admin.cashflow

import org.junit.Assert.*
import org.junit.Test

class CashflowFinancialTest {

    data class MockCashflow(
        val nominal: Double,
        val tipe: String, // MASUK, KELUAR
        val sumberDana: String
    )

    @Test
    fun testCashflowBalanceReconciliation() {
        val saldoAwal = 10_000_000.0

        val transactions = listOf(
            MockCashflow(5_000_000.0, "MASUK", "BCA"),  // DP Invoice
            MockCashflow(3_000_000.0, "MASUK", "Kas"),  // Pelunasan COD
            MockCashflow(4_000_000.0, "KELUAR", "BCA"), // Beli Bahan Baku PO
            MockCashflow(500_000.0, "KELUAR", "Kas")   // Bensin & Operasional
        )

        val totalMasuk = transactions.filter { it.tipe == "MASUK" }.sumOf { it.nominal }
        val totalKeluar = transactions.filter { it.tipe == "KELUAR" }.sumOf { it.nominal }
        val saldoAkhir = saldoAwal + totalMasuk - totalKeluar

        assertEquals(8_000_000.0, totalMasuk, 0.01)
        assertEquals(4_500_000.0, totalKeluar, 0.01)
        assertEquals(13_500_000.0, saldoAkhir, 0.01)

        // Saldo per Rekening
        val saldoBca = (saldoAwal) +
                transactions.filter { it.sumberDana == "BCA" && it.tipe == "MASUK" }.sumOf { it.nominal } -
                transactions.filter { it.sumberDana == "BCA" && it.tipe == "KELUAR" }.sumOf { it.nominal }
        assertEquals(11_000_000.0, saldoBca, 0.01)
    }

    @Test
    fun testCashBasisVsAccrualProfit() {
        // Omset Invoice Terbit: Rp 20.000.000 (Modal BOM: Rp 12.000.000)
        val totalOmsetAccrual = 20_000_000.0
        val totalHppModal = 12_000_000.0
        val bebanOperasional = 2_000_000.0

        // Accrual Profit = Omset - HPP - Beban
        val labaAccrual = totalOmsetAccrual - totalHppModal - bebanOperasional
        assertEquals(6_000_000.0, labaAccrual, 0.01)

        // Uang Kas Nyata yang Baru Diterima (DP + Pelunasan Tunai): Rp 10.000.000
        val totalUangMasukReal = 10_000_000.0
        val totalUangKeluarReal = 8_000_000.0 // Pengeluaran riil

        // Cash Basis Profit = Kas Masuk - Kas Keluar
        val labaCashBasis = totalUangMasukReal - totalUangKeluarReal
        assertEquals(2_000_000.0, labaCashBasis, 0.01)

        // Total Piutang yang masih tertahan di customer
        val sisaPiutang = totalOmsetAccrual - totalUangMasukReal
        assertEquals(10_000_000.0, sisaPiutang, 0.01)
    }
}
