package com.gudangku.admin.data.local.dao

import androidx.room.*
import com.gudangku.admin.data.local.entities.*
import kotlinx.coroutines.flow.Flow

/** Total kas yang sudah dibayarkan/diterima untuk satu catatan utang-piutang manual. */
data class HutangPiutangPaid(val id: String, val paid: Double)

// =========================================================================
// 1. PRODUCT & STOCK DAO
// =========================================================================

@Dao
interface ProductDao {
    // Daftar & pemilih barang tidak menampilkan arsip; getAllProducts() tetap lengkap untuk laporan/riwayat
    @Query("SELECT * FROM products WHERE isArchived = 0 ORDER BY kodeBarang ASC")
    fun getAllProductsFlow(): Flow<List<ProductEntity>>

    @Query("SELECT * FROM products WHERE isArchived = 1 ORDER BY kodeBarang ASC")
    fun getArchivedProductsFlow(): Flow<List<ProductEntity>>

    @Query("UPDATE products SET isArchived = :archived, updatedAt = :updatedAt WHERE kodeBarang = :kode")
    suspend fun setArchived(kode: String, archived: Boolean, updatedAt: Long = System.currentTimeMillis())

    @Query("SELECT * FROM products ORDER BY kodeBarang ASC")
    suspend fun getAllProducts(): List<ProductEntity>

    @Query("SELECT * FROM products WHERE kategori = :kategori AND isArchived = 0 ORDER BY kodeBarang ASC")
    fun getProductsByCategoryFlow(kategori: String): Flow<List<ProductEntity>>

    @Query("SELECT * FROM products WHERE isArchived = 0 AND (kodeBarang LIKE '%' || :query || '%' OR namaBarang LIKE '%' || :query || '%') ORDER BY kodeBarang ASC")
    fun searchProductsFlow(query: String): Flow<List<ProductEntity>>

    @Query("SELECT * FROM products WHERE kodeBarang = :kode LIMIT 1")
    suspend fun getProductByKode(kode: String): ProductEntity?

    @Query("SELECT * FROM products WHERE isArchived = 0 AND stockQty <= reorderPoint ORDER BY stockQty ASC")
    fun getLowStockProductsFlow(): Flow<List<ProductEntity>>

    @Query("SELECT * FROM products WHERE isArchived = 0 AND stockQty <= reorderPoint ORDER BY stockQty ASC")
    suspend fun getLowStockProducts(): List<ProductEntity>

    // Upsert (bukan REPLACE): REPLACE = DELETE+INSERT yang memicu ON DELETE CASCADE ke tabel anak
    @Upsert
    suspend fun insertProduct(product: ProductEntity)

    // Upsert (bukan REPLACE): REPLACE = DELETE+INSERT yang memicu ON DELETE CASCADE ke tabel anak
    @Upsert
    suspend fun insertProducts(products: List<ProductEntity>)

    @Update
    suspend fun updateProduct(product: ProductEntity)

    @Delete
    suspend fun deleteProduct(product: ProductEntity)

    @Query("UPDATE products SET stockQty = :newStock, updatedAt = :updatedAt WHERE kodeBarang = :kode")
    suspend fun updateStock(kode: String, newStock: Int, updatedAt: Long = System.currentTimeMillis())

    @Query("UPDATE products SET stokTersinkron = stokTersinkron + :delta WHERE kodeBarang = :kode")
    suspend fun tambahStokTersinkron(kode: String, delta: Int)

    @Query("UPDATE products SET hargaBeli = :hargaBeli, hargaJual = :hargaJual, isHargaBeliEstimasi = 0, updatedAt = :updatedAt WHERE kodeBarang = :kode")
    suspend fun updatePrices(kode: String, hargaBeli: Double, hargaJual: Double, updatedAt: Long = System.currentTimeMillis())

    @Query("SELECT COUNT(*) FROM products")
    suspend fun getCount(): Int

    @Query("SELECT COUNT(*) FROM products WHERE material = :material AND ukuran = :ukuran")
    suspend fun countByMaterialAndUkuran(material: String, ukuran: String): Int

    @Query("SELECT model FROM products WHERE material = :material AND ukuran = :ukuran AND kategori = :kategori")
    suspend fun getModelsByMaterialUkuranKategori(material: String, ukuran: String, kategori: String): List<String>
}

@Dao
interface StockMovementDao {
    @Query("SELECT * FROM stock_movements ORDER BY timestamp DESC")
    fun getAllMovementsFlow(): Flow<List<StockMovementEntity>>

    @Query("SELECT * FROM stock_movements WHERE kodeBarang = :kode ORDER BY timestamp DESC")
    fun getMovementsByProduct(kode: String): Flow<List<StockMovementEntity>>

    @Query("SELECT * FROM stock_movements WHERE tanggal >= :startDate AND tanggal <= :endDate ORDER BY timestamp ASC")
    suspend fun getMovementsInRange(startDate: String, endDate: String): List<StockMovementEntity>

