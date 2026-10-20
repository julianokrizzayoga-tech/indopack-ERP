package com.gudangku.admin.ui.screens.stock

import android.app.Application
import android.net.Uri
import androidx.lifecycle.AndroidViewModel
import androidx.lifecycle.viewModelScope
import com.gudangku.admin.GudangKuApp
import com.gudangku.admin.data.local.entities.*
import com.gudangku.admin.data.repository.RestockResult
import com.gudangku.admin.utils.ExcelService
import com.gudangku.admin.utils.PriceUpdateItemPreview
import com.gudangku.admin.utils.PriceUpdateParseResult
import kotlinx.coroutines.flow.*
import kotlinx.coroutines.launch

/** Kategori semu di filter daftar barang untuk melihat & memulihkan barang yang diarsip. */
const val CATEGORY_ARSIP = "ARSIP"

class StockViewModel(application: Application) : AndroidViewModel(application) {
    private val repository = (application as GudangKuApp).repository
    private val context = application.applicationContext

    // Retur Barang
    val returList: StateFlow<List<ReturBarangEntity>> = repository.getAllReturFlow()
        .stateIn(viewModelScope, SharingStarted.WhileSubscribed(5000), emptyList())

    val allInvoices: StateFlow<List<InvoiceEntity>> = repository.getAllInvoicesFlow()
        .stateIn(viewModelScope, SharingStarted.WhileSubscribed(5000), emptyList())

    private val _searchQuery = MutableStateFlow("")
    val searchQuery: StateFlow<String> = _searchQuery.asStateFlow()

    private val _selectedCategory = MutableStateFlow("ALL") // ALL, BODY, TUTUP
    val selectedCategory: StateFlow<String> = _selectedCategory.asStateFlow()

    init {
        viewModelScope.launch {
            repository.ensureDefaultCategories()
        }
    }

    val products: StateFlow<List<ProductEntity>> = combine(
        repository.getAllProductsFlow(),
        repository.getArchivedProductsFlow(),
        _searchQuery,
        _selectedCategory
    ) { active, archived, query, category ->
        val list = if (category == CATEGORY_ARSIP) archived else active
        list.filter { item ->
            val matchQuery = query.isEmpty() ||
                    item.kodeBarang.contains(query, ignoreCase = true) ||
                    item.namaBarang.contains(query, ignoreCase = true) ||
                    item.merk.contains(query, ignoreCase = true)
            val matchCat = when {
                category == "ALL" || category == CATEGORY_ARSIP -> true
                item.kategori.equals(category, ignoreCase = true) -> true
                (category.contains("Body", ignoreCase = true) || category.contains("Wadah", ignoreCase = true)) &&
                        (item.kategori.contains("BODY", ignoreCase = true) || item.kategori.contains("Wadah", ignoreCase = true)) -> true
                (category.contains("Tutup", ignoreCase = true) || category.contains("Lid", ignoreCase = true)) &&
                        (item.kategori.contains("TUTUP", ignoreCase = true) || item.kategori.contains("Lid", ignoreCase = true)) -> true
                else -> false
            }
            matchQuery && matchCat
        }
    }.stateIn(viewModelScope, SharingStarted.WhileSubscribed(5000), emptyList())

    // Semua mutasi lintas produk (dipakai untuk export Barang Keluar / rekap)
    val allMovements: StateFlow<List<StockMovementEntity>> = repository.getAllStockMovementsFlow()
        .stateIn(viewModelScope, SharingStarted.WhileSubscribed(5000), emptyList())

    // Semua data supplier
    val allSuppliers: StateFlow<List<SupplierEntity>> = repository.getAllSuppliersFlow()
        .stateIn(viewModelScope, SharingStarted.WhileSubscribed(5000), emptyList())

    // Product Detail
    private val _currentProduct = MutableStateFlow<ProductEntity?>(null)
    val currentProduct: StateFlow<ProductEntity?> = _currentProduct.asStateFlow()

