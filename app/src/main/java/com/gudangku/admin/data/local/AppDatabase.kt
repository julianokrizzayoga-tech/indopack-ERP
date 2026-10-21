package com.gudangku.admin.data.local

import android.content.Context
import androidx.room.Database
import androidx.room.Room
import androidx.room.RoomDatabase
import androidx.room.migration.Migration
import androidx.sqlite.db.SupportSQLiteDatabase
import com.gudangku.admin.data.local.dao.*
import com.gudangku.admin.data.local.entities.*
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch

@Database(
    entities = [
        ProductEntity::class,
        StockMovementEntity::class,
        CustomerEntity::class,
        CustomerSpecialPriceEntity::class,
        InvoiceEntity::class,
        InvoiceItemEntity::class,
        PaymentEntity::class,
        SuratJalanEntity::class,
        ExpenseEntity::class,
        InitialBalanceEntity::class,
        CashflowTransactionEntity::class,
        CashflowCategoryEntity::class,
        HutangPiutangEntity::class,
        ProductionTaskEntity::class,
        ProductionTaskInvoiceCrossRef::class,
        SupplierEntity::class,
        PurchaseOrderEntity::class,
        PurchaseOrderItemEntity::class,
        MasterLookupEntity::class,
        CompanyProfileEntity::class,
        ActivityLogEntity::class,
        ReturBarangEntity::class,
        BankMutationEntity::class,
        PriceHistoryEntity::class,
        ProductBomEntity::class,
        StockBatchEntity::class,
        JurnalEntity::class,
        JurnalBarisEntity::class,
        ProspekEntity::class,
        HppCustomerEntity::class
    ],
    version = 37,
    exportSchema = true
)
abstract class AppDatabase : RoomDatabase() {
    abstract fun productDao(): ProductDao
    abstract fun stockMovementDao(): StockMovementDao
    abstract fun customerDao(): CustomerDao
    abstract fun customerSpecialPriceDao(): CustomerSpecialPriceDao
    abstract fun invoiceDao(): InvoiceDao
    abstract fun invoiceItemDao(): InvoiceItemDao
    abstract fun paymentDao(): PaymentDao
    abstract fun suratJalanDao(): SuratJalanDao
    abstract fun expenseDao(): ExpenseDao
    abstract fun initialBalanceDao(): InitialBalanceDao
    abstract fun cashflowTransactionDao(): CashflowTransactionDao
    abstract fun cashflowCategoryDao(): CashflowCategoryDao
    abstract fun hutangPiutangDao(): HutangPiutangDao
    abstract fun productionTaskDao(): ProductionTaskDao
    abstract fun supplierDao(): SupplierDao
    abstract fun purchaseOrderDao(): PurchaseOrderDao
    abstract fun masterLookupDao(): MasterLookupDao
    abstract fun companyProfileDao(): CompanyProfileDao
    abstract fun activityLogDao(): ActivityLogDao
    abstract fun returBarangDao(): ReturBarangDao
    abstract fun bankMutationDao(): BankMutationDao
    abstract fun priceHistoryDao(): PriceHistoryDao
    abstract fun productBomDao(): ProductBomDao
    abstract fun stockBatchDao(): StockBatchDao
    abstract fun jurnalDao(): JurnalDao
    abstract fun prospekDao(): ProspekDao
    abstract fun hppCustomerDao(): HppCustomerDao