    @Query("SELECT * FROM stock_movements ORDER BY timestamp ASC")
    suspend fun getAllMovements(): List<StockMovementEntity>

    @Query("SELECT * FROM stock_movements WHERE invoiceId = :invoiceId")
    suspend fun getMovementsByInvoice(invoiceId: String): List<StockMovementEntity>

    @Query("SELECT COUNT(*) FROM stock_movements WHERE kodeBarang = :kode")
    suspend fun countByProduct(kode: String): Int

    @Insert
    suspend fun insertMovement(movement: StockMovementEntity): Long

    @Insert
    suspend fun insertMovements(movements: List<StockMovementEntity>)

    @Query("DELETE FROM stock_movements WHERE invoiceId = :invoiceId")
    suspend fun deleteMovementsByInvoice(invoiceId: String)
}

// =========================================================================
// 2. CUSTOMER & HARGA KHUSUS DAO
// =========================================================================

@Dao
interface CustomerDao {
    @Query("SELECT * FROM customers ORDER BY namaCustomer ASC")
    fun getAllCustomersFlow(): Flow<List<CustomerEntity>>

    @Query("SELECT * FROM customers ORDER BY namaCustomer ASC")
    suspend fun getAllCustomers(): List<CustomerEntity>

    @Query("SELECT * FROM customers WHERE id = :id LIMIT 1")
    suspend fun getCustomerById(id: String): CustomerEntity?

    // Upsert (bukan REPLACE): REPLACE = DELETE+INSERT yang memicu ON DELETE CASCADE ke tabel anak
    @Upsert
    suspend fun insertCustomer(customer: CustomerEntity)

    // Upsert (bukan REPLACE): REPLACE = DELETE+INSERT yang memicu ON DELETE CASCADE ke tabel anak
    @Upsert
    suspend fun insertCustomers(customers: List<CustomerEntity>)

    @Update
    suspend fun updateCustomer(customer: CustomerEntity)

    @Delete
    suspend fun deleteCustomer(customer: CustomerEntity)

    @Query("SELECT COUNT(*) FROM customers")
    suspend fun getCount(): Int
}

@Dao
interface CustomerSpecialPriceDao {
    @Query("SELECT * FROM customer_special_prices WHERE customerId = :customerId")
    fun getSpecialPricesFlow(customerId: String): Flow<List<CustomerSpecialPriceEntity>>

    @Query("SELECT * FROM customer_special_prices WHERE customerId = :customerId AND kodeBarang = :kodeBarang LIMIT 1")
    suspend fun getSpecialPrice(customerId: String, kodeBarang: String): CustomerSpecialPriceEntity?

    @Insert(onConflict = OnConflictStrategy.REPLACE)
    suspend fun insertSpecialPrice(specialPrice: CustomerSpecialPriceEntity)

    @Delete
    suspend fun deleteSpecialPrice(specialPrice: CustomerSpecialPriceEntity)

    @Query("SELECT COUNT(*) FROM customer_special_prices WHERE kodeBarang = :kodeBarang")
    suspend fun countSpecialPricesByProduct(kodeBarang: String): Int
}

// =========================================================================
// 3. INVOICE, ITEMS, PAYMENT, SURAT JALAN DAO
// =========================================================================

@Dao
interface InvoiceDao {
    @Query("SELECT * FROM invoices ORDER BY createdAt DESC")
    fun getAllInvoicesFlow(): Flow<List<InvoiceEntity>>

    @Query("SELECT * FROM invoices ORDER BY createdAt DESC")
    suspend fun getAllInvoices(): List<InvoiceEntity>

    @Query("SELECT * FROM invoices WHERE id = :id LIMIT 1")
    suspend fun getInvoiceById(id: String): InvoiceEntity?

    @Query("SELECT * FROM invoices WHERE nomorInvoice = :nomor LIMIT 1")
    suspend fun getInvoiceByNomor(nomor: String): InvoiceEntity?

    // Upsert (bukan REPLACE): REPLACE = DELETE+INSERT yang memicu ON DELETE CASCADE ke tabel anak
    @Upsert
    suspend fun insertInvoice(invoice: InvoiceEntity)

    @Update
    suspend fun updateInvoice(invoice: InvoiceEntity)

    @Query("UPDATE invoices SET statusPesanan = :status WHERE id = :id")
    suspend fun updateOrderStatus(id: String, status: String)

    @Query("UPDATE invoices SET tanggalKirim = :tanggal WHERE id = :id")
    suspend fun setTanggalKirim(id: String, tanggal: String)

    @Query("UPDATE invoices SET accOwner = 1 WHERE id = :id")
    suspend fun setAccOwner(id: String)

    @Query("UPDATE invoices SET deadlineTanggal = :deadlineTanggal WHERE id = :id")
    suspend fun updateDeadline(id: String, deadlineTanggal: String?)