    private val _stockMovements = MutableStateFlow<List<StockMovementEntity>>(emptyList())
    val stockMovements: StateFlow<List<StockMovementEntity>> = _stockMovements.asStateFlow()

    // Restock Excel import state
    private val _restockResult = MutableStateFlow<RestockResult?>(null)
    val restockResult: StateFlow<RestockResult?> = _restockResult.asStateFlow()

    private val _isImporting = MutableStateFlow(false)
    val isImporting: StateFlow<Boolean> = _isImporting.asStateFlow()

    fun setSearchQuery(q: String) { _searchQuery.value = q }
    fun setCategory(cat: String) { _selectedCategory.value = cat }

    fun loadProductDetail(kode: String) {
        viewModelScope.launch {
            _currentProduct.value = repository.getProductByKode(kode)
            repository.getStockMovementsByProduct(kode).collect { movements ->
                _stockMovements.value = movements
            }
        }
    }

    fun saveProduct(product: ProductEntity, isNew: Boolean, onDone: () -> Unit) {
        viewModelScope.launch {
            try {
                repository.saveProduct(product, isNew)
                if (_currentProduct.value?.kodeBarang == product.kodeBarang) {
                    _currentProduct.value = repository.getProductByKode(product.kodeBarang) ?: product
                }
                onDone()
            } catch (e: Exception) {
                notify(e.message ?: "Gagal menyimpan barang")
            }
        }
    }

    fun deleteProduct(product: ProductEntity, onDone: () -> Unit) {
        viewModelScope.launch {
            try {
                val archived = repository.deleteProduct(product)
                notify(
                    if (archived) "${product.namaBarang} diarsip. Riwayatnya tetap tersimpan; pulihkan dari kategori Barang Diarsip."
                    else "${product.namaBarang} dihapus."
                )
                onDone()
            } catch (e: Exception) {
                notify(e.message ?: "Gagal menghapus barang")
            }
        }
    }

    fun restoreProduct(product: ProductEntity, onDone: () -> Unit = {}) {
        viewModelScope.launch {
            repository.restoreProduct(product.kodeBarang)
            notify("${product.namaBarang} dipulihkan.")
            onDone()
        }
    }

    private fun notify(message: String) {
        android.widget.Toast.makeText(getApplication(), message, android.widget.Toast.LENGTH_LONG).show()
    }

    fun importMasterProductsBatch(
        newProducts: List<ProductEntity>,
        updatedProducts: List<ProductEntity>,
        onDone: (Int, Int) -> Unit
    ) {
        viewModelScope.launch {
            var inserted = 0
            var updated = 0
            val gagal = mutableListOf<String>()
            for (prod in newProducts) {
                try { repository.saveProduct(prod, isNew = true); inserted++ } catch (e: Exception) { gagal += prod.kodeBarang }
            }
            for (prod in updatedProducts) {
                try { repository.saveProduct(prod, isNew = false); updated++ } catch (e: Exception) { gagal += prod.kodeBarang }
            }
            if (gagal.isNotEmpty()) notify("${gagal.size} baris dilewati karena kodenya bentrok: ${gagal.take(5).joinToString()}")
            onDone(inserted, updated)
        }
    }

    // Price Update Excel Import State
    private val _priceUpdateParseResult = MutableStateFlow<PriceUpdateParseResult?>(null)
    val priceUpdateParseResult: StateFlow<PriceUpdateParseResult?> = _priceUpdateParseResult.asStateFlow()

    private val _isPriceUpdating = MutableStateFlow(false)
    val isPriceUpdating: StateFlow<Boolean> = _isPriceUpdating.asStateFlow()

    suspend fun bandingHargaSupplier(kodeBarang: String) = repository.bandingHargaSupplier(kodeBarang)

    fun getPriceHistory(kodeBarang: String): Flow<List<PriceHistoryEntity>> =
        repository.getPriceHistoryByProductFlow(kodeBarang)

