package com.gudangku.admin.utils

import android.content.Context
import com.gudangku.admin.data.local.entities.CompanyProfileEntity

/**
 * Template invoice yang bisa diatur dari Pengaturan > Pengaturan Invoice.
 * Disimpan di SharedPreferences; jika belum pernah diatur, dipakai nilai default
 * (data bank diambil dari profil perusahaan bila tersedia).
 */
data class InvoiceTemplate(
    val companyName: String,
    val invoiceTitle: String,
    val street: String,
    val cityPostal: String,
    val bankName: String,
    val accountHolder: String,
    val accountNumber: String,
    /** Satu catatan per baris. */
    val notes: String
) {
    val noteList: List<String> get() = notes.lines().map { it.trim() }.filter { it.isNotEmpty() }
}

object InvoiceTemplateSettings {
    private const val PREFS = "invoice_template_settings"

    const val DEFAULT_NOTES =
        "Pengerjaan akan dilakukan setelah Down Payment dikonfirmasi.\n" +
            "Pengerjaan akan dilakukan dalam waktu 3-4 hari.\n" +
            "Sisa tagihan harus dikirimkan setelah barang diterima."

    // Catatan default versi lama; kalau belum pernah diubah user, otomatis diganti versi baru
    private const val OLD_DEFAULT_NOTES =
        "Pengerjaan akan dilakukan setelah down payment dikonfirmasi.\n" +
            "Pengerjaan dilakukan setelah 3-4 hari."

    fun defaults(profile: CompanyProfileEntity? = null) = InvoiceTemplate(
        companyName = profile?.namaPerusahaan ?: "INDOPACK LESTARI",
        invoiceTitle = "PROFORMA INVOICE",
        street = "Jln Edelweis Blok KA No. 27 Bumi Indah Tahap 5",
        cityPostal = "Kelurahan Sukamantri, Pasarkemis, Kab. Tangerang 15560",
        bankName = profile?.namaBank ?: "BANK BCA",
        accountHolder = profile?.atasNama ?: "ANDRIANSYAH",
        accountNumber = profile?.nomorRekening ?: "0450940534",
        notes = DEFAULT_NOTES
    )

    fun load(context: Context, profile: CompanyProfileEntity? = null): InvoiceTemplate {
        val p = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val d = defaults(profile)
        // Rekening Utama (Pengaturan > Metode Pembayaran) yang tercetak sebagai tujuan transfer
        val utama = PaymentMethodStore.utama(context)?.takeIf { it.nomorRekening.isNotBlank() }
        return InvoiceTemplate(
            companyName = p.getString("companyName", d.companyName) ?: d.companyName,
            invoiceTitle = p.getString("invoiceTitle", d.invoiceTitle) ?: d.invoiceTitle,
            street = p.getString("street", d.street) ?: d.street,
            cityPostal = p.getString("cityPostal", d.cityPostal) ?: d.cityPostal,
            bankName = utama?.nama ?: p.getString("bankName", d.bankName) ?: d.bankName,
            accountHolder = utama?.atasNama?.takeIf { it.isNotBlank() } ?: p.getString("accountHolder", d.accountHolder) ?: d.accountHolder,
            accountNumber = utama?.nomorRekening ?: p.getString("accountNumber", d.accountNumber) ?: d.accountNumber,
            notes = (p.getString("notes", d.notes) ?: d.notes).let { if (it.trim() == OLD_DEFAULT_NOTES) d.notes else it }
        )
    }

    fun save(context: Context, t: InvoiceTemplate) {
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit()
            .putString("companyName", t.companyName.trim())
            .putString("invoiceTitle", t.invoiceTitle.trim())
            .putString("street", t.street.trim())
            .putString("cityPostal", t.cityPostal.trim())
            .putString("bankName", t.bankName.trim())
            .putString("accountHolder", t.accountHolder.trim())
            .putString("accountNumber", t.accountNumber.trim())
            .putString("notes", t.notes.trim())
            .apply()
    }

    fun reset(context: Context) {
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit().clear().apply()
    }
}