    @Query("UPDATE invoices SET invoicePdfPath = :path WHERE id = :id")
    suspend fun updatePdfPath(id: String, path: String)

    @Query("SELECT * FROM invoices WHERE tanggal >= :startDate AND tanggal <= :endDate ORDER BY createdAt ASC")
    suspend fun getInvoicesInRange(startDate: String, endDate: String): List<InvoiceEntity>

    @Query("SELECT * FROM invoices ORDER BY createdAt DESC LIMIT 1")
    suspend fun getLatestInvoice(): InvoiceEntity?

    @Query("SELECT nomorInvoice FROM invoices WHERE nomorInvoice LIKE :prefix || '%'")
    suspend fun getInvoiceNumbersWithPrefix(prefix: String): List<String>

    @Query("SELECT * FROM invoices WHERE statusApproval = 'Menunggu Persetujuan' ORDER BY createdAt DESC")
    fun getPendingApprovalInvoicesFlow(): Flow<List<InvoiceEntity>>

    @Query("UPDATE invoices SET statusApproval = :status, alasanPenolakan = :alasan WHERE id = :id")
    suspend fun updateApprovalStatus(id: String, status: String, alasan: String? = null)

    @Query("SELECT * FROM invoices WHERE customerId = :customerId ORDER BY createdAt DESC")
    fun getInvoicesByCustomerIdFlow(customerId: String): Flow<List<InvoiceEntity>>

    @Query("SELECT * FROM invoices WHERE customerId = :customerId ORDER BY createdAt DESC")
    suspend fun getInvoicesByCustomerId(customerId: String): List<InvoiceEntity>

    // Overdue = lewat jatuh tempo DAN masih ada sisa tagihan (dihitung dari payments, bukan statusPesanan/remainingAmount)
    @Query("""SELECT * FROM invoices WHERE customerId = :customerId AND dueDate IS NOT NULL AND dueDate < :currentTime
        AND statusPesanan NOT IN ('Batal', 'Dibatalkan') AND statusApproval != 'Ditolak'
        AND totalAkhir - IFNULL((SELECT SUM(p.jumlah) FROM payments p WHERE p.invoiceId = invoices.id), 0) > 0.5""")
    suspend fun getOverdueInvoicesByCustomer(customerId: String, currentTime: Long = System.currentTimeMillis()): List<InvoiceEntity>

    @Query("UPDATE invoices SET deliveryReceivedDate = :receivedDate, dueDate = :dueDate, statusPesanan = :status WHERE id = :id")
    suspend fun updateDeliveryAndDueDate(id: String, receivedDate: Long, dueDate: Long?, status: String)

    @Query("UPDATE invoices SET remainingAmount = :remaining WHERE id = :id")
    suspend fun updateRemainingAmount(id: String, remaining: Double)

    @Query("UPDATE invoices SET isCreditLocked = :isLocked WHERE customerId = :customerId")
    suspend fun updateCustomerCreditLock(customerId: String, isLocked: Boolean)

    @Delete
    suspend fun deleteInvoice(invoice: InvoiceEntity)
}


@Dao
interface InvoiceItemDao {
    @Query("SELECT * FROM invoice_items WHERE invoiceId = :invoiceId ORDER BY no ASC")
    suspend fun getItemsForInvoice(invoiceId: String): List<InvoiceItemEntity>

    @Query("SELECT * FROM invoice_items WHERE invoiceId = :invoiceId ORDER BY no ASC")
    fun getItemsForInvoiceFlow(invoiceId: String): Flow<List<InvoiceItemEntity>>

    @Query("SELECT * FROM invoice_items")
    suspend fun getAllItems(): List<InvoiceItemEntity>

    @Insert(onConflict = OnConflictStrategy.REPLACE)
    suspend fun insertItems(items: List<InvoiceItemEntity>)

    @Query("DELETE FROM invoice_items WHERE invoiceId = :invoiceId")
    suspend fun deleteItemsByInvoice(invoiceId: String)

    @Query("SELECT * FROM invoice_items WHERE id = :id LIMIT 1")
    suspend fun getItemById(id: String): InvoiceItemEntity?

    @Query("SELECT COUNT(*) FROM invoice_items WHERE kodeBarang = :kode")
    suspend fun countByProduct(kode: String): Int

    @Query("UPDATE invoice_items SET hppFifoPerPcs = :hpp WHERE id = :id")
    suspend fun updateHppFifo(id: String, hpp: Double)
}

@Dao
interface PaymentDao {
    @Query("SELECT * FROM payments WHERE invoiceId = :invoiceId ORDER BY createdAt ASC")
    fun getPaymentsForInvoiceFlow(invoiceId: String): Flow<List<PaymentEntity>>

    @Query("SELECT * FROM payments WHERE invoiceId = :invoiceId ORDER BY createdAt ASC")
    suspend fun getPaymentsForInvoice(invoiceId: String): List<PaymentEntity>