    suspend fun getCustomerSpecialPriceCount(kodeBarang: String): Int =
        repository.countCustomerSpecialPricesForProduct(kodeBarang)

    fun updateProductPricesQuick(
        kodeBarang: String,
        hargaBeli: Double,
        hargaJual: Double,
        onSuccess: () -> Unit,
        onError: (String) -> Unit
    ) {
        viewModelScope.launch {
            try {
                repository.updateProductPricesQuick(kodeBarang, hargaBeli, hargaJual, "MANUAL")
                if (_currentProduct.value?.kodeBarang == kodeBarang) {
                    _currentProduct.value = repository.getProductByKode(kodeBarang)
                }
                onSuccess()
            } catch (e: Exception) {
                onError(e.message ?: "Gagal mengubah harga")
            }
        }
    }

    // Bill of Materials (BOM) & HPP Modular
    fun getProductBomFlow(kodeBarang: String): Flow<ProductBomEntity?> =
        repository.getBomByProductFlow(kodeBarang)

    suspend fun getProductBom(kodeBarang: String): ProductBomEntity? =
        repository.getBomByProduct(kodeBarang)

    fun saveProductBom(
        bom: ProductBomEntity,
        onSuccess: () -> Unit,
        onError: (String) -> Unit
    ) {
        viewModelScope.launch {
            try {
                repository.saveProductBom(bom)
                if (_currentProduct.value?.kodeBarang == bom.kodeBarang) {
                    _currentProduct.value = repository.getProductByKode(bom.kodeBarang)
                }
                onSuccess()
            } catch (e: Exception) {
                onError(e.message ?: "Gagal menyimpan resep BOM")
            }
        }
    }

    fun parsePriceUpdateExcel(uri: Uri, onParsed: () -> Unit, onError: (String) -> Unit) {
        viewModelScope.launch {
            _isPriceUpdating.value = true
            try {
                val inputStream = context.contentResolver.openInputStream(uri)
                if (inputStream != null) {
                    val allProds = repository.getAllProducts()
                    val specialMap = mutableMapOf<String, Int>()
                    for (p in allProds) {
                        val count = repository.countCustomerSpecialPricesForProduct(p.kodeBarang)
                        if (count > 0) specialMap[p.kodeBarang] = count
                    }
                    val result = ExcelService.parsePriceUpdateExcel(inputStream, allProds, specialMap)
                    _priceUpdateParseResult.value = result
                    onParsed()
                } else {
                    onError("Tidak dapat membuka file")
                }
            } catch (e: Exception) {
                onError(e.message ?: "Gagal memproses file Excel")
            } finally {
                _isPriceUpdating.value = false
            }
        }
    }

    fun applyPriceUpdates(
        items: List<PriceUpdateItemPreview>,
        onSuccess: (Int) -> Unit,
        onError: (String) -> Unit
    ) {
        viewModelScope.launch {
            _isPriceUpdating.value = true
            try {
                val count = repository.batchUpdatePricesFromExcel(items)
                _priceUpdateParseResult.value = null
                onSuccess(count)
            } catch (e: Exception) {
                onError(e.message ?: "Gagal menerapkan update harga")
            } finally {
                _isPriceUpdating.value = false
            }
        }
    }

    fun clearPriceUpdateResult() {
        _priceUpdateParseResult.value = null
    }

