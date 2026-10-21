package com.gudangku.admin

import android.app.Application
import androidx.room.testing.MigrationTestHelper
import androidx.test.platform.app.InstrumentationRegistry
import com.gudangku.admin.data.local.AppDatabase
import org.junit.Assert.assertEquals
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(application = Application::class, sdk = [34])
class MigrationTest {

    @get:Rule
    val helper = MigrationTestHelper(InstrumentationRegistry.getInstrumentation(), AppDatabase::class.java)

    @Test
    fun migrate17To18KeepsDataAndRetiresFakeDraftStatus() {
        helper.createDatabase("mig.db", 17).apply {
            execSQL("INSERT INTO customers (id, namaCustomer, alamat, createdAt) VALUES ('C1', 'Toko A', '', 0)")
            execSQL(
                """INSERT INTO invoices (id, nomorInvoice, tanggal, customerId, subtotal, diskonPersen, diskonNominal, downPayment,
                   totalAkhir, statusPesanan, statusApproval, paymentTerms, remainingAmount, isCreditLocked, createdAt)
                   VALUES ('I1', 'INV/1', '2026-10-01', 'C1', 100, 0, 0, 0, 100, 'Draft', 'Disetujui', 'CASH', 100, 0, 0)"""
            )
            execSQL(
                """INSERT INTO cashflow_transactions (id, tanggal, timestamp, nominal, kategori, tipe, metodePembayaran, keterangan, statusApproval, createdAt)
                   VALUES ('T1', '2026-10-01', 0, 50, 'Penjualan', 'MASUK', 'Tunai', '', 'Disetujui', 0)"""
            )
            close()
        }

        val db = helper.runMigrationsAndValidate("mig.db", 18, true, AppDatabase.MIGRATION_17_18)

        // "Draft" lama = invoice yang stoknya sudah terpotong -> kini berstatus Diproses
        db.query("SELECT statusPesanan FROM invoices WHERE id = 'I1'").use {
            it.moveToFirst(); assertEquals("Diproses", it.getString(0))
        }
        db.query("SELECT COUNT(*) FROM cashflow_transactions WHERE hutangPiutangId IS NULL").use {
            it.moveToFirst(); assertEquals(1, it.getInt(0))
        }
    }

    @Test
    fun migrate18To19AddsArchiveFlagDefaultActive() {
        helper.createDatabase("mig19.db", 18).apply {
            execSQL("INSERT INTO products (kodeBarang, namaBarang, merk, material, bottomType, model, ukuran, warna, harga, stockQty, kategori, unit, reorderPoint, hargaBeli, hargaJual, isHargaBeliEstimasi, uomDusToPcs, updatedAt) VALUES ('CUP', 'Cup', 'I', 'PP', 'Flat', '-', '16oz', 'BENING', 0, 10, 'BODY', 'PCS', 0, 0, 0, 0, 1000, 0)")
            close()
        }
        val db = helper.runMigrationsAndValidate("mig19.db", 19, true, AppDatabase.MIGRATION_18_19)
        db.query("SELECT isArchived, stockQty FROM products WHERE kodeBarang = 'CUP'").use {
            it.moveToFirst(); assertEquals(0, it.getInt(0)); assertEquals(10, it.getInt(1))
        }
    }

    @Test
    fun migrate19To20AddsVendorAndInvoiceColumns() {
        helper.createDatabase("mig20.db", 19).apply {
            execSQL("INSERT INTO suppliers (id, nama, alamat, createdAt) VALUES ('S1', 'Vendor', '', 0)")
            close()
        }
        val db = helper.runMigrationsAndValidate("mig20.db", 20, true, AppDatabase.MIGRATION_19_20)
        db.query("SELECT terminHari FROM suppliers WHERE id = 'S1'").use {
            it.moveToFirst(); assertEquals(30, it.getInt(0))
        }
    }

    @Test
    fun migrate20To21AddsFifoCostColumn() {
        helper.createDatabase("mig21.db", 20).close()
        helper.runMigrationsAndValidate("mig21.db", 21, true, AppDatabase.MIGRATION_20_21)
    }

    @Test
    fun migrate21To22AddsAddressColumns() {
        helper.createDatabase("mig22.db", 21).close()
        helper.runMigrationsAndValidate("mig22.db", 22, true, AppDatabase.MIGRATION_21_22)
    }