    @Query("SELECT * FROM payments ORDER BY createdAt DESC")
    fun getAllPaymentsFlow(): Flow<List<PaymentEntity>>

    @Query("SELECT * FROM payments ORDER BY createdAt DESC")
    suspend fun getAllPayments(): List<PaymentEntity>

    @Query("SELECT * FROM payments WHERE tanggal >= :startDate AND tanggal <= :endDate ORDER BY createdAt ASC")
    suspend fun getPaymentsInRange(startDate: String, endDate: String): List<PaymentEntity>

    @Insert(onConflict = OnConflictStrategy.REPLACE)
    suspend fun insertPayment(payment: PaymentEntity)

    @Delete
    suspend fun deletePayment(payment: PaymentEntity)
}

@Dao
interface SuratJalanDao {
    @Query("SELECT * FROM surat_jalan ORDER BY createdAt DESC")
    fun getAllSuratJalanFlow(): Flow<List<SuratJalanEntity>>

    @Query("SELECT * FROM surat_jalan ORDER BY createdAt DESC")
    suspend fun getAllSuratJalan(): List<SuratJalanEntity>

    @Query("SELECT * FROM surat_jalan WHERE invoiceId = :invoiceId LIMIT 1")
    suspend fun getSuratJalanByInvoiceId(invoiceId: String): SuratJalanEntity?

    @Query("SELECT * FROM surat_jalan WHERE id = :id LIMIT 1")
    suspend fun getSuratJalanById(id: String): SuratJalanEntity?

    @Insert(onConflict = OnConflictStrategy.REPLACE)
    suspend fun insertSuratJalan(suratJalan: SuratJalanEntity)

    @Update
    suspend fun updateSuratJalan(suratJalan: SuratJalanEntity)

    @Query("SELECT * FROM surat_jalan WHERE nomorSuratJalan = :nomor LIMIT 1")
    suspend fun getSuratJalanByNomor(nomor: String): SuratJalanEntity?

    @Query("SELECT * FROM surat_jalan ORDER BY createdAt DESC LIMIT 1")
    suspend fun getLatestSuratJalan(): SuratJalanEntity?

    @Query("UPDATE surat_jalan SET status = :status, buktiFotoPath = :buktiFoto, diterimaTanggal = :diterimaTanggal, namaPenerima = :namaPenerima WHERE id = :id")
    suspend fun updateDeliveryReceipt(id: String, status: String, buktiFoto: String?, diterimaTanggal: Long, namaPenerima: String?)
}

// =========================================================================
// 4. CASHFLOW MODERN & REKONSILIASI BANK DAO
// =========================================================================

@Dao
interface CashflowTransactionDao {
    @Query("SELECT * FROM cashflow_transactions ORDER BY tanggal DESC, timestamp DESC")
    fun getAllTransactionsFlow(): Flow<List<CashflowTransactionEntity>>

    @Query("SELECT * FROM cashflow_transactions WHERE tanggal >= :startDate AND tanggal <= :endDate ORDER BY tanggal ASC, timestamp ASC")
    fun getTransactionsInRangeFlow(startDate: String, endDate: String): Flow<List<CashflowTransactionEntity>>

    @Query("SELECT * FROM cashflow_transactions WHERE tanggal >= :startDate AND tanggal <= :endDate ORDER BY tanggal ASC, timestamp ASC")
    suspend fun getTransactionsInRange(startDate: String, endDate: String): List<CashflowTransactionEntity>

    @Query("SELECT * FROM cashflow_transactions WHERE invoiceId = :invoiceId LIMIT 1")
    suspend fun getTransactionByInvoiceId(invoiceId: String): CashflowTransactionEntity?

    @Query("SELECT * FROM cashflow_transactions WHERE statusApproval = 'Menunggu Persetujuan' OR statusApproval = 'PENDING' ORDER BY timestamp DESC")
    fun getPendingApprovalTransactionsFlow(): Flow<List<CashflowTransactionEntity>>

    @Query("SELECT COALESCE(SUM(nominal), 0) FROM cashflow_transactions WHERE tipe = 'KELUAR' AND kategori = :kategori AND referensiTransaksi = :referensi")
    suspend fun sumKeluarByKategoriRef(kategori: String, referensi: String): Double

    @Query("UPDATE cashflow_transactions SET statusApproval = :status, alasanPenolakan = :alasan WHERE id = :id")
    suspend fun updateApprovalStatus(id: String, status: String, alasan: String? = null)

    @Insert(onConflict = OnConflictStrategy.REPLACE)
    suspend fun insertTransaction(transaction: CashflowTransactionEntity)

    @Update
    suspend fun updateTransaction(transaction: CashflowTransactionEntity)

    @Delete
    suspend fun deleteTransaction(transaction: CashflowTransactionEntity)

    @Query("DELETE FROM cashflow_transactions WHERE invoiceId = :invoiceId")
    suspend fun deleteByInvoiceId(invoiceId: String)