    fun restockManual(
        kodeBarang: String,
        qty: Int,
        tanggal: String,
        catatan: String?,
        hargaSatuan: Double? = null,
        fotoLampiranPath: String? = null,
        supplierName: String? = null,
        onSuccess: () -> Unit,
        onError: (String) -> Unit
    ) {
        viewModelScope.launch {
            try {
                repository.restockManual(
                    kodeBarang = kodeBarang,
                    qty = qty,
                    tanggal = tanggal,
                    catatan = catatan,
                    hargaSatuan = hargaSatuan,
                    fotoLampiranPath = fotoLampiranPath,
                    supplierId = supplierName?.takeIf { it.isNotBlank() }
                )
                val clean = supplierName?.trim().orEmpty()
                // Supplier baru hanya dibuat kalau namanya belum ada (dulu setiap restock menambah duplikat)
                if (clean.isNotBlank() &&
                    repository.getAllSuppliersFlow().firstOrNull().orEmpty().none { it.nama.equals(clean, ignoreCase = true) }
                ) {
                    repository.saveSupplier(
                        SupplierEntity(
                            id = "SUP-${System.currentTimeMillis()}-${(100..999).random()}",
                            nama = clean
                        )
                    )
                }
                onSuccess()
            } catch (e: Exception) {
                onError(e.message ?: "Terjadi kesalahan saat restock manual")
            }
        }
    }

    data class RestockBatchEntry(
        val kodeBarang: String,
        val qty: Int,
        val hargaBeli: Double = 0.0
    )

    fun restockMultipleItems(
        items: List<RestockBatchEntry>,
        tanggal: String,
        supplierName: String?,
        noReferensi: String?,
        penerima: String?,
        catatan: String?,
        fotoLampiranPath: String? = null,
        onSuccess: (count: Int) -> Unit,
        onError: (String) -> Unit
    ) {
        viewModelScope.launch {
            try {
                if (items.isEmpty()) {
                    onError("Daftar barang tidak boleh kosong")
                    return@launch
                }
                val cleanSupplier = supplierName?.trim()
                if (!cleanSupplier.isNullOrBlank()) {
                    val all = repository.getAllSuppliersFlow().firstOrNull().orEmpty()
                    if (all.none { it.nama.equals(cleanSupplier, ignoreCase = true) }) {
                        repository.saveSupplier(
                            SupplierEntity(
                                id = "SUP-${System.currentTimeMillis()}",
                                nama = cleanSupplier
                            )
                        )
                    }
                }
                var successCount = 0
                for (item in items) {
                    if (item.qty <= 0 || item.kodeBarang.isBlank()) continue
                    val fullCatatan = buildString {
                        append("Restock Masuk")
                        if (!cleanSupplier.isNullOrBlank()) append(" | Supplier: $cleanSupplier")
                        if (!noReferensi.isNullOrBlank()) append(" | Ref: $noReferensi")
                        if (!penerima.isNullOrBlank()) append(" | Penerima: $penerima")
                        if (!catatan.isNullOrBlank()) append(" | $catatan")
                    }
                    repository.restockManual(
                        kodeBarang = item.kodeBarang,
                        qty = item.qty,
                        tanggal = tanggal,
                        catatan = fullCatatan,
                        hargaSatuan = item.hargaBeli,
                        fotoLampiranPath = fotoLampiranPath,
                        supplierId = cleanSupplier
                    )
                    successCount++
                }
                onSuccess(successCount)
            } catch (e: Exception) {
                onError(e.message ?: "Gagal memproses restock multi-item")
            }
        }
    }

    fun restockBatch(
        items: List<Pair<String, Int>>,
        tanggal: String,
        referensi: String,
        fotoLampiranPath: String? = null,
        onSuccess: (count: Int) -> Unit,
        onError: (String) -> Unit
    ) {
        viewModelScope.launch {
            try {
                var count = 0
                items.forEach { (kode, qty) ->
                    if (qty > 0 && kode.isNotBlank()) {
                        repository.restockManual(
                            kodeBarang = kode,
                            qty = qty,
                            tanggal = tanggal,
                            catatan = referensi,
                            fotoLampiranPath = fotoLampiranPath
                        )
                        count++
                    }
                }
                onSuccess(count)
            } catch (e: Exception) {
                onError(e.message ?: "Gagal menyimpan batch restock")
            }
        }
    }

    data class DetailedRestockItem(
        val kodeBarang: String,
        val qty: Int,
        val hargaBeliSatuan: Double,
        val updateMasterHargaBeli: Boolean = true
    )