    @Test
    fun migrate27To28MarksCurrentStockAsSynced() {
        helper.createDatabase("mig28.db", 27).apply {
            execSQL("INSERT INTO products (kodeBarang, namaBarang, merk, material, bottomType, model, ukuran, warna, harga, stockQty, kategori, unit, reorderPoint, hargaBeli, hargaJual, isHargaBeliEstimasi, uomDusToPcs, moq, isArchived, updatedAt) VALUES ('CUP', 'Cup', 'I', 'PP', 'Flat', '-', '16oz', 'BENING', 0, 750, 'BODY', 'PCS', 0, 0, 0, 0, 1000, 1000, 0, 0)")
            close()
        }
        val db = helper.runMigrationsAndValidate("mig28.db", 28, true, AppDatabase.MIGRATION_27_28)
        db.query("SELECT stokTersinkron FROM products WHERE kodeBarang = 'CUP'").use {
            it.moveToFirst(); assertEquals(750, it.getInt(0))
        }
    }

    @Test
    fun migrate36To37AddsProductionHoursColumns() {
        helper.createDatabase("mig37.db", 36).apply {
            execSQL("INSERT INTO production_tasks (id, nomorTask, kodeBarang, namaBarang, qtyTarget, deadlineTanggal, deadlineJam, urgency, isAutoMTO, status, orderIndex, createdAt) VALUES ('T1', 'PRD-1', 'CUP', 'Cup', 1000, '2026-10-21', '17:00', 'Sedang', 0, 'Menunggu', 0, 0)")
            close()
        }
        val db = helper.runMigrationsAndValidate("mig37.db", 37, true, AppDatabase.MIGRATION_36_37)
        db.query("SELECT logoBaru, qtyLebih FROM production_tasks WHERE id = 'T1'").use {
            it.moveToFirst(); assertEquals(1, it.getInt(0)); assertEquals(0, it.getInt(1))
        }
    }

    @Test
    fun migrate35To36AddsTargetMargin() {
        helper.createDatabase("mig36.db", 35).close()
        helper.runMigrationsAndValidate("mig36.db", 36, true, AppDatabase.MIGRATION_35_36)
    }

    @Test
    fun migrate34To35AddsCustomerHppAndCreditLimit() {
        helper.createDatabase("mig35.db", 34).apply {
            execSQL("INSERT INTO customers (id, namaCustomer, alamat, bolehTanpaDp, createdAt) VALUES ('C1', 'Toko', '', 0, 0)")
            close()
        }
        val db = helper.runMigrationsAndValidate("mig35.db", 35, true, AppDatabase.MIGRATION_34_35)
        db.query("SELECT batasKredit FROM customers WHERE id = 'C1'").use { it.moveToFirst(); assertEquals(0.0, it.getDouble(0), 0.0) }
    }

    @Test
    fun migrate33To34MarksApprovedOrdersAsShipped() {
        helper.createDatabase("mig34.db", 33).apply {
            execSQL("INSERT INTO customers (id, namaCustomer, alamat, bolehTanpaDp, createdAt) VALUES ('C1', 'Toko', '', 0, 0)")
            for ((id, approval) in listOf("I1" to "Disetujui", "I2" to "Menunggu Persetujuan")) execSQL(
                """INSERT INTO invoices (id, nomorInvoice, tanggal, customerId, subtotal, diskonPersen, diskonNominal, downPayment,
                   totalAkhir, statusPesanan, statusApproval, paymentTerms, remainingAmount, isCreditLocked, createdAt)
                   VALUES ('$id', 'INV/$id', '2026-10-01', 'C1', 100, 0, 0, 0, 100, 'Diproses', '$approval', 'CASH', 100, 0, 0)"""
            )
            close()
        }
        val db = helper.runMigrationsAndValidate("mig34.db", 34, true, AppDatabase.MIGRATION_33_34)
        db.query("SELECT id, tanggalKirim, accOwner FROM invoices ORDER BY id").use {
            it.moveToFirst(); assertEquals("2026-10-01", it.getString(1)); assertEquals(1, it.getInt(2)) // sudah dipotong & sah
            it.moveToNext(); assertEquals(null, it.getString(1)); assertEquals(0, it.getInt(2))         // belum disetujui
        }
    }

