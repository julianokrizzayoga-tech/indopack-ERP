package com.gudangku.admin.ui.navigation

sealed class Screen(val route: String) {
    object Dashboard : Screen("dashboard")
    object Stock : Screen("stock")
    object ProductDetail : Screen("stock/product/{kode}") {
        fun createRoute(kode: String) = "stock/product/$kode"
    }
    object Restock : Screen("stock/restock")
    object Invoices : Screen("invoices")
    object CreateInvoice : Screen("invoices/create?reorderFrom={reorderFrom}&customerId={customerId}") {
        fun createRoute(reorderFrom: String? = null, customerId: String? = null): String {
            val params = mutableListOf<String>()
            if (!reorderFrom.isNullOrBlank()) params.add("reorderFrom=$reorderFrom")
            if (!customerId.isNullOrBlank()) params.add("customerId=$customerId")
            return if (params.isEmpty()) "invoices/create" else "invoices/create?${params.joinToString("&")}"
        }
    }
    object OrderDetail : Screen("invoices/{invoiceId}") {
        fun createRoute(invoiceId: String): String {
            val encoded = try {
                java.net.URLEncoder.encode(invoiceId.trim(), "UTF-8")
            } catch (_: Exception) {
                invoiceId.trim()
            }
            return "invoices/$encoded"
        }
    }
    object CustomerDetail : Screen("customers/{customerId}") {
        fun createRoute(customerId: String) = "customers/$customerId"
    }
    object CustomerList : Screen("customers")
    object Prospek : Screen("prospek")
    object UmurPiutang : Screen("umur_piutang")
    object RekonsiliasiBank : Screen("rekonsiliasi_bank")
    object AnalisisCustomer : Screen("analisis_customer")
    object CocokPembelian : Screen("cocok_pembelian")
    object StokLambat : Screen("stok_lambat")
    object LaporanProduksi : Screen("laporan_produksi")
    object HppCustomer : Screen("hpp_customer?customerId={customerId}") {
        fun createRoute(customerId: String?) = "hpp_customer" + (customerId?.let { "?customerId=$it" } ?: "")
    }
    object SuratJalan : Screen("surat_jalan")
    object ScanSuratJalan : Screen("stock/scan_surat_jalan")
    object CreateSuratJalan : Screen("surat_jalan/create/{invoiceId}") {
        fun createRoute(invoiceId: String): String {
            val encoded = try {
                java.net.URLEncoder.encode(invoiceId.trim(), "UTF-8")
            } catch (_: Exception) {
                invoiceId.trim()
            }
            return "surat_jalan/create/$encoded"
        }
    }
    object Cashflow : Screen("cashflow")
    object HutangPiutang : Screen("hutang_piutang")
    object Production : Screen("production")
    object Reports : Screen("reports")
    object ActivityLog : Screen("activity_log")
    object MasterListBom : Screen("masterlist/bom")
    object PendingApprovals : Screen("approvals")
    object Settings : Screen("settings")
    object InvoiceSettings : Screen("invoice_settings")
    object Onboarding : Screen("onboarding")
    object Login : Screen("login")
    object PrivacyPolicy : Screen("privacy_policy")
    object TermsOfUse : Screen("terms_of_use")
}