    fun restockBatchDetailed(
        items: List<DetailedRestockItem>,
        tanggal: String,
        referensi: String,
        fotoLampiranPath: String? = null,
        onSuccess: (count: Int) -> Unit,
        onError: (String) -> Unit
    ) {
        viewModelScope.launch {
            try {
                var count = 0
                items.forEach { item ->
                    if (item.qty > 0 && item.kodeBarang.isNotBlank()) {
                        repository.restockManual(
                            kodeBarang = item.kodeBarang,
                            qty = item.qty,
                            tanggal = tanggal,
                            catatan = referensi,
                            hargaSatuan = item.hargaBeliSatuan,
                            fotoLampiranPath = fotoLampiranPath
                        )

                        if (item.updateMasterHargaBeli && item.hargaBeliSatuan > 0) {
                            val cur = repository.getProductByKode(item.kodeBarang)
                            if (cur != null && cur.hargaBeli != item.hargaBeliSatuan) {
                                val curJual = cur.hargaJual.takeIf { it > 0 } ?: cur.harga
                                repository.updateProductPricesQuick(
                                    kodeBarang = item.kodeBarang,
                                    newHargaBeli = item.hargaBeliSatuan,
                                    newHargaJual = curJual,
                                    sumber = "RESTOCK_SJ"
                                )
                            }
                        }
                        count++
                    }
                }
                onSuccess(count)
            } catch (e: Exception) {
                onError(e.message ?: "Gagal menyimpan batch restock")
            }
        }
    }

    /** [supplier] diisi = dicatat sebagai pembelian dari supplier itu; kosong = stok awal. */
    fun importExcel(uri: Uri, fileName: String, supplier: String? = null) {
        viewModelScope.launch {
            _isImporting.value = true
            _restockResult.value = null
            try {
                val inputStream = context.contentResolver.openInputStream(uri)
                if (inputStream != null) {
                    val parsed = ExcelService.parseRestockExcel(inputStream)
                    val result = repository.processExcelRestockRows(
                        fileName = fileName,
                        rows = parsed.validProducts,
                        errorRows = parsed.errors,
                        supplier = supplier
                    )
                    _restockResult.value = result
                } else {
                    _restockResult.value = RestockResult(0, 0, 0, listOf("Tidak dapat membuka file yang dipilih"))
                }
            } catch (e: Exception) {
                _restockResult.value = RestockResult(0, 0, 0, listOf("Gagal import: ${e.message}"))
            } finally {
                _isImporting.value = false
            }
        }
    }

    fun terapkanSesiOpname(hitungan: Map<String, Int>, onSuccess: (Int) -> Unit, onError: (String) -> Unit) {
        viewModelScope.launch {
            try {
                onSuccess(repository.terapkanSesiOpname(hitungan, "Sesi opname ${com.gudangku.admin.utils.Formatters.getCurrentDateStr()}"))
            } catch (e: Exception) {
                onError(e.message ?: "Gagal menerapkan opname")
            }
        }
    }

    fun performStockOpname(
        kodeBarang: String,
        stokFisik: Int,
        catatan: String?,
        onSuccess: () -> Unit,
        onError: (String) -> Unit
    ) {
        viewModelScope.launch {
            try {
                repository.performStockOpname(kodeBarang, stokFisik, catatan)
                onSuccess()
            } catch (e: Exception) {
                onError(e.message ?: "Gagal stock opname")
            }
        }
    }

    val purchaseOrders: StateFlow<List<PurchaseOrderEntity>> = repository.getAllPurchaseOrdersFlow()
        .stateIn(viewModelScope, SharingStarted.WhileSubscribed(5000), emptyList())

    val suppliers: StateFlow<List<SupplierEntity>> = repository.getAllSuppliersFlow()
        .stateIn(viewModelScope, SharingStarted.WhileSubscribed(5000), emptyList())