    @Query("SELECT IFNULL(SUM(nominal), 0) FROM cashflow_transactions WHERE hutangPiutangId = :hutangPiutangId")
    suspend fun getPaidForHutangPiutang(hutangPiutangId: String): Double

    @Query("SELECT hutangPiutangId AS id, SUM(nominal) AS paid FROM cashflow_transactions WHERE hutangPiutangId IS NOT NULL GROUP BY hutangPiutangId")
    fun getHutangPiutangPaidFlow(): Flow<List<HutangPiutangPaid>>

    @Query("SELECT * FROM cashflow_transactions ORDER BY tanggal DESC, timestamp DESC")
    suspend fun getAllTransactions(): List<CashflowTransactionEntity>
}

@Dao
interface CashflowCategoryDao {
    @Query("SELECT * FROM cashflow_categories ORDER BY nama ASC")
    fun getAllCategoriesFlow(): Flow<List<CashflowCategoryEntity>>

    @Insert(onConflict = OnConflictStrategy.REPLACE)
    suspend fun insertCategory(category: CashflowCategoryEntity)

    @Delete
    suspend fun deleteCategory(category: CashflowCategoryEntity)
}

@Dao
interface HutangPiutangDao {
    @Query("SELECT * FROM hutang_piutang ORDER BY tanggal DESC")
    fun getAllHutangPiutangFlow(): Flow<List<HutangPiutangEntity>>

    @Query("SELECT * FROM hutang_piutang WHERE tipe = :tipe ORDER BY tanggal DESC")
    fun getHutangPiutangByTipeFlow(tipe: String): Flow<List<HutangPiutangEntity>>

    @Query("SELECT * FROM hutang_piutang WHERE tipe = 'PIUTANG' AND status = 'Belum Lunas'")
    suspend fun getActivePiutang(): List<HutangPiutangEntity>

    @Query("SELECT * FROM hutang_piutang WHERE tipe = 'HUTANG' AND status = 'Belum Lunas'")
    suspend fun getActiveHutang(): List<HutangPiutangEntity>

    @Insert(onConflict = OnConflictStrategy.REPLACE)
    suspend fun insertHutangPiutang(item: HutangPiutangEntity)

    @Update
    suspend fun updateHutangPiutang(item: HutangPiutangEntity)

    @Delete
    suspend fun deleteHutangPiutang(item: HutangPiutangEntity)

    @Query("SELECT * FROM hutang_piutang WHERE id = :id LIMIT 1")
    suspend fun getHutangPiutangById(id: String): HutangPiutangEntity?

    @Query("DELETE FROM hutang_piutang WHERE id = :id")
    suspend fun deleteHutangPiutangById(id: String)
}

@Dao
interface ExpenseDao {
    @Query("SELECT * FROM expenses ORDER BY tanggal DESC, createdAt DESC")
    fun getAllExpensesFlow(): Flow<List<ExpenseEntity>>

    @Query("SELECT * FROM expenses WHERE tanggal >= :startDate AND tanggal <= :endDate ORDER BY tanggal ASC")
    suspend fun getExpensesInRange(startDate: String, endDate: String): List<ExpenseEntity>

    @Query("SELECT * FROM expenses ORDER BY tanggal ASC")
    suspend fun getAllExpenses(): List<ExpenseEntity>

    @Insert(onConflict = OnConflictStrategy.REPLACE)
    suspend fun insertExpense(expense: ExpenseEntity)

    @Delete
    suspend fun deleteExpense(expense: ExpenseEntity)
}

@Dao
interface InitialBalanceDao {
    @Query("SELECT * FROM initial_balance WHERE id = 1 LIMIT 1")
    suspend fun getInitialBalance(): InitialBalanceEntity?

    @Query("SELECT * FROM initial_balance WHERE id = 1 LIMIT 1")
    fun getInitialBalanceFlow(): Flow<InitialBalanceEntity?>

    @Insert(onConflict = OnConflictStrategy.REPLACE)
    suspend fun setInitialBalance(initialBalance: InitialBalanceEntity)
}

// =========================================================================
// 5. PRODUCTION SCHEDULE & MAKE-TO-ORDER DAO
// =========================================================================

@Dao
interface ProductionTaskDao {
    @Query("SELECT * FROM production_tasks ORDER BY createdAt DESC")
    fun getAllTasksFlow(): Flow<List<ProductionTaskEntity>>

    @Query("SELECT * FROM production_tasks WHERE status != 'Selesai' ORDER BY deadlineTanggal ASC")
    fun getActiveTasksFlow(): Flow<List<ProductionTaskEntity>>

    @Query("SELECT * FROM production_tasks WHERE status != 'Selesai'")
    suspend fun getActiveTasks(): List<ProductionTaskEntity>

    @Query("SELECT * FROM production_tasks WHERE id = :id LIMIT 1")
    suspend fun getTaskById(id: String): ProductionTaskEntity?