    companion object {
        @Volatile
        private var INSTANCE: AppDatabase? = null

        val MIGRATION_1_2 = object : Migration(1, 2) {
            override fun migrate(db: SupportSQLiteDatabase) {
                db.execSQL("ALTER TABLE invoices ADD COLUMN deadlineTanggal TEXT")
            }
        }

        val MIGRATION_2_3 = object : Migration(2, 3) {
            override fun migrate(db: SupportSQLiteDatabase) {
                // 1. Kolom tambahan pada products
                db.execSQL("ALTER TABLE products ADD COLUMN reorderPoint INTEGER NOT NULL DEFAULT 1000")
                db.execSQL("ALTER TABLE products ADD COLUMN hargaBeli REAL NOT NULL DEFAULT 0.0")
                db.execSQL("ALTER TABLE products ADD COLUMN uomDusToPcs INTEGER NOT NULL DEFAULT 1000")

                // 2. Kolom tambahan pada stock_movements
                db.execSQL("ALTER TABLE stock_movements ADD COLUMN supplierId TEXT")
                db.execSQL("ALTER TABLE stock_movements ADD COLUMN invoiceId TEXT")
                db.execSQL("ALTER TABLE stock_movements ADD COLUMN kategoriKeluarManual TEXT")
                db.execSQL("ALTER TABLE stock_movements ADD COLUMN tujuanManual TEXT")
                db.execSQL("ALTER TABLE stock_movements ADD COLUMN hargaSatuan REAL NOT NULL DEFAULT 0.0")

                // 3. Kolom tambahan pada invoices & payments
                db.execSQL("ALTER TABLE invoices ADD COLUMN jamDibutuhkan TEXT DEFAULT '17:00'")
                db.execSQL("ALTER TABLE invoices ADD COLUMN downPayment REAL NOT NULL DEFAULT 0.0")
                db.execSQL("ALTER TABLE invoices ADD COLUMN invoicePdfPath TEXT")
                db.execSQL("ALTER TABLE payments ADD COLUMN buktiPath TEXT")

                // 4. Tabel baru
                db.execSQL("""
                    CREATE TABLE IF NOT EXISTS customer_special_prices (
                        id TEXT NOT NULL PRIMARY KEY,
                        customerId TEXT NOT NULL,
                        kodeBarang TEXT NOT NULL,
                        hargaKhusus REAL NOT NULL
                    )
                """.trimIndent())
                db.execSQL("CREATE UNIQUE INDEX IF NOT EXISTS index_customer_special_prices_customerId_kodeBarang ON customer_special_prices (customerId, kodeBarang)")

                db.execSQL("""
                    CREATE TABLE IF NOT EXISTS cashflow_transactions (
                        id TEXT NOT NULL PRIMARY KEY,
                        tanggal TEXT NOT NULL,
                        timestamp INTEGER NOT NULL,
                        nominal REAL NOT NULL,
                        kategori TEXT NOT NULL,
                        tipe TEXT NOT NULL,
                        metodePembayaran TEXT NOT NULL,
                        sumberDana TEXT,
                        keterangan TEXT NOT NULL,
                        buktiPath TEXT,
                        invoiceId TEXT,
                        statusApproval TEXT NOT NULL,
                        referensiTransaksi TEXT,
                        createdAt INTEGER NOT NULL
                    )
                """.trimIndent())
                db.execSQL("CREATE INDEX IF NOT EXISTS index_cashflow_transactions_tanggal ON cashflow_transactions (tanggal)")
                db.execSQL("CREATE INDEX IF NOT EXISTS index_cashflow_transactions_invoiceId ON cashflow_transactions (invoiceId)")

                db.execSQL("""
                    CREATE TABLE IF NOT EXISTS cashflow_categories (
                        id TEXT NOT NULL PRIMARY KEY,
                        nama TEXT NOT NULL,
                        tipe TEXT NOT NULL,
                        iconName TEXT NOT NULL
                    )
                """.trimIndent())

                db.execSQL("""
                    CREATE TABLE IF NOT EXISTS hutang_piutang (
                        id TEXT NOT NULL PRIMARY KEY,
                        tipe TEXT NOT NULL,
                        pihak TEXT NOT NULL,
                        keterangan TEXT NOT NULL,
                        nominal REAL NOT NULL,
                        tanggal TEXT NOT NULL,
                        jatuhTempo TEXT,
                        status TEXT NOT NULL,
                        createdAt INTEGER NOT NULL
                    )
                """.trimIndent())

                db.execSQL("""
                    CREATE TABLE IF NOT EXISTS production_tasks (
                        id TEXT NOT NULL PRIMARY KEY,
                        nomorTask TEXT NOT NULL,
                        kodeBarang TEXT NOT NULL,
                        namaBarang TEXT NOT NULL,
                        qtyTarget INTEGER NOT NULL,
                        deadlineTanggal TEXT NOT NULL,
                        deadlineJam TEXT NOT NULL,
                        urgency TEXT NOT NULL,
                        isAutoMTO INTEGER NOT NULL,
                        status TEXT NOT NULL,
                        catatan TEXT,
                        operator TEXT,
                        selesaiTimestamp INTEGER,
                        createdAt INTEGER NOT NULL
                    )
                """.trimIndent())
                db.execSQL("CREATE INDEX IF NOT EXISTS index_production_tasks_status ON production_tasks (status)")
                db.execSQL("CREATE INDEX IF NOT EXISTS index_production_tasks_urgency ON production_tasks (urgency)")
                db.execSQL("CREATE INDEX IF NOT EXISTS index_production_tasks_deadlineTanggal ON production_tasks (deadlineTanggal)")

                db.execSQL("""
                    CREATE TABLE IF NOT EXISTS production_task_invoices (
                        taskId TEXT NOT NULL,
                        invoiceId TEXT NOT NULL,
                        qtyDefisit INTEGER NOT NULL,
                        PRIMARY KEY(taskId, invoiceId)
                    )
                """.trimIndent())
                db.execSQL("CREATE INDEX IF NOT EXISTS index_production_task_invoices_invoiceId ON production_task_invoices (invoiceId)")

                db.execSQL("""
                    CREATE TABLE IF NOT EXISTS suppliers (
                        id TEXT NOT NULL PRIMARY KEY,
                        nama TEXT NOT NULL,
                        kontak TEXT,
                        alamat TEXT NOT NULL,
                        createdAt INTEGER NOT NULL
                    )
                """.trimIndent())

                db.execSQL("""
                    CREATE TABLE IF NOT EXISTS purchase_orders (
                        id TEXT NOT NULL PRIMARY KEY,
                        nomorPO TEXT NOT NULL,
                        supplierId TEXT NOT NULL,
                        tanggalPesan TEXT NOT NULL,
                        estimasiTerima TEXT,
                        status TEXT NOT NULL,
                        totalHarga REAL NOT NULL,
                        catatan TEXT,
                        diterimaTanggal TEXT,
                        createdAt INTEGER NOT NULL
                    )
                """.trimIndent())
                db.execSQL("CREATE UNIQUE INDEX IF NOT EXISTS index_purchase_orders_nomorPO ON purchase_orders (nomorPO)")
                db.execSQL("CREATE INDEX IF NOT EXISTS index_purchase_orders_supplierId ON purchase_orders (supplierId)")

                db.execSQL("""
                    CREATE TABLE IF NOT EXISTS purchase_order_items (
                        id TEXT NOT NULL PRIMARY KEY,
                        poId TEXT NOT NULL,
                        kodeBarang TEXT NOT NULL,
                        namaBarang TEXT NOT NULL,
                        qty INTEGER NOT NULL,
                        hargaSatuan REAL NOT NULL,
                        subtotal REAL NOT NULL
                    )
                """.trimIndent())
                db.execSQL("CREATE INDEX IF NOT EXISTS index_purchase_order_items_poId ON purchase_order_items (poId)")

                db.execSQL("""
                    CREATE TABLE IF NOT EXISTS master_lookups (
                        id INTEGER PRIMARY KEY AUTOINCREMENT NOT NULL,
                        kategori TEXT NOT NULL,
                        nama TEXT NOT NULL
                    )
                """.trimIndent())
                db.execSQL("CREATE UNIQUE INDEX IF NOT EXISTS index_master_lookups_kategori_nama ON master_lookups (kategori, nama)")

                db.execSQL("""
                    CREATE TABLE IF NOT EXISTS company_profile (
                        id INTEGER NOT NULL PRIMARY KEY,
                        namaPerusahaan TEXT NOT NULL,
                        tagline TEXT NOT NULL,
                        alamat TEXT NOT NULL,
                        telepon TEXT NOT NULL,
                        email TEXT NOT NULL,
                        namaBank TEXT NOT NULL,
                        atasNama TEXT NOT NULL,
                        nomorRekening TEXT NOT NULL,
                        thresholdPiutangHari INTEGER NOT NULL,
                        thresholdApprovalNominal REAL NOT NULL,
                        thresholdApprovalDiskonPersen REAL NOT NULL,
                        kapasitasProduksiPerHari INTEGER NOT NULL,
                        logoPath TEXT,
                        updatedAt INTEGER NOT NULL
                    )
                """.trimIndent())

                // Seed profil perusahaan awal & kategori default jika belum ada
                db.execSQL("""
                    INSERT OR IGNORE INTO company_profile (
                        id, namaPerusahaan, tagline, alamat, telepon, email,
                        namaBank, atasNama, nomorRekening, thresholdPiutangHari,
                        thresholdApprovalNominal, thresholdApprovalDiskonPersen, kapasitasProduksiPerHari,
                        logoPath, updatedAt
                    ) VALUES (
                        1, 'INDOPACK LESTARI',
                        'Distributor Kemasan Minuman, Sablon Cup & Packaging Custom',
                        'Jln Edelweis Blok KA No. 27 Bumi Indah Tahap 5, Sukamantri, Pasarkemis, Tangerang 15560',
                        '+62 812-8888-0000', 'order@indopacklestari.com',
                        'BANK BCA', 'ANDRIANSYAH', '0450940534',
                        7, 5000000.0, 15.0, 20000, NULL, 1780000000000
                    )
                """.trimIndent())

                // Kategori default kas
                db.execSQL("INSERT OR IGNORE INTO cashflow_categories (id, nama, tipe, iconName) VALUES ('CAT-01', 'Penjualan / Invoice', 'MASUK', 'point_of_sale')")
                db.execSQL("INSERT OR IGNORE INTO cashflow_categories (id, nama, tipe, iconName) VALUES ('CAT-02', 'Bahan Baku & Tinta', 'KELUAR', 'inventory_2')")
                db.execSQL("INSERT OR IGNORE INTO cashflow_categories (id, nama, tipe, iconName) VALUES ('CAT-03', 'Operasional Sablon', 'KELUAR', 'format_paint')")
                db.execSQL("INSERT OR IGNORE INTO cashflow_categories (id, nama, tipe, iconName) VALUES ('CAT-04', 'Gaji & Upah Karyawan', 'KELUAR', 'badge')")
                db.execSQL("INSERT OR IGNORE INTO cashflow_categories (id, nama, tipe, iconName) VALUES ('CAT-05', 'BBM & Logistik Kirim', 'KELUAR', 'local_shipping')")
                db.execSQL("INSERT OR IGNORE INTO cashflow_categories (id, nama, tipe, iconName) VALUES ('CAT-06', 'Listrik & Utilitas Pabrik', 'KELUAR', 'bolt')")
                db.execSQL("INSERT OR IGNORE INTO cashflow_categories (id, nama, tipe, iconName) VALUES ('CAT-07', 'Lain-lain', 'SEMUA', 'category')")
            }
        }

        val MIGRATION_3_4 = object : Migration(3, 4) {
            override fun migrate(db: SupportSQLiteDatabase) {
                // 1. Tabel Retur Barang (Fitur 1)
                db.execSQL("""
                    CREATE TABLE IF NOT EXISTS `retur_barang` (
                        `id` TEXT NOT NULL PRIMARY KEY,
                        `kodeBarang` TEXT NOT NULL,
                        `qty` INTEGER NOT NULL,
                        `tanggal` TEXT NOT NULL,
                        `alasan` TEXT NOT NULL,
                        `invoiceIdAsal` TEXT,
                        `status` TEXT NOT NULL,
                        `createdAt` INTEGER NOT NULL,
                        FOREIGN KEY(`kodeBarang`) REFERENCES `products`(`kodeBarang`) ON UPDATE NO ACTION ON DELETE CASCADE
                    )
                """.trimIndent())
                db.execSQL("CREATE INDEX IF NOT EXISTS `index_retur_barang_kodeBarang` ON `retur_barang` (`kodeBarang`)")
                db.execSQL("CREATE INDEX IF NOT EXISTS `index_retur_barang_tanggal` ON `retur_barang` (`tanggal`)")

                // 2. Kategori Cashflow 'Penjualan' (Fitur 3)
                db.execSQL("INSERT OR IGNORE INTO cashflow_categories (id, nama, tipe, iconName) VALUES ('CAT-01', 'Penjualan', 'MASUK', 'point_of_sale')")
                db.execSQL("UPDATE cashflow_categories SET nama = 'Penjualan' WHERE nama = 'Penjualan / Invoice'")
                db.execSQL("UPDATE cashflow_transactions SET kategori = 'Penjualan' WHERE kategori = 'Penjualan / Invoice'")
            }
        }

        val MIGRATION_4_5 = object : Migration(4, 5) {
            override fun migrate(db: SupportSQLiteDatabase) {
                // Tambah kolom hargaJual dan migrasikan data dari kolom harga lama
                db.execSQL("ALTER TABLE `products` ADD COLUMN `hargaJual` REAL NOT NULL DEFAULT 0.0")
                db.execSQL("UPDATE `products` SET `hargaJual` = `harga` WHERE `hargaJual` = 0.0")
                db.execSQL("UPDATE `products` SET `hargaBeli` = `harga` WHERE `hargaBeli` = 0.0")
            }
        }

        val MIGRATION_5_6 = object : Migration(5, 6) {
            override fun migrate(db: SupportSQLiteDatabase) {
                db.execSQL("ALTER TABLE `products` ADD COLUMN `isHargaBeliEstimasi` INTEGER NOT NULL DEFAULT 0")
                db.execSQL("UPDATE `products` SET `isHargaBeliEstimasi` = 1 WHERE `hargaBeli` = `hargaJual` OR `hargaBeli` <= 0")
            }
        }

        val MIGRATION_6_7 = object : Migration(6, 7) {
            override fun migrate(db: SupportSQLiteDatabase) {
                db.execSQL("""
                    CREATE TABLE IF NOT EXISTS `bank_mutations` (
                        `id` TEXT NOT NULL,
                        `tanggal` TEXT NOT NULL,
                        `nominal` REAL NOT NULL,
                        `keterangan` TEXT NOT NULL,
                        `isMatched` INTEGER NOT NULL DEFAULT 0,
                        `matchedTransactionId` TEXT,
                        PRIMARY KEY(`id`)
                    )
                """.trimIndent())
                db.execSQL("CREATE INDEX IF NOT EXISTS `index_bank_mutations_tanggal` ON `bank_mutations` (`tanggal`)")
                db.execSQL("CREATE INDEX IF NOT EXISTS `index_bank_mutations_isMatched` ON `bank_mutations` (`isMatched`)")

                // Seed KATEGORI in master_lookups
                db.execSQL("INSERT OR IGNORE INTO `master_lookups` (`kategori`, `nama`) VALUES ('KATEGORI', 'Body Wadah')")
                db.execSQL("INSERT OR IGNORE INTO `master_lookups` (`kategori`, `nama`) VALUES ('KATEGORI', 'Tutup Lid')")
            }
        }

        val MIGRATION_7_8 = object : Migration(7, 8) {
            override fun migrate(db: SupportSQLiteDatabase) {
                db.execSQL("ALTER TABLE `production_tasks` ADD COLUMN `alasanKendala` TEXT DEFAULT NULL")
            }
        }

        val MIGRATION_8_9 = object : Migration(8, 9) {
            override fun migrate(db: SupportSQLiteDatabase) {
                db.execSQL("ALTER TABLE `invoices` ADD COLUMN `statusApproval` TEXT NOT NULL DEFAULT 'Disetujui'")
                db.execSQL("ALTER TABLE `invoices` ADD COLUMN `alasanPenolakan` TEXT DEFAULT NULL")
                db.execSQL("ALTER TABLE `cashflow_transactions` ADD COLUMN `alasanPenolakan` TEXT DEFAULT NULL")
                db.execSQL("ALTER TABLE `production_tasks` ADD COLUMN `orderIndex` INTEGER NOT NULL DEFAULT 0")
            }
        }

        val MIGRATION_9_10 = object : Migration(9, 10) {
            override fun migrate(db: SupportSQLiteDatabase) {
                db.execSQL("ALTER TABLE `stock_movements` ADD COLUMN `fotoLampiranPath` TEXT DEFAULT NULL")
                db.execSQL("""
                    CREATE TABLE IF NOT EXISTS `price_history` (
                        `id` INTEGER PRIMARY KEY AUTOINCREMENT NOT NULL,
                        `kodeBarang` TEXT NOT NULL,
                        `jenis` TEXT NOT NULL,
                        `hargaLama` REAL NOT NULL,
                        `hargaBaru` REAL NOT NULL,
                        `tanggal` TEXT NOT NULL,
                        `sumber` TEXT NOT NULL,
                        FOREIGN KEY(`kodeBarang`) REFERENCES `products`(`kodeBarang`) ON UPDATE NO ACTION ON DELETE CASCADE
                    )
                """.trimIndent())
                db.execSQL("CREATE INDEX IF NOT EXISTS `index_price_history_kodeBarang` ON `price_history` (`kodeBarang`)")
                db.execSQL("CREATE INDEX IF NOT EXISTS `index_price_history_tanggal` ON `price_history` (`tanggal`)")
            }
        }

        val MIGRATION_10_11 = object : Migration(10, 11) {
            override fun migrate(db: SupportSQLiteDatabase) {
                db.execSQL("ALTER TABLE `production_tasks` ADD COLUMN `buktiFotoSelesai` TEXT DEFAULT NULL")
            }
        }

        val MIGRATION_11_12 = object : Migration(11, 12) {
            override fun migrate(db: SupportSQLiteDatabase) {
                db.execSQL("ALTER TABLE `invoices` ADD COLUMN `desainPath` TEXT DEFAULT NULL")
                db.execSQL("ALTER TABLE `production_tasks` ADD COLUMN `desainPath` TEXT DEFAULT NULL")
            }
        }

        val MIGRATION_12_13 = object : Migration(12, 13) {
            override fun migrate(db: SupportSQLiteDatabase) {
                db.execSQL("""
                    CREATE TABLE IF NOT EXISTS `product_boms` (
                        `kodeBarang` TEXT NOT NULL PRIMARY KEY,
                        `modalCup` REAL NOT NULL DEFAULT 0.0,
                        `modalTutup` REAL NOT NULL DEFAULT 0.0,
                        `modalSablon` REAL NOT NULL DEFAULT 0.0,
                        `feeMarketing` REAL NOT NULL DEFAULT 0.0,
                        `ongkirEst` REAL NOT NULL DEFAULT 0.0,
                        `diskon` REAL NOT NULL DEFAULT 0.0,
                        `totalHpp` REAL NOT NULL DEFAULT 0.0,
                        `catatan` TEXT,
                        `updatedAt` INTEGER NOT NULL DEFAULT 0,
                        FOREIGN KEY(`kodeBarang`) REFERENCES `products`(`kodeBarang`) ON UPDATE NO ACTION ON DELETE CASCADE
                    )
                """.trimIndent())
                db.execSQL("ALTER TABLE `invoice_items` ADD COLUMN `modalCup` REAL NOT NULL DEFAULT 0.0")
                db.execSQL("ALTER TABLE `invoice_items` ADD COLUMN `modalTutup` REAL NOT NULL DEFAULT 0.0")
                db.execSQL("ALTER TABLE `invoice_items` ADD COLUMN `modalSablon` REAL NOT NULL DEFAULT 0.0")
                db.execSQL("ALTER TABLE `invoice_items` ADD COLUMN `feeMarketing` REAL NOT NULL DEFAULT 0.0")
                db.execSQL("ALTER TABLE `invoice_items` ADD COLUMN `ongkirKirim` REAL NOT NULL DEFAULT 0.0")
                db.execSQL("ALTER TABLE `invoice_items` ADD COLUMN `diskonItem` REAL NOT NULL DEFAULT 0.0")
                db.execSQL("ALTER TABLE `invoice_items` ADD COLUMN `totalModalPerPcs` REAL NOT NULL DEFAULT 0.0")
            }
        }

        val MIGRATION_13_14 = object : Migration(13, 14) {
            override fun migrate(db: SupportSQLiteDatabase) {
                // 1. stock_batches table (FIFO)
                db.execSQL("""
                    CREATE TABLE IF NOT EXISTS `stock_batches` (
                        `id` TEXT NOT NULL PRIMARY KEY,
                        `kodeBarang` TEXT NOT NULL,
                        `tanggalMasuk` INTEGER NOT NULL DEFAULT 0,
                        `hargaBeliPabrik` REAL NOT NULL DEFAULT 0.0,
                        `qtyMasuk` INTEGER NOT NULL DEFAULT 0,
                        `qtyTersisa` INTEGER NOT NULL DEFAULT 0,
                        `noPoPabrik` TEXT,
                        `supplierId` TEXT,
                        `catatan` TEXT,
                        FOREIGN KEY(`kodeBarang`) REFERENCES `products`(`kodeBarang`) ON UPDATE NO ACTION ON DELETE CASCADE
                    )
                """.trimIndent())
                db.execSQL("CREATE INDEX IF NOT EXISTS `index_stock_batches_kodeBarang` ON `stock_batches` (`kodeBarang`)")
                db.execSQL("CREATE INDEX IF NOT EXISTS `index_stock_batches_tanggalMasuk` ON `stock_batches` (`tanggalMasuk`)")
                db.execSQL("CREATE INDEX IF NOT EXISTS `index_stock_batches_qtyTersisa` ON `stock_batches` (`qtyTersisa`)")

                // 2. invoices new columns (Tiered receivables & delivery)
                db.execSQL("ALTER TABLE `invoices` ADD COLUMN `paymentTerms` TEXT NOT NULL DEFAULT 'CASH'")
                db.execSQL("ALTER TABLE `invoices` ADD COLUMN `remainingAmount` REAL NOT NULL DEFAULT 0.0")
                db.execSQL("ALTER TABLE `invoices` ADD COLUMN `deliveryReceivedDate` INTEGER")
                db.execSQL("ALTER TABLE `invoices` ADD COLUMN `dueDate` INTEGER")
                db.execSQL("ALTER TABLE `invoices` ADD COLUMN `isCreditLocked` INTEGER NOT NULL DEFAULT 0")

                // 3. surat_jalan new columns (Sign-off & Photo Receipt)
                db.execSQL("ALTER TABLE `surat_jalan` ADD COLUMN `status` TEXT NOT NULL DEFAULT 'TERKIRIM'")
                db.execSQL("ALTER TABLE `surat_jalan` ADD COLUMN `buktiFotoPath` TEXT")
                db.execSQL("ALTER TABLE `surat_jalan` ADD COLUMN `diterimaTanggal` INTEGER")
            }
        }

        val MIGRATION_14_15 = object : Migration(14, 15) {
            override fun migrate(db: SupportSQLiteDatabase) {
                db.execSQL("ALTER TABLE `production_tasks` ADD COLUMN `mulaiTimestamp` INTEGER DEFAULT NULL")
            }
        }

        val MIGRATION_15_16 = object : Migration(15, 16) {
            override fun migrate(db: SupportSQLiteDatabase) {
                db.execSQL("ALTER TABLE `invoice_items` ADD COLUMN `warnaSablon2` TEXT DEFAULT NULL")
                db.execSQL("ALTER TABLE `invoice_items` ADD COLUMN `warnaTutup` TEXT DEFAULT NULL")
            }
        }

        val MIGRATION_16_17 = object : Migration(16, 17) {
            override fun migrate(db: SupportSQLiteDatabase) {
                db.execSQL("ALTER TABLE `invoice_items` ADD COLUMN `qtyTutup` INTEGER NOT NULL DEFAULT 0")
            }
        }

        val MIGRATION_17_18 = object : Migration(17, 18) {
            override fun migrate(db: SupportSQLiteDatabase) {
                db.execSQL("ALTER TABLE `cashflow_transactions` ADD COLUMN `hutangPiutangId` TEXT")
                db.execSQL("CREATE INDEX IF NOT EXISTS `index_cashflow_transactions_hutangPiutangId` ON `cashflow_transactions` (`hutangPiutangId`)")
                // "Draft" dulu berarti "belum dibayar" padahal stok sudah terpotong; draft sejati kini ditandai statusApproval = 'Draft'
                db.execSQL("UPDATE `invoices` SET `statusPesanan` = 'Diproses' WHERE `statusPesanan` = 'Draft' AND `statusApproval` != 'Draft'")
            }
        }

        val MIGRATION_18_19 = object : Migration(18, 19) {
            override fun migrate(db: SupportSQLiteDatabase) {
                db.execSQL("ALTER TABLE `products` ADD COLUMN `isArchived` INTEGER NOT NULL DEFAULT 0")
            }
        }

        val MIGRATION_19_20 = object : Migration(19, 20) {
            override fun migrate(db: SupportSQLiteDatabase) {
                db.execSQL("ALTER TABLE `suppliers` ADD COLUMN `pic` TEXT")
                db.execSQL("ALTER TABLE `suppliers` ADD COLUMN `npwp` TEXT")
                db.execSQL("ALTER TABLE `suppliers` ADD COLUMN `rekening` TEXT")
                db.execSQL("ALTER TABLE `suppliers` ADD COLUMN `terminHari` INTEGER NOT NULL DEFAULT 30")
                db.execSQL("ALTER TABLE `suppliers` ADD COLUMN `catatan` TEXT")
                db.execSQL("ALTER TABLE `hutang_piutang` ADD COLUMN `statusFaktur` TEXT")
                db.execSQL("ALTER TABLE `hutang_piutang` ADD COLUMN `nomorFaktur` TEXT")
                db.execSQL("ALTER TABLE `hutang_piutang` ADD COLUMN `tanggalFaktur` TEXT")
                db.execSQL("ALTER TABLE `hutang_piutang` ADD COLUMN `poId` TEXT")
            }
        }

        val MIGRATION_20_21 = object : Migration(20, 21) {
            override fun migrate(db: SupportSQLiteDatabase) {
                db.execSQL("ALTER TABLE `invoice_items` ADD COLUMN `hppFifoPerPcs` REAL NOT NULL DEFAULT 0.0")
            }
        }

        val MIGRATION_21_22 = object : Migration(21, 22) {
            override fun migrate(db: SupportSQLiteDatabase) {
                db.execSQL("ALTER TABLE `customers` ADD COLUMN `alamatLain` TEXT")
                db.execSQL("ALTER TABLE `invoices` ADD COLUMN `alamatKirim` TEXT")
            }
        }

        val MIGRATION_22_23 = object : Migration(22, 23) {
            override fun migrate(db: SupportSQLiteDatabase) {
                db.execSQL("ALTER TABLE `products` ADD COLUMN `moq` INTEGER NOT NULL DEFAULT 1000")
                // tutup tidak disablon -> tanpa MOQ
                db.execSQL("UPDATE `products` SET `moq` = 0 WHERE UPPER(`kategori`) = 'TUTUP'")
            }
        }

        val MIGRATION_23_24 = object : Migration(23, 24) {
            override fun migrate(db: SupportSQLiteDatabase) {
                db.execSQL("ALTER TABLE `customers` ADD COLUMN `bolehTanpaDp` INTEGER NOT NULL DEFAULT 0")
            }
        }

        val MIGRATION_24_25 = object : Migration(24, 25) {
            override fun migrate(db: SupportSQLiteDatabase) {
                db.execSQL("ALTER TABLE `purchase_orders` ADD COLUMN `ongkir` REAL NOT NULL DEFAULT 0.0")
            }
        }

        val MIGRATION_25_26 = object : Migration(25, 26) {
            override fun migrate(db: SupportSQLiteDatabase) {
                db.execSQL("ALTER TABLE `suppliers` ADD COLUMN `tarifSablonPerPcs` REAL NOT NULL DEFAULT 0.0")
            }
        }

        val MIGRATION_26_27 = object : Migration(26, 27) {
            override fun migrate(db: SupportSQLiteDatabase) {
                db.execSQL("ALTER TABLE `suppliers` ADD COLUMN `isMarketing` INTEGER NOT NULL DEFAULT 0")
                db.execSQL("ALTER TABLE `invoices` ADD COLUMN `marketing` TEXT")
            }
        }

        val MIGRATION_27_28 = object : Migration(27, 28) {
            override fun migrate(db: SupportSQLiteDatabase) {
                db.execSQL("ALTER TABLE `products` ADD COLUMN `stokTersinkron` INTEGER NOT NULL DEFAULT 0")
                // stok yang ada dianggap sudah sama dengan cloud, supaya tidak dikirim ulang sebagai tambahan
                db.execSQL("UPDATE `products` SET `stokTersinkron` = `stockQty`")
                db.execSQL("ALTER TABLE `retur_barang` ADD COLUMN `bisaDijual` INTEGER NOT NULL DEFAULT 1")
            }
        }

        val MIGRATION_28_29 = object : Migration(28, 29) {
            override fun migrate(db: SupportSQLiteDatabase) {
                db.execSQL("CREATE TABLE IF NOT EXISTS `jurnal` (`id` TEXT NOT NULL, `kunci` TEXT NOT NULL, `versi` INTEGER NOT NULL, `tanggal` TEXT NOT NULL, `referensi` TEXT NOT NULL, `keterangan` TEXT NOT NULL, `dibalikDari` TEXT, `sidikJari` TEXT NOT NULL, `createdAt` INTEGER NOT NULL, PRIMARY KEY(`id`))")
                db.execSQL("CREATE INDEX IF NOT EXISTS `index_jurnal_kunci` ON `jurnal` (`kunci`)")
                db.execSQL("CREATE TABLE IF NOT EXISTS `jurnal_baris` (`id` TEXT NOT NULL, `jurnalId` TEXT NOT NULL, `akun` TEXT NOT NULL, `debit` REAL NOT NULL, `kredit` REAL NOT NULL, PRIMARY KEY(`id`))")
                db.execSQL("CREATE INDEX IF NOT EXISTS `index_jurnal_baris_jurnalId` ON `jurnal_baris` (`jurnalId`)")
                db.execSQL("CREATE INDEX IF NOT EXISTS `index_jurnal_baris_akun` ON `jurnal_baris` (`akun`)")
            }
        }

        val MIGRATION_29_30 = object : Migration(29, 30) {
            override fun migrate(db: SupportSQLiteDatabase) {
                db.execSQL("ALTER TABLE `jurnal_baris` ADD COLUMN `pesanan` TEXT")
            }
        }

        val MIGRATION_30_31 = object : Migration(30, 31) {
            override fun migrate(db: SupportSQLiteDatabase) {
                db.execSQL("ALTER TABLE `products` ADD COLUMN `stokMaks` INTEGER NOT NULL DEFAULT 0")
            }
        }

        val MIGRATION_31_32 = object : Migration(31, 32) {
            override fun migrate(db: SupportSQLiteDatabase) {
                db.execSQL("ALTER TABLE `products` ADD COLUMN `areaCetak` TEXT")
                db.execSQL("ALTER TABLE `invoice_items` ADD COLUMN `ukuranLogo` TEXT")
            }
        }

        val MIGRATION_32_33 = object : Migration(32, 33) {
            override fun migrate(db: SupportSQLiteDatabase) {
                db.execSQL("CREATE TABLE IF NOT EXISTS `prospek` (`id` TEXT NOT NULL, `nama` TEXT NOT NULL, `wa` TEXT, `lokasi` TEXT, `sumber` TEXT NOT NULL, `tahap` TEXT NOT NULL, `catatan` TEXT, `followUp` TEXT, `customerId` TEXT, `createdAt` INTEGER NOT NULL, `updatedAt` INTEGER NOT NULL, PRIMARY KEY(`id`))")
            }
        }

        val MIGRATION_33_34 = object : Migration(33, 34) {
            override fun migrate(db: SupportSQLiteDatabase) {
                db.execSQL("ALTER TABLE `invoices` ADD COLUMN `tanggalKirim` TEXT")
                // Pesanan lama yang sudah disetujui stoknya sudah dipotong saat ACC: anggap sudah keluar di tanggal invoice,
                // supaya jurnal lama (termasuk periode yang sudah ditutup) tidak berubah
                db.execSQL("UPDATE `invoices` SET `tanggalKirim` = `tanggal` WHERE `statusApproval` = 'Disetujui'")
                // Pesanan lama yang sudah disetujui dianggap sah, supaya tidak muncul sebagai "Disetujui tanpa ACC Owner"
                db.execSQL("ALTER TABLE `invoices` ADD COLUMN `accOwner` INTEGER NOT NULL DEFAULT 0")
                db.execSQL("UPDATE `invoices` SET `accOwner` = 1 WHERE `statusApproval` = 'Disetujui'")
            }
        }

        val MIGRATION_34_35 = object : Migration(34, 35) {
            override fun migrate(db: SupportSQLiteDatabase) {
                db.execSQL("CREATE TABLE IF NOT EXISTS `hpp_customer` (`id` TEXT NOT NULL, `customerId` TEXT NOT NULL, `kodeBarang` TEXT NOT NULL, `kodeTutup` TEXT, `modalSablon` REAL NOT NULL, `feeMarketing` REAL NOT NULL, `ongkirKirim` REAL NOT NULL, `diskon` REAL NOT NULL, `hargaJual` REAL NOT NULL, `catatan` TEXT, `updatedAt` INTEGER NOT NULL, PRIMARY KEY(`id`))")
                db.execSQL("CREATE INDEX IF NOT EXISTS `index_hpp_customer_customerId` ON `hpp_customer` (`customerId`)")
                db.execSQL("ALTER TABLE `customers` ADD COLUMN `batasKredit` REAL NOT NULL DEFAULT 0")
            }
        }

        val MIGRATION_35_36 = object : Migration(35, 36) {
            override fun migrate(db: SupportSQLiteDatabase) {
                db.execSQL("ALTER TABLE `hpp_customer` ADD COLUMN `targetMargin` REAL NOT NULL DEFAULT 0")
            }
        }

        /** v3.6.0: kapasitas produksi dalam jam (screening + printing), lembur per tanggal, alasan telat/reject, sisa sablon. */
        val MIGRATION_36_37 = object : Migration(36, 37) {
            override fun migrate(db: SupportSQLiteDatabase) {
                db.execSQL("ALTER TABLE `production_tasks` ADD COLUMN `logoBaru` INTEGER NOT NULL DEFAULT 1")
                db.execSQL("ALTER TABLE `production_tasks` ADD COLUMN `alasanTelat` TEXT")
                db.execSQL("ALTER TABLE `production_tasks` ADD COLUMN `qtyReject` INTEGER NOT NULL DEFAULT 0")
                db.execSQL("ALTER TABLE `production_tasks` ADD COLUMN `alasanReject` TEXT")
                db.execSQL("ALTER TABLE `production_tasks` ADD COLUMN `qtyLebih` INTEGER NOT NULL DEFAULT 0")
                db.execSQL("ALTER TABLE `production_tasks` ADD COLUMN `qtyPakaiSisa` INTEGER NOT NULL DEFAULT 0")
                db.execSQL("ALTER TABLE `company_profile` ADD COLUMN `jamKerjaPerHari` REAL NOT NULL DEFAULT 10")
                db.execSQL("ALTER TABLE `company_profile` ADD COLUMN `jamKerjaKhusus` TEXT NOT NULL DEFAULT ''")
                db.execSQL("ALTER TABLE `company_profile` ADD COLUMN `jamScreenBaru` REAL NOT NULL DEFAULT 2")
                db.execSQL("ALTER TABLE `company_profile` ADD COLUMN `jamScreenAda` REAL NOT NULL DEFAULT 1")
                db.execSQL("ALTER TABLE `company_profile` ADD COLUMN `pcsPerJamCup` INTEGER NOT NULL DEFAULT 1000")
                db.execSQL("ALTER TABLE `company_profile` ADD COLUMN `pcsPerJamBowl` INTEGER NOT NULL DEFAULT 500")
                db.execSQL("ALTER TABLE `company_profile` ADD COLUMN `alasanTelat` TEXT NOT NULL DEFAULT ''")
                db.execSQL("ALTER TABLE `company_profile` ADD COLUMN `alasanReject` TEXT NOT NULL DEFAULT ''")
            }
        }

        fun getDatabase(context: Context): AppDatabase {
            return INSTANCE ?: synchronized(this) {
                val instance = Room.databaseBuilder(
                    context.applicationContext,
                    AppDatabase::class.java,
                    "indopack_gudang.db"
                )
                    .addMigrations(MIGRATION_1_2, MIGRATION_2_3, MIGRATION_3_4, MIGRATION_4_5, MIGRATION_5_6, MIGRATION_6_7, MIGRATION_7_8, MIGRATION_8_9, MIGRATION_9_10, MIGRATION_10_11, MIGRATION_11_12, MIGRATION_12_13, MIGRATION_13_14, MIGRATION_14_15, MIGRATION_15_16, MIGRATION_16_17, MIGRATION_17_18, MIGRATION_18_19, MIGRATION_19_20, MIGRATION_20_21, MIGRATION_21_22, MIGRATION_22_23, MIGRATION_23_24, MIGRATION_24_25, MIGRATION_25_26, MIGRATION_26_27, MIGRATION_27_28, MIGRATION_28_29, MIGRATION_29_30, MIGRATION_30_31, MIGRATION_31_32, MIGRATION_32_33, MIGRATION_33_34, MIGRATION_34_35, MIGRATION_35_36, MIGRATION_36_37)
                    .addCallback(DatabaseCallback(context))
                    .build()
                INSTANCE = instance
                instance
            }
        }


        private class DatabaseCallback(
            private val context: Context
        ) : RoomDatabase.Callback() {
            override fun onCreate(db: SupportSQLiteDatabase) {
                super.onCreate(db)
                CoroutineScope(Dispatchers.IO).launch {
                    INSTANCE?.let { database ->
                        populateDatabase(database)
                    }
                }
            }

            private suspend fun populateDatabase(database: AppDatabase) {
                // Mode Produksi Bersih: Tidak ada produk, pelanggan, atau transaksi dummy.
                // Database dimulai dalam keadaan bersih dan siap untuk input data riil pabrik.
                database.companyProfileDao().saveCompanyProfile(
                    CompanyProfileEntity(
                        id = 1,
                        namaPerusahaan = "INDOPACK LESTARI",
                        tagline = "Distributor Kemasan Minuman, Sablon Cup & Packaging Custom",
                        alamat = "Jln Edelweis Blok KA No. 27 Bumi Indah Tahap 5, Sukamantri, Pasarkemis, Tangerang 15560",
                        telepon = "+62 812-8888-0000",
                        email = "order@indopacklestari.com",
                        namaBank = "BANK BCA",
                        atasNama = "ANDRIANSYAH",
                        nomorRekening = "0450940534",
                        thresholdPiutangHari = 7,
                        thresholdApprovalNominal = 5000000.0,
                        thresholdApprovalDiskonPersen = 15.0,
                        kapasitasProduksiPerHari = 20000
                    )
                )

                // Master Lookups
                val materials = listOf("PP", "PET", "Paper", "Kraft")
                materials.forEach { database.masterLookupDao().insertLookup(MasterLookupEntity(kategori = "MATERIAL", nama = it)) }

                val colors = listOf("BENING", "PUTIH", "HITAM", "COKLAT", "FROSTED")
                colors.forEach { database.masterLookupDao().insertLookup(MasterLookupEntity(kategori = "WARNA", nama = it)) }

                val bottomTypes = listOf("Flat", "Oval", "U-Cup", "-")
                bottomTypes.forEach { database.masterLookupDao().insertLookup(MasterLookupEntity(kategori = "BOTTOM_TYPE", nama = it)) }

                val brands = listOf("Arthamas", "Polipack", "Indopack", "Starindo")
                brands.forEach { database.masterLookupDao().insertLookup(MasterLookupEntity(kategori = "MEREK", nama = it)) }

                val sizes = listOf("8 OZ", "12 OZ", "14 OZ", "16 OZ", "18 OZ", "20 OZ", "22 OZ", "90 MM", "92.5 MM", "93 MM")
                sizes.forEach { database.masterLookupDao().insertLookup(MasterLookupEntity(kategori = "UKURAN", nama = it)) }

                val productCategories = listOf("Body Wadah", "Tutup Lid")
                productCategories.forEach { database.masterLookupDao().insertLookup(MasterLookupEntity(kategori = "KATEGORI", nama = it)) }

                // Kategori Preset Cashflow
                val categories = listOf(
                    CashflowCategoryEntity("CAT-01", "Penjualan", "MASUK", "point_of_sale"),
                    CashflowCategoryEntity("CAT-02", "Bahan Baku & Tinta", "KELUAR", "inventory_2"),
                    CashflowCategoryEntity("CAT-03", "Operasional Sablon", "KELUAR", "format_paint"),
                    CashflowCategoryEntity("CAT-04", "Gaji & Upah Karyawan", "KELUAR", "badge"),
                    CashflowCategoryEntity("CAT-05", "BBM & Logistik Kirim", "KELUAR", "local_shipping"),
                    CashflowCategoryEntity("CAT-06", "Listrik & Utilitas Pabrik", "KELUAR", "bolt"),
                    CashflowCategoryEntity("CAT-07", "Lain-lain", "SEMUA", "category")
                )
                categories.forEach { database.cashflowCategoryDao().insertCategory(it) }

            }
        }
    }
}