    fun createPurchaseOrder(
        po: PurchaseOrderEntity,
        items: List<PurchaseOrderItemEntity>,
        onSuccess: () -> Unit,
        onError: (String) -> Unit
    ) {
        viewModelScope.launch {
            try {
                repository.createPurchaseOrder(po.copy(nomorPO = repository.ambilNomorPOResmi()), items)
                onSuccess()
            } catch (e: Exception) {
                onError(e.message ?: "Gagal membuat Purchase Order")
            }
        }
    }

    fun receivePO(
        poId: String,
        ongkir: Double = 0.0,
        onSuccess: () -> Unit,
        onError: (String) -> Unit
    ) {
        viewModelScope.launch {
            try {
                repository.markPOReceived(poId, ongkir)
                onSuccess()
            } catch (e: Exception) {
                onError(e.message ?: "Gagal menerima barang PO")
            }
        }
    }

    suspend fun getPOItems(poId: String): List<PurchaseOrderItemEntity> {
        return repository.getPOItems(poId)
    }

    suspend fun saranRestock(): List<com.gudangku.admin.data.repository.SaranRestock> = repository.saranRestock()

    fun buatPoDariSaran(saran: List<com.gudangku.admin.data.repository.SaranRestock>, onSelesai: (String) -> Unit, onError: (String) -> Unit) {
        viewModelScope.launch {
            try {
                onSelesai(repository.buatPoDariSaran(saran.first().supplier ?: "Supplier", saran))
            } catch (e: Exception) {
                onError(e.message ?: "Gagal membuat PO")
            }
        }
    }

    suspend fun generateNextPONumber(): String {
        return repository.generateNextPONumber()
    }

    /** Ongkir pabrik dibayar Indopack ke ekspedisi: kas keluar sendiri (modal per pcs sudah ditambah saat barang masuk). */
    fun catatOngkirPembelian(nominal: Double, tanggal: String, referensi: String, sumberDana: String) {
        if (nominal <= 0.0) return
        viewModelScope.launch {
            try {
                val tunai = sumberDana.contains("Tunai", ignoreCase = true)
                repository.recordManualCashflow(
                    CashflowTransactionEntity(
                        id = "CSH-ONGKIRPO-${System.currentTimeMillis()}",
                        tanggal = tanggal,
                        nominal = nominal,
                        kategori = "Ongkir Pembelian",
                        tipe = "KELUAR",
                        metodePembayaran = if (tunai) "Kas Tunai" else "Transfer Bank",
                        sumberDana = sumberDana,
                        keterangan = "Ongkir ekspedisi barang masuk (Ref: ${referensi.ifBlank { "-" }})",
                        referensiTransaksi = referensi.ifBlank { null }
                    )
                )
            } catch (_: Exception) {
            }
        }
    }

    fun recordRestockFinancials(
        paymentType: String, // "TUNAI", "TEMPO", "NONE"
        totalNominal: Double,
        tanggal: String,
        supplierName: String,
        noReferensi: String,
        tempoJatuhTempo: String? = null,
        sumberDana: String = "BCA",
        poId: String? = null
    ) {
        viewModelScope.launch {
            try {
                if (totalNominal <= 0) return@launch
                if (paymentType.equals("TUNAI", ignoreCase = true)) {
                    val tx = CashflowTransactionEntity(
                        id = "CSH-${System.currentTimeMillis()}",
                        tanggal = tanggal,
                        nominal = totalNominal,
                        kategori = "Pembelian Stok / Kulakan",
                        tipe = "KELUAR",
                        metodePembayaran = "Transfer Bank",
                        sumberDana = sumberDana,
                        keterangan = "Pembelian Stok: ${supplierName.ifBlank { "Supplier Pabrik" }} (Ref: $noReferensi)",
                        referensiTransaksi = noReferensi.ifBlank { "RESTOCK" }
                    )
                    repository.recordManualCashflow(tx)
                } else if (paymentType.equals("TEMPO", ignoreCase = true)) {
                    // Faktur supplier menyusul: utang berstatus Menunggu Faktur, jatuh tempo dari termin supplier
                    repository.recordSupplierDebtOnReceipt(supplierName, totalNominal, tanggal, noReferensi, poId)
                }
            } catch (e: Exception) {
                android.util.Log.e("StockViewModel", "Gagal catat financial restock: ${e.message}")
            }
        }
    }