    @Insert(onConflict = OnConflictStrategy.REPLACE)
    suspend fun insertTask(task: ProductionTaskEntity)

    @Update
    suspend fun updateTask(task: ProductionTaskEntity)

    @Query("UPDATE production_tasks SET orderIndex = :orderIndex WHERE id = :id")
    suspend fun updateTaskOrderIndex(id: String, orderIndex: Int)

    @Delete
    suspend fun deleteTask(task: ProductionTaskEntity)

    // Cross-ref MTO Invoices
    @Insert(onConflict = OnConflictStrategy.REPLACE)
    suspend fun insertTaskInvoiceRef(ref: ProductionTaskInvoiceCrossRef)

    @Query("SELECT invoiceId FROM production_task_invoices WHERE taskId = :taskId")
    suspend fun getInvoicesForTask(taskId: String): List<String>

    @Query("SELECT taskId FROM production_task_invoices WHERE invoiceId = :invoiceId")
    suspend fun getTasksForInvoice(invoiceId: String): List<String>

    @Query("SELECT * FROM production_task_invoices WHERE taskId = :taskId")
    suspend fun getTaskInvoiceRefs(taskId: String): List<ProductionTaskInvoiceCrossRef>

    @Query("SELECT * FROM production_tasks")
    suspend fun getAllTasks(): List<ProductionTaskEntity>

    @Query("SELECT * FROM production_task_invoices")
    suspend fun getAllTaskInvoiceRefs(): List<ProductionTaskInvoiceCrossRef>

    @Query("DELETE FROM production_task_invoices WHERE taskId = :taskId AND invoiceId = :invoiceId")
    suspend fun deleteTaskInvoiceRef(taskId: String, invoiceId: String)
}

// =========================================================================
// 6. PURCHASE ORDER & SUPPLIER DAO
// =========================================================================

@Dao
interface SupplierDao {
    @Query("SELECT * FROM suppliers ORDER BY nama ASC")
    fun getAllSuppliersFlow(): Flow<List<SupplierEntity>>

    @Query("SELECT * FROM suppliers ORDER BY nama ASC")
    suspend fun getAllSuppliers(): List<SupplierEntity>

    @Query("SELECT * FROM suppliers WHERE id = :id LIMIT 1")
    suspend fun getSupplierById(id: String): SupplierEntity?

    @Insert(onConflict = OnConflictStrategy.REPLACE)
    suspend fun insertSupplier(supplier: SupplierEntity)

    @Delete
    suspend fun deleteSupplier(supplier: SupplierEntity)
}

@Dao
interface PurchaseOrderDao {
    @Query("SELECT * FROM purchase_orders ORDER BY createdAt DESC")
    fun getAllPurchaseOrdersFlow(): Flow<List<PurchaseOrderEntity>>

    @Query("SELECT * FROM purchase_orders WHERE id = :id LIMIT 1")
    suspend fun getPOById(id: String): PurchaseOrderEntity?

    @Insert(onConflict = OnConflictStrategy.REPLACE)
    suspend fun insertPO(po: PurchaseOrderEntity)

    @Update
    suspend fun updatePO(po: PurchaseOrderEntity)

    @Insert(onConflict = OnConflictStrategy.REPLACE)
    suspend fun insertPOItems(items: List<PurchaseOrderItemEntity>)

    @Query("SELECT * FROM purchase_order_items WHERE poId = :poId")
    suspend fun getPOItems(poId: String): List<PurchaseOrderItemEntity>


    @Query("SELECT * FROM purchase_orders ORDER BY createdAt DESC")
    suspend fun getAllPurchaseOrders(): List<PurchaseOrderEntity>
}

// =========================================================================
// 7. MASTER LOOKUP & COMPANY PROFILE & AUDIT LOG DAO
// =========================================================================

@Dao
interface MasterLookupDao {
    @Query("SELECT * FROM master_lookups WHERE kategori = :kategori ORDER BY nama ASC")
    fun getLookupsByCategoryFlow(kategori: String): Flow<List<MasterLookupEntity>>

    @Query("SELECT * FROM master_lookups WHERE kategori = :kategori ORDER BY nama ASC")
    suspend fun getLookupsByCategory(kategori: String): List<MasterLookupEntity>

    @Insert(onConflict = OnConflictStrategy.IGNORE)
    suspend fun insertLookup(lookup: MasterLookupEntity): Long

    @Delete
    suspend fun deleteLookup(lookup: MasterLookupEntity)
}

@Dao
interface CompanyProfileDao {
    @Query("SELECT * FROM company_profile WHERE id = 1 LIMIT 1")
    suspend fun getCompanyProfile(): CompanyProfileEntity?

    @Query("SELECT * FROM company_profile WHERE id = 1 LIMIT 1")
    fun getCompanyProfileFlow(): Flow<CompanyProfileEntity?>