    @Test
    fun migrate32To33AddsProspects() {
        helper.createDatabase("mig33.db", 32).close()
        helper.runMigrationsAndValidate("mig33.db", 33, true, AppDatabase.MIGRATION_32_33)
    }

    @Test
    fun migrate31To32AddsPrintArea() {
        helper.createDatabase("mig32.db", 31).close()
        helper.runMigrationsAndValidate("mig32.db", 32, true, AppDatabase.MIGRATION_31_32)
    }

    @Test
    fun migrate30To31AddsMaxStock() {
        helper.createDatabase("mig31.db", 30).close()
        helper.runMigrationsAndValidate("mig31.db", 31, true, AppDatabase.MIGRATION_30_31)
    }

    @Test
    fun migrate29To30AddsOrderTagToJournalLines() {
        helper.createDatabase("mig30.db", 29).close()
        helper.runMigrationsAndValidate("mig30.db", 30, true, AppDatabase.MIGRATION_29_30)
    }

    @Test
    fun migrate28To29AddsJournalTables() {
        helper.createDatabase("mig29.db", 28).close()
        helper.runMigrationsAndValidate("mig29.db", 29, true, AppDatabase.MIGRATION_28_29)
    }

    @Test
    fun migrate26To27AddsMarketingColumns() {
        helper.createDatabase("mig27.db", 26).close()
        helper.runMigrationsAndValidate("mig27.db", 27, true, AppDatabase.MIGRATION_26_27)
    }

    @Test
    fun migrate25To26AddsSablonTariff() {
        helper.createDatabase("mig26.db", 25).close()
        helper.runMigrationsAndValidate("mig26.db", 26, true, AppDatabase.MIGRATION_25_26)
    }

    @Test
    fun migrate24To25AddsPoShippingCost() {
        helper.createDatabase("mig25.db", 24).close()
        helper.runMigrationsAndValidate("mig25.db", 25, true, AppDatabase.MIGRATION_24_25)
    }

    @Test
    fun migrate23To24AddsNoDpPermissionDefaultOff() {
        helper.createDatabase("mig24.db", 23).apply {
            execSQL("INSERT INTO customers (id, namaCustomer, alamat, createdAt) VALUES ('C1', 'Toko', '', 0)")
            close()
        }
        val db = helper.runMigrationsAndValidate("mig24.db", 24, true, AppDatabase.MIGRATION_23_24)
        db.query("SELECT bolehTanpaDp FROM customers WHERE id = 'C1'").use {
            it.moveToFirst(); assertEquals(0, it.getInt(0))
        }
    }

    @Test
    fun migrate22To23SetsMoqAndLidsHaveNone() {
        helper.createDatabase("mig23.db", 22).apply {
            execSQL("INSERT INTO products (kodeBarang, namaBarang, merk, material, bottomType, model, ukuran, warna, harga, stockQty, kategori, unit, reorderPoint, hargaBeli, hargaJual, isHargaBeliEstimasi, uomDusToPcs, isArchived, updatedAt) VALUES ('CUP', 'Cup', 'I', 'PP', 'Flat', '-', '16oz', 'BENING', 0, 10, 'BODY', 'PCS', 0, 0, 0, 0, 1000, 0, 0)")
            execSQL("INSERT INTO products (kodeBarang, namaBarang, merk, material, bottomType, model, ukuran, warna, harga, stockQty, kategori, unit, reorderPoint, hargaBeli, hargaJual, isHargaBeliEstimasi, uomDusToPcs, isArchived, updatedAt) VALUES ('LID', 'Tutup', 'I', 'PP', 'Flat', '-', '95mm', 'BENING', 0, 10, 'TUTUP', 'PCS', 0, 0, 0, 0, 1000, 0, 0)")
            close()
        }
        val db = helper.runMigrationsAndValidate("mig23.db", 23, true, AppDatabase.MIGRATION_22_23)
        db.query("SELECT kodeBarang, moq FROM products ORDER BY kodeBarang").use {
            it.moveToFirst(); assertEquals(1000, it.getInt(1)) // CUP
            it.moveToNext(); assertEquals(0, it.getInt(1))     // LID
        }
    }
}