    fun saveSupplier(supplier: SupplierEntity, onDone: () -> Unit = {}) {
        viewModelScope.launch {
            repository.saveSupplier(supplier)
            onDone()
        }
    }

    fun deleteSupplier(supplier: SupplierEntity, onDone: () -> Unit = {}) {
        viewModelScope.launch {
            repository.deleteSupplier(supplier)
            onDone()
        }
    }

    fun recordRetur(
        kodeBarang: String,
        qty: Int,
        isCustomerRetur: Boolean,
        alasan: String,
        referensiDoc: String,
        onSuccess: () -> Unit,
        onError: (String) -> Unit
    ) {
        viewModelScope.launch {
            try {
                repository.recordReturBarang(kodeBarang, qty, isCustomerRetur, alasan, referensiDoc)
                onSuccess()
            } catch (e: Exception) {
                onError(e.message ?: "Gagal memproses retur barang")
            }
        }
    }

    fun saveReturBarang(
        kodeBarang: String,
        qty: Int,
        tanggal: String,
        alasan: String,
        invoiceIdAsal: String?,
        status: String,
        kurangiTagihan: Boolean = true,
        bisaDijual: Boolean = false,
        onSuccess: () -> Unit,
        onError: (String) -> Unit
    ) {
        viewModelScope.launch {
            try {
                val retur = ReturBarangEntity(
                    bisaDijual = bisaDijual,
                    kodeBarang = kodeBarang,
                    qty = qty,
                    tanggal = tanggal,
                    alasan = alasan,
                    invoiceIdAsal = invoiceIdAsal?.ifBlank { null },
                    status = status
                )
                repository.saveReturBarang(retur, kurangiTagihan)
                onSuccess()
            } catch (e: Exception) {
                onError(e.message ?: "Gagal menyimpan data retur barang")
            }
        }
    }

    fun updateReturStatus(
        returId: String,
        newStatus: String,
        onSuccess: () -> Unit,
        onError: (String) -> Unit
    ) {
        viewModelScope.launch {
            try {
                repository.updateReturStatus(returId, newStatus)
                onSuccess()
            } catch (e: Exception) {
                onError(e.message ?: "Gagal memperbarui status retur")
            }
        }
    }

    fun deleteReturBarang(
        retur: ReturBarangEntity,
        onSuccess: () -> Unit,
        onError: (String) -> Unit
    ) {
        viewModelScope.launch {
            try {
                repository.deleteReturBarang(retur)
                onSuccess()
            } catch (e: Exception) {
                onError(e.message ?: "Gagal menghapus retur")
            }
        }
    }

    fun clearRestockResult() {
        _restockResult.value = null
    }

    // =========================================================================
    // MASTER LOOKUP & RIWAYAT SEBELUMNYA — dropdown data for product form
    // Menggabungkan data dari master_lookups dan riwayat produk yang sudah ada di database
    // =========================================================================
    val materialLookups: StateFlow<List<String>> = combine(
        repository.getLookupsByCategoryFlow("MATERIAL"),
        repository.getAllProductsFlow()
    ) { lookups, prods ->
        val fromLookups = lookups.map { it.nama.trim() }
        val fromProds = prods.map { it.material.trim() }
        (fromLookups + fromProds).filter { it.isNotBlank() }.distinct().sorted()
    }.stateIn(viewModelScope, SharingStarted.WhileSubscribed(5000), listOf("PP", "PET"))