    @Insert(onConflict = OnConflictStrategy.REPLACE)
    suspend fun saveCompanyProfile(profile: CompanyProfileEntity)
}

@Dao
interface ActivityLogDao {
    @Query("SELECT * FROM activity_logs ORDER BY timestamp DESC")
    fun getAllLogsFlow(): Flow<List<ActivityLogEntity>>

    @Insert(onConflict = OnConflictStrategy.REPLACE)
    suspend fun insertLog(log: ActivityLogEntity)

    @Query("SELECT * FROM activity_logs ORDER BY timestamp DESC LIMIT :limit")
    suspend fun getRecentLogs(limit: Int = 20): List<ActivityLogEntity>

    /** Jumlah log bertipe [tipe] yang tanggalnya diawali [awalan] (misal "2026-10"). */
    @Query("SELECT COUNT(*) FROM activity_logs WHERE tipe = :tipe AND tanggal LIKE :awalan || '%'")
    suspend fun hitungLog(tipe: String, awalan: String): Int}

// =========================================================================
// 8. RETUR BARANG DAO
// =========================================================================

@Dao
interface ReturBarangDao {
    @Query("SELECT * FROM retur_barang ORDER BY createdAt DESC")
    fun getAllReturFlow(): Flow<List<ReturBarangEntity>>

    @Query("SELECT * FROM retur_barang WHERE status = :status ORDER BY createdAt DESC")
    fun getReturByStatusFlow(status: String): Flow<List<ReturBarangEntity>>

    @Query("SELECT * FROM retur_barang WHERE kodeBarang = :kodeBarang ORDER BY createdAt DESC")
    fun getReturByProductFlow(kodeBarang: String): Flow<List<ReturBarangEntity>>

    @Query("SELECT * FROM retur_barang WHERE id = :id LIMIT 1")
    suspend fun getReturById(id: String): ReturBarangEntity?

    @Insert(onConflict = OnConflictStrategy.REPLACE)
    suspend fun insertRetur(retur: ReturBarangEntity)

    @Update
    suspend fun updateRetur(retur: ReturBarangEntity)

    @Delete
    suspend fun deleteRetur(retur: ReturBarangEntity)
}

// =========================================================================
// 9. REKONSILIASI BANK (BANK MUTATIONS DAO)
// =========================================================================

@Dao
interface BankMutationDao {
    @Query("SELECT * FROM bank_mutations ORDER BY tanggal DESC")
    fun getAllMutationsFlow(): Flow<List<BankMutationEntity>>

    @Query("SELECT * FROM bank_mutations WHERE id = :id LIMIT 1")
    suspend fun getMutationById(id: String): BankMutationEntity?

    @Insert(onConflict = OnConflictStrategy.REPLACE)
    suspend fun insertMutation(mutation: BankMutationEntity)

    @Insert(onConflict = OnConflictStrategy.REPLACE)
    suspend fun insertMutations(mutations: List<BankMutationEntity>)

    @Update
    suspend fun updateMutation(mutation: BankMutationEntity)

    @Delete
    suspend fun deleteMutation(mutation: BankMutationEntity)

    @Query("DELETE FROM bank_mutations WHERE id = :id")
    suspend fun deleteMutationById(id: String)

    @Query("SELECT * FROM bank_mutations")
    suspend fun getAllMutations(): List<BankMutationEntity>
}

// =========================================================================
// 10. PRICE HISTORY DAO (AUDIT LOG PERUBAHAN HARGA)
// =========================================================================

@Dao
interface PriceHistoryDao {
    @Insert(onConflict = OnConflictStrategy.REPLACE)
    suspend fun insertHistory(item: PriceHistoryEntity): Long

    @Insert(onConflict = OnConflictStrategy.REPLACE)
    suspend fun insertHistories(items: List<PriceHistoryEntity>)

    @Query("SELECT * FROM price_history WHERE kodeBarang = :kodeBarang ORDER BY id DESC")
    fun getHistoryByProductFlow(kodeBarang: String): Flow<List<PriceHistoryEntity>>

    @Query("SELECT * FROM price_history ORDER BY id DESC")
    fun getAllHistoryFlow(): Flow<List<PriceHistoryEntity>>
}

// =========================================================================
// 11. BILL OF MATERIALS (BOM) DAO
// =========================================================================

@Dao
interface ProductBomDao {
    @Query("SELECT * FROM product_boms WHERE kodeBarang = :kodeBarang LIMIT 1")
    fun getBomByProductFlow(kodeBarang: String): Flow<ProductBomEntity?>

    @Query("SELECT * FROM product_boms WHERE kodeBarang = :kodeBarang LIMIT 1")
    suspend fun getBomByProduct(kodeBarang: String): ProductBomEntity?

    @Query("SELECT * FROM product_boms")
    fun getAllBomsFlow(): Flow<List<ProductBomEntity>>

    @Query("SELECT * FROM product_boms")
    suspend fun getAllBoms(): List<ProductBomEntity>

    @Insert(onConflict = OnConflictStrategy.REPLACE)
    suspend fun insertOrUpdateBom(bom: ProductBomEntity)

    @Delete
    suspend fun deleteBom(bom: ProductBomEntity)

    @Query("DELETE FROM product_boms WHERE kodeBarang = :kodeBarang")
    suspend fun deleteBomByKode(kodeBarang: String)
}

// =========================================================================
// 12. FIFO STOCK BATCH DAO
// =========================================================================

@Dao
interface StockBatchDao {
    @Query("SELECT * FROM stock_batches WHERE kodeBarang = :kodeBarang AND qtyTersisa > 0 ORDER BY tanggalMasuk ASC")
    suspend fun getAvailableBatchesFifo(kodeBarang: String): List<StockBatchEntity>

    @Query("SELECT * FROM stock_batches WHERE kodeBarang = :kodeBarang ORDER BY tanggalMasuk DESC")
    fun getBatchesForProductFlow(kodeBarang: String): Flow<List<StockBatchEntity>>

    @Query("SELECT * FROM stock_batches ORDER BY tanggalMasuk DESC")
    fun getAllBatchesFlow(): Flow<List<StockBatchEntity>>

    @Query("SELECT * FROM stock_batches WHERE id = :id LIMIT 1")
    suspend fun getBatchById(id: String): StockBatchEntity?

    @Insert(onConflict = OnConflictStrategy.REPLACE)
    suspend fun insertBatch(batch: StockBatchEntity)

    @Insert(onConflict = OnConflictStrategy.REPLACE)
    suspend fun insertBatches(batches: List<StockBatchEntity>)

    @Update
    suspend fun updateBatch(batch: StockBatchEntity)

    @Query("UPDATE stock_batches SET qtyTersisa = :newQty WHERE id = :id")
    suspend fun updateRemainingQty(id: String, newQty: Int)

    @Query("SELECT SUM(qtyTersisa) FROM stock_batches WHERE kodeBarang = :kodeBarang")
    suspend fun getTotalAvailableStock(kodeBarang: String): Int?

    @Query("DELETE FROM stock_batches WHERE id = :id")
    suspend fun deleteBatch(id: String)
}

@Dao
interface JurnalDao {
    /** HP yang punya riwayat mutasi stok = HP yang menjalankan ERP (mutasi stok tidak tersinkron). */
    @Query("SELECT EXISTS(SELECT 1 FROM stock_movements)")
    suspend fun adaMutasiStok(): Boolean

    @Insert(onConflict = OnConflictStrategy.IGNORE)
    suspend fun insertJurnal(jurnal: JurnalEntity)

    @Insert(onConflict = OnConflictStrategy.IGNORE)
    suspend fun insertBaris(baris: List<JurnalBarisEntity>)

    @Query("SELECT * FROM jurnal ORDER BY tanggal ASC, createdAt ASC")
    suspend fun getAllJurnal(): List<JurnalEntity>

    @Query("SELECT * FROM jurnal_baris")
    suspend fun getAllBaris(): List<JurnalBarisEntity>
}

@Dao
interface ProspekDao {
    @Query("SELECT * FROM prospek ORDER BY CASE WHEN followUp IS NULL THEN 1 ELSE 0 END, followUp ASC, updatedAt DESC")
    fun getAllFlow(): Flow<List<ProspekEntity>>

    @Query("SELECT * FROM prospek")
    suspend fun getAll(): List<ProspekEntity>

    @Insert(onConflict = OnConflictStrategy.REPLACE)
    suspend fun insert(prospek: ProspekEntity)

    @Query("DELETE FROM prospek WHERE id = :id")
    suspend fun deleteById(id: String)
}

@Dao
interface HppCustomerDao {
    @Query("SELECT * FROM hpp_customer WHERE customerId = :customerId ORDER BY kodeBarang")
    fun getByCustomerFlow(customerId: String): Flow<List<HppCustomerEntity>>

    @Query("SELECT * FROM hpp_customer WHERE customerId = :customerId")
    suspend fun getByCustomer(customerId: String): List<HppCustomerEntity>

    @Query("SELECT * FROM hpp_customer WHERE customerId = :customerId AND kodeBarang = :kodeBarang LIMIT 1")
    suspend fun get(customerId: String, kodeBarang: String): HppCustomerEntity?

    @Query("SELECT * FROM hpp_customer")
    suspend fun getAll(): List<HppCustomerEntity>

    @Query("SELECT customerId FROM hpp_customer GROUP BY customerId")
    fun customerIdsFlow(): Flow<List<String>>

    @Insert(onConflict = OnConflictStrategy.REPLACE)
    suspend fun upsert(hpp: HppCustomerEntity)

    @Query("DELETE FROM hpp_customer WHERE id = :id")
    suspend fun deleteById(id: String)
}
