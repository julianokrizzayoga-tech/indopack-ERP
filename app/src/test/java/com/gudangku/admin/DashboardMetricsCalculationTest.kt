package com.gudangku.admin

import org.junit.Assert.assertEquals
import org.junit.Test

class DashboardMetricsCalculationTest {

    data class MockInvoice(val id: String, val totalAkhir: Double)
    data class MockPayment(val invoiceId: String, val jumlah: Double)
    data class MockCashflow(val tipe: String, val nominal: Double, val invoiceId: String?)
    data class MockHutangPiutang(val tipe: String, val status: String, val nominal: Double)
    data class MockProduct(val kodeBarang: String, val stockQty: Int, val hargaBeli: Double, val hargaJual: Double)
    data class MockInvoiceItem(val kodeBarang: String, val qty: Int, val hargaSatuan: Double)

    @Test
    fun testDashboard7MetricsFormulas() {
        // SAMPLE DATA (2-3 Invoices, beberapa Cashflow, Hutang Piutang, dan Master Barang)
        val invoices = listOf(
            MockInvoice(id = "INV-001", totalAkhir = 2_000_000.0),
            MockInvoice(id = "INV-002", totalAkhir = 3_500_000.0),
            MockInvoice(id = "INV-003", totalAkhir = 1_500_000.0)
        )

        val payments = listOf(
            MockPayment(invoiceId = "INV-001", jumlah = 2_000_000.0), // INV-001 lunas
            MockPayment(invoiceId = "INV-002", jumlah = 1_000_000.0)  // INV-002 DP 1 jt, sisa 2.5 jt
            // INV-003 belum dibayar, sisa 1.5 jt
        )

        val cashflows = listOf(
            MockCashflow(tipe = "MASUK", nominal = 2_000_000.0, invoiceId = "INV-001"),
            MockCashflow(tipe = "MASUK", nominal = 1_000_000.0, invoiceId = "INV-002"),
            MockCashflow(tipe = "MASUK", nominal = 500_000.0, invoiceId = null), // Non-invoice masuk
            MockCashflow(tipe = "KELUAR", nominal = 800_000.0, invoiceId = null), // Beli tinta
            MockCashflow(tipe = "KELUAR", nominal = 400_000.0, invoiceId = null)  // Logistik BBM
        )

        val hutangPiutangs = listOf(
            MockHutangPiutang(tipe = "PIUTANG", status = "Belum Lunas", nominal = 600_000.0),
            MockHutangPiutang(tipe = "PIUTANG", status = "Lunas", nominal = 200_000.0), // diabaikan
            MockHutangPiutang(tipe = "HUTANG", status = "Belum Lunas", nominal = 2_100_000.0),
            MockHutangPiutang(tipe = "HUTANG", status = "Lunas", nominal = 1_000_000.0) // diabaikan
        )

        val products = listOf(
            MockProduct(kodeBarang = "PP-22-OVAL", stockQty = 1_000, hargaBeli = 380.0, hargaJual = 500.0),
            MockProduct(kodeBarang = "PET-14-FLAT", stockQty = 500, hargaBeli = 420.0, hargaJual = 550.0),
            MockProduct(kodeBarang = "CAP-93-DOME", stockQty = 2_000, hargaBeli = 70.0, hargaJual = 100.0)
        )

        val invoiceItems = listOf(
            MockInvoiceItem(kodeBarang = "PP-22-OVAL", qty = 2_000, hargaSatuan = 500.0),
            MockInvoiceItem(kodeBarang = "PET-14-FLAT", qty = 3_500, hargaSatuan = 550.0)
        )

        // =========================================================================
        // EKSEKUSI FORMULA METRIK SESUAI KODE INDOPACK REPOSITORY
        // =========================================================================

        // 1. Total Uang Masuk (Invoice): SUM(totalAkhir) dari SEMUA invoice
        val m1_totalUangMasukInvoice = invoices.sumOf { it.totalAkhir }
        assertEquals(7_000_000.0, m1_totalUangMasukInvoice, 0.01)

        // 2. Total DP Real Masuk: SUM(nominal) dari semua Cashflow tipe MASUK yang invoiceId terisi
        val m2_totalDPRealMasuk = cashflows.filter { it.tipe == "MASUK" && !it.invoiceId.isNullOrBlank() }.sumOf { it.nominal }
        assertEquals(3_000_000.0, m2_totalDPRealMasuk, 0.01)

        // 3. Total Uang Keluar: SUM(nominal) dari semua Cashflow tipe KELUAR
        val m3_totalUangKeluar = cashflows.filter { it.tipe == "KELUAR" }.sumOf { it.nominal }
        assertEquals(1_200_000.0, m3_totalUangKeluar, 0.01)

        // 4. LABA (DP - Keluar): Metrik 2 - Metrik 3 (cash basis)
        val m4_labaCashBasis = m2_totalDPRealMasuk - m3_totalUangKeluar
        assertEquals(1_800_000.0, m4_labaCashBasis, 0.01)

        // 5. Total Piutang: Sisa tagihan dari invoice belum lunas + HutangPiutang manual PIUTANG belum lunas
        val paymentsByInv = payments.groupBy { it.invoiceId }
        val sisaPiutangInvoice = invoices.sumOf { inv ->
            val paid = paymentsByInv[inv.id]?.sumOf { it.jumlah } ?: 0.0
            (inv.totalAkhir - paid).coerceAtLeast(0.0)
        }
        val piutangManual = hutangPiutangs.filter { it.tipe == "PIUTANG" && it.status == "Belum Lunas" }.sumOf { it.nominal }
        val m5_totalPiutang = sisaPiutangInvoice + piutangManual
        assertEquals(4_000_000.0 + 600_000.0, m5_totalPiutang, 0.01)
        assertEquals(4_600_000.0, m5_totalPiutang, 0.01)

        // 6. Total Hutang: HutangPiutang manual tipe HUTANG yang belum lunas
        val m6_totalHutang = hutangPiutangs.filter { it.tipe == "HUTANG" && it.status == "Belum Lunas" }.sumOf { it.nominal }
        assertEquals(2_100_000.0, m6_totalHutang, 0.01)

        // 7. Nilai Stok Cup: SUM(stockQty x hargaBeli) dari seluruh master barang
        val m7_nilaiStokCup = products.sumOf { it.stockQty * it.hargaBeli }
        assertEquals((1000 * 380.0) + (500 * 420.0) + (2000 * 70.0), m7_nilaiStokCup, 0.01)
        assertEquals(730_000.0, m7_nilaiStokCup, 0.01)

        // 8. Laba Akrual (Margin HPP): SUM((hargaSatuan - hpp) x qty)
        val prodMap = products.associateBy { it.kodeBarang }
        val m8_labaAkrual = invoiceItems.sumOf { item ->
            val hpp = prodMap[item.kodeBarang]?.hargaBeli ?: 0.0
            (item.hargaSatuan - hpp) * item.qty
        }
        assertEquals(((500.0 - 380.0) * 2000) + ((550.0 - 420.0) * 3500), m8_labaAkrual, 0.01)
        assertEquals(240_000.0 + 455_000.0, m8_labaAkrual, 0.01)
        assertEquals(695_000.0, m8_labaAkrual, 0.01)
    }
}