    val warnaLookups: StateFlow<List<String>> = combine(
        repository.getLookupsByCategoryFlow("WARNA"),
        repository.getAllProductsFlow()
    ) { lookups, prods ->
        val fromLookups = lookups.map { it.nama.trim() }
        val fromProds = prods.map { it.warna.trim() }
        (fromLookups + fromProds).filter { it.isNotBlank() }.distinct().sorted()
    }.stateIn(viewModelScope, SharingStarted.WhileSubscribed(5000), listOf("BENING", "HITAM", "PUTIH", "COKLAT"))

    val bottomTypeLookups: StateFlow<List<String>> = combine(
        repository.getLookupsByCategoryFlow("BOTTOM_TYPE"),
        repository.getAllProductsFlow()
    ) { lookups, prods ->
        val fromLookups = lookups.map { it.nama.trim() }
        val fromProds = prods.map { it.bottomType.trim() }
        (fromLookups + fromProds).filter { it.isNotBlank() }.distinct().sorted()
    }.stateIn(viewModelScope, SharingStarted.WhileSubscribed(5000), listOf("Flat", "Oval"))

    val merkLookups: StateFlow<List<String>> = combine(
        repository.getLookupsByCategoryFlow("MEREK"),
        repository.getAllProductsFlow()
    ) { lookups, prods ->
        val fromLookups = lookups.map { it.nama.trim() }
        val fromProds = prods.map { it.merk.trim() }
        (fromLookups + fromProds).filter { it.isNotBlank() }.distinct().sorted()
    }.stateIn(viewModelScope, SharingStarted.WhileSubscribed(5000), listOf("Indopack"))

    val ukuranLookups: StateFlow<List<String>> = combine(
        repository.getLookupsByCategoryFlow("UKURAN"),
        repository.getAllProductsFlow()
    ) { lookups, prods ->
        val fromLookups = lookups.map { it.nama.trim() }
        val fromProds = prods.map { it.ukuran.trim() }
        (fromLookups + fromProds).filter { it.isNotBlank() && it != "-" }.distinct().sorted()
    }.stateIn(viewModelScope, SharingStarted.WhileSubscribed(5000), listOf("12 OZ", "14 OZ", "16 OZ", "22 OZ"))

    val modelLookups: StateFlow<List<String>> = combine(
        repository.getLookupsByCategoryFlow("MODEL"),
        repository.getAllProductsFlow()
    ) { lookups, prods ->
        val fromLookups = lookups.map { it.nama.trim() }
        val fromProds = prods.map { it.model.trim() }
        (fromLookups + fromProds).filter { it.isNotBlank() && it != "-" }.distinct().sorted()
    }.stateIn(viewModelScope, SharingStarted.WhileSubscribed(5000), listOf("C001", "C002", "L001"))

    val kategoriLookups: StateFlow<List<String>> = combine(
        repository.getLookupsByCategoryFlow("KATEGORI"),
        repository.getAllProductsFlow()
    ) { lookups, prods ->
        val fromLookups = lookups.map { it.nama.trim() }
        val fromProds = prods.map {
            when {
                it.kategori.equals("BODY", ignoreCase = true) -> "Body Wadah"
                it.kategori.equals("TUTUP", ignoreCase = true) -> "Tutup Lid"
                else -> it.kategori.trim()
            }
        }
        (fromLookups + fromProds + com.gudangku.admin.data.repository.KATEGORI_BAHAN).filter { it.isNotBlank() }.distinct().sorted()
    }.stateIn(viewModelScope, SharingStarted.WhileSubscribed(5000), listOf("Body Wadah", "Tutup Lid", com.gudangku.admin.data.repository.KATEGORI_BAHAN))

    fun saveLookup(kategori: String, nama: String, onDone: () -> Unit) {
        viewModelScope.launch {
            repository.saveLookup(kategori, nama)
            onDone()
        }
    }

    suspend fun generateNextModelNumber(material: String, ukuran: String, kategori: String): String {
        return repository.generateNextModelNumber(material, ukuran, kategori)
    }
}