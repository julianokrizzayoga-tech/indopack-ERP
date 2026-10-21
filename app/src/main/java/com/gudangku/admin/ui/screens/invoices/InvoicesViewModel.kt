package com.gudangku.admin.ui.screens.invoices

import android.app.Application
import androidx.lifecycle.AndroidViewModel
import androidx.lifecycle.viewModelScope
import com.gudangku.admin.GudangKuApp
import com.gudangku.admin.data.local.entities.*
import com.gudangku.admin.data.repository.InvoiceWithDetails
import com.gudangku.admin.utils.Formatters
import kotlinx.coroutines.flow.*
import kotlinx.coroutines.launch

data class DraftInvoiceItem(
    val id: String = "ITEM-${System.currentTimeMillis()}-${(100..999).random()}",
    val kodeBarang: String,
    val namaBarang: String,
    var qty: Int = 1000,
    val unit: String = "PCS",
    val hargaSatuan: Double = 0.0,
    var printSablon: String = "Polos",
    var warnaSablon: String = "-",
    var warnaSablon2: String = "-",
    var warnaTutup: String = "-",
    var qtyTutup: Int = 0,
    var autoDeductTutup: Boolean = true,
    val itemType: String = "BODY",
    var pairedKode: String? = null,
    val selectedUom: String = "PCS",
    val ukuranLogo: String = ""
) {
    val subtotal: Double get() = qty * hargaSatuan
}

private const val DP_DEFAULT_PERSEN = 50.0
private const val DEADLINE_DEFAULT_HARI = 4

@OptIn(kotlinx.coroutines.FlowPreview::class)
class InvoicesViewModel(application: Application) : AndroidViewModel(application) {
    private val repository = (application as GudangKuApp).repository

    val customers = repository.getAllCustomersFlow()
        .stateIn(viewModelScope, SharingStarted.WhileSubscribed(5000), emptyList())

    val products = repository.getAllProductsFlow()
        .stateIn(viewModelScope, SharingStarted.WhileSubscribed(5000), emptyList())

    val allInvoices = repository.getAllInvoicesFlow()
        .stateIn(viewModelScope, SharingStarted.WhileSubscribed(5000), emptyList())

    val allPayments = repository.getAllPaymentsFlow()
        .stateIn(viewModelScope, SharingStarted.WhileSubscribed(5000), emptyList())

    // Create Invoice Form State
    private val _nextInvoiceNumber = MutableStateFlow("")
    val nextInvoiceNumber: StateFlow<String> = _nextInvoiceNumber.asStateFlow()

    private val _selectedCustomer = MutableStateFlow<CustomerEntity?>(null)
    val selectedCustomer: StateFlow<CustomerEntity?> = _selectedCustomer.asStateFlow()

    private val _draftItems = MutableStateFlow<List<DraftInvoiceItem>>(emptyList())
    val draftItems: StateFlow<List<DraftInvoiceItem>> = _draftItems.asStateFlow()

    private val _diskonPersen = MutableStateFlow(0.0)
    val diskonPersen: StateFlow<Double> = _diskonPersen.asStateFlow()

    private val _downPayment = MutableStateFlow(0.0)
    val downPayment: StateFlow<Double> = _downPayment.asStateFlow()

    private val _buktiDpUri = MutableStateFlow<String?>(null)
    val buktiDpUri: StateFlow<String?> = _buktiDpUri.asStateFlow()

    // Tenggat waktu pengiriman (format dd/MM/yyyy), diisi lewat DatePickerDialog di UI
    private val _deadlineTanggal = MutableStateFlow("")
    val deadlineTanggal: StateFlow<String> = _deadlineTanggal.asStateFlow()

    /** Odoo "tanggal perkiraan": kalau pesanan ini masuk antrean produksi sekarang, kapan selesai & apa muat sebelum deadline. */
    private val _kebiasaan = MutableStateFlow<com.gudangku.admin.data.repository.IndopackRepository.KebiasaanCustomer?>(null)
    /** Kode barang yang pernah dipesan customer terpilih (terbaru dulu), untuk ditaruh paling atas di pemilih barang. */
    val barangCustomer: StateFlow<List<String>> = _kebiasaan.map { it?.barang.orEmpty() }
        .stateIn(viewModelScope, SharingStarted.WhileSubscribed(5000), emptyList())

    private val _cekJadwal = MutableStateFlow<com.gudangku.admin.data.repository.IndopackRepository.CekJadwal?>(null)
    val cekJadwal: StateFlow<com.gudangku.admin.data.repository.IndopackRepository.CekJadwal?> = _cekJadwal.asStateFlow()

    // Syarat Pembayaran (CASH, DP_COD, TEMPO_7, TEMPO_14, TEMPO_30)
    private val _paymentTerms = MutableStateFlow("CASH")
    val paymentTerms: StateFlow<String> = _paymentTerms.asStateFlow()

    private val _isCustomerCreditLocked = MutableStateFlow(false)
    val isCustomerCreditLocked: StateFlow<Boolean> = _isCustomerCreditLocked.asStateFlow()

    private val _overdueInvoices = MutableStateFlow<List<InvoiceEntity>>(emptyList())
    val overdueInvoices: StateFlow<List<InvoiceEntity>> = _overdueInvoices.asStateFlow()

    // FIX: kalkulasi jadi StateFlow reaktif (bukan function biasa yang dipanggil
    // manual di Composable pakai viewModel.calculateSubtotal() dkk) — supaya UI
    // DIJAMIN ke-update tiap kali draftItems, diskonPersen, atau downPayment
    // berubah, apapun scope recomposition-nya. Ini yang bikin bug "Sub Total
    // masih Rp 0 padahal udah ada item" kemarin.
    val subtotal: StateFlow<Double> = _draftItems
        .map { list -> list.sumOf { it.subtotal } }
        .stateIn(viewModelScope, SharingStarted.WhileSubscribed(5000), 0.0)

    val diskonNominal: StateFlow<Double> = combine(subtotal, _diskonPersen) { sub, persen ->
        sub * (persen / 100.0)
    }.stateIn(viewModelScope, SharingStarted.WhileSubscribed(5000), 0.0)

    val grandTotal: StateFlow<Double> = combine(subtotal, diskonNominal) { sub, diskon ->
        (sub - diskon).coerceAtLeast(0.0)
    }.stateIn(viewModelScope, SharingStarted.WhileSubscribed(5000), 0.0)

    val sisaTagihan: StateFlow<Double> = combine(grandTotal, _downPayment) { total, dp ->
        (total - dp).coerceAtLeast(0.0)
    }.stateIn(viewModelScope, SharingStarted.WhileSubscribed(5000), 0.0)

    // Estimasi modal per kode barang: (total per pcs, porsi tutup di BOM) — untuk badge margin di form
    private val _modalEstimates = MutableStateFlow<Map<String, Pair<Double, Double>>>(emptyMap())

    /** Modal satu baris draft; porsi tutup BOM dibuang kalau tutupnya dipasang sebagai baris sendiri (sama seperti repo). */
    private fun modalOf(item: DraftInvoiceItem, est: Map<String, Pair<Double, Double>>): Double {
        val (total, tutup) = est[item.kodeBarang] ?: return 0.0
        return (if (item.pairedKode != null) total - tutup else total) * item.qty
    }

    /** Margin per kartu barang (body + tutupnya), key = id item; null = modal belum diisi. */
    val marginPerItem: StateFlow<Map<String, Double?>> = combine(_draftItems, _modalEstimates) { items, est ->
        items.associate { item ->
            val lid = items.firstOrNull { it.kodeBarang == item.pairedKode && it.itemType.equals("TUTUP", true) }
            item.id to Formatters.marginPersen(
                item.subtotal + (lid?.subtotal ?: 0.0),
                modalOf(item, est) + (lid?.let { modalOf(it, est) } ?: 0.0)
            )
        }
    }.stateIn(viewModelScope, SharingStarted.WhileSubscribed(5000), emptyMap())

    /** Margin seluruh pesanan setelah diskon; di bawah batas -> invoice menunggu persetujuan Owner. */
    val marginInvoice: StateFlow<Double?> = combine(_draftItems, _modalEstimates, grandTotal) { items, est, total ->
        Formatters.marginPersen(total, items.sumOf { modalOf(it, est) })
    }.stateIn(viewModelScope, SharingStarted.WhileSubscribed(5000), null)

    private val _customerInvoices = MutableStateFlow<List<InvoiceEntity>>(emptyList())
    val customerInvoices: StateFlow<List<InvoiceEntity>> = _customerInvoices.asStateFlow()

    // Invoice Detail State
    private val _currentInvoiceDetails = MutableStateFlow<InvoiceWithDetails?>(null)
    val currentInvoiceDetails: StateFlow<InvoiceWithDetails?> = _currentInvoiceDetails.asStateFlow()

    private val _errorMessage = MutableStateFlow<String?>(null)
    val errorMessage: StateFlow<String?> = _errorMessage.asStateFlow()

    private val _isSaving = MutableStateFlow(false)
    val isSaving: StateFlow<Boolean> = _isSaving.asStateFlow()

    private val _desainPath = MutableStateFlow<String?>(null)
    val desainPath: StateFlow<String?> = _desainPath.asStateFlow()

    private var dpManual = false

    // Marketing penerima fee pesanan ini (kontak bertanda Marketing); default dari invoice terakhir customer
    private val _marketing = MutableStateFlow<String?>(null)
    val marketing: StateFlow<String?> = _marketing.asStateFlow()
    val marketingList: StateFlow<List<String>> = repository.getAllSuppliersFlow()
        .map { list -> list.filter { it.isMarketing }.map { it.nama } }
        .stateIn(viewModelScope, SharingStarted.WhileSubscribed(5000), emptyList())

    fun setMarketing(nama: String?) {
        _marketing.value = nama
    }

    // Alamat kirim pesanan ini; null = alamat utama customer
    private val _alamatKirim = MutableStateFlow<String?>(null)
    val alamatKirim: StateFlow<String?> = _alamatKirim.asStateFlow()

    fun setAlamatKirim(alamat: String?) {
        _alamatKirim.value = alamat
    }

    fun addAlamatKirimBaru(alamat: String) {
        val cust = _selectedCustomer.value ?: return
        viewModelScope.launch {
            repository.addCustomerAddress(cust.id, alamat)?.let { _selectedCustomer.value = it }
            _alamatKirim.value = alamat.trim()
        }
    }

    // Catatan yang dicetak di invoice ini: default semua catatan Pengaturan tercentang + catatan khusus
    private val _catatanTerpilih = MutableStateFlow<List<String>>(emptyList())
    val catatanTerpilih: StateFlow<List<String>> = _catatanTerpilih.asStateFlow()
    private val _catatanKhusus = MutableStateFlow("")
    val catatanKhusus: StateFlow<String> = _catatanKhusus.asStateFlow()

    fun toggleCatatan(note: String) {
        _catatanTerpilih.value = _catatanTerpilih.value.let { if (note in it) it - note else it + note }
    }

    fun setCatatanKhusus(text: String) {
        _catatanKhusus.value = text
    }

    init {
        initCreateForm()
        // DP + COD: DP otomatis 50% dari total dan ikut berubah saat barang ditambah, sampai admin mengetik DP sendiri
        viewModelScope.launch {
            combine(grandTotal, _paymentTerms) { total, terms -> total to terms }.collect { (total, terms) ->
                if (!dpManual) {
                    _downPayment.value = if (terms == "DP_COD") kotlin.math.round(total * DP_DEFAULT_PERSEN / 100.0) else 0.0
                }
            }
        }
        viewModelScope.launch {
            combine(_draftItems, _selectedCustomer, _deadlineTanggal) { items, c, d -> Triple(items, c?.id, d) }
                .debounce(400)
                .collectLatest { (items, customerId, deadline) ->
                    // tutup tidak disablon, jadi tidak masuk antrean produksi
                    val barang = items.filter { !it.itemType.equals("TUTUP", ignoreCase = true) && it.qty > 0 }.map { it.namaBarang to it.qty }
                    _cekJadwal.value = if (barang.isEmpty()) null else repository.cekJadwalPesanan(barang, customerId, deadline.ifBlank { null })
                }
        }
        viewModelScope.launch {
            // HPP bisa beda per customer: ganti customer -> hitung ulang estimasi modal
            var estimasiUntuk: String? = null
            combine(_draftItems, _selectedCustomer) { items, c -> items to c?.id }.collect { (items, customerId) ->
                if (customerId != estimasiUntuk) {
                    estimasiUntuk = customerId
                    _modalEstimates.value = emptyMap()
                }
                val missing = items.map { it.kodeBarang }.distinct().filterNot { it in _modalEstimates.value }
                if (missing.isNotEmpty()) {
                    _modalEstimates.value = _modalEstimates.value + missing.associateWith { repository.estimateModal(it, customerId) }
                }
            }
        }
    }

    fun initCreateForm() {
        viewModelScope.launch {
            _nextInvoiceNumber.value = repository.generateNextInvoiceNumber()
            _draftItems.value = emptyList()
            _diskonPersen.value = 0.0
            _downPayment.value = 0.0
            _paymentTerms.value = "CASH"
            _isCustomerCreditLocked.value = false
            _overdueInvoices.value = emptyList()
            _buktiDpUri.value = null
            _deadlineTanggal.value = defaultDeadline()
            _kebiasaan.value = null
            dpManual = false
            _alamatKirim.value = null
            _marketing.value = null
            _catatanTerpilih.value = com.gudangku.admin.utils.InvoiceTemplateSettings.load(getApplication()).noteList
            _catatanKhusus.value = ""
            _desainPath.value = null
            _errorMessage.value = null
        }
    }

    fun setPaymentTerms(terms: String) {
        _paymentTerms.value = terms
    }

    fun setBuktiDpUri(uri: String?) {
        _buktiDpUri.value = uri
    }

    fun setDesainPath(path: String?) {
        _desainPath.value = path
    }

    fun selectCustomer(customer: CustomerEntity) {
        _selectedCustomer.value = customer
        _alamatKirim.value = null
        loadCustomerHistory(customer.id)
        applyLastPaymentTerms(customer.id)
    }

    fun loadCustomerById(customerId: String) {
        viewModelScope.launch {
            val cust = repository.getCustomerById(customerId)
            if (cust != null) {
                _selectedCustomer.value = cust
                loadCustomerHistory(customerId)
                applyLastPaymentTerms(customerId)
            }
        }
    }

    /** Termin default = termin invoice terakhir customer itu (bisa diganti). */
    private fun applyLastPaymentTerms(customerId: String) {
        viewModelScope.launch {
            val terakhir = repository.getCustomerInvoices(customerId).firstOrNull { it.statusApproval != "Draft" }
            terakhir?.paymentTerms?.let { _paymentTerms.value = it }
            _marketing.value = terakhir?.marketing
        }
    }

    private fun defaultDeadline(): String {
        val cal = java.util.Calendar.getInstance().apply { add(java.util.Calendar.DAY_OF_MONTH, DEADLINE_DEFAULT_HARI) }
        return java.text.SimpleDateFormat("dd/MM/yyyy", java.util.Locale.getDefault()).format(cal.time)
    }

    fun loadCustomerHistory(customerId: String) {
        viewModelScope.launch {
            _customerInvoices.value = repository.getCustomerInvoices(customerId)
            _kebiasaan.value = repository.kebiasaanCustomer(customerId)
            val overdue = repository.getCustomerOverdueInvoices(customerId)
            _overdueInvoices.value = overdue
            _isCustomerCreditLocked.value = overdue.isNotEmpty()
        }
    }

    fun loadReorderData(invoiceId: String) {
        viewModelScope.launch {
            try {
                val details = repository.getInvoiceWithDetails(invoiceId)
                if (details != null) {
                    val invoice = details.invoice
                    val customer = details.customer
                    if (customer != null) {
                        _selectedCustomer.value = customer
                        loadCustomerHistory(customer.id)
                    }
                    val mappedItems = details.items.map {
                        DraftInvoiceItem(
                            kodeBarang = it.kodeBarang,
                            namaBarang = it.namaBarang,
                            qty = it.qty,
                            unit = it.unit,
                            hargaSatuan = it.hargaSatuan,
                            printSablon = it.printSablon ?: "Polos",
                            warnaSablon = it.warnaSablon ?: "-",
                            warnaSablon2 = it.warnaSablon2 ?: "-",
                            warnaTutup = it.warnaTutup ?: "-",
                            qtyTutup = it.qtyTutup,
                            autoDeductTutup = it.qtyTutup > 0,
                            itemType = it.itemType,
                            pairedKode = it.pairedKodeBarang,
                            ukuranLogo = it.ukuranLogo ?: ""
                        )
                    }
                    _draftItems.value = mappedItems
                    _diskonPersen.value = invoice.diskonPersen
                    _desainPath.value = invoice.desainPath
                }
            } catch (e: Exception) {
                e.printStackTrace()
            }
        }
    }

    fun reorderFromInvoice(invoiceId: String) {
        loadReorderData(invoiceId)
    }

    fun saveNewCustomer(customer: CustomerEntity) {
        viewModelScope.launch {
            repository.saveCustomer(customer)
            _selectedCustomer.value = customer
            loadCustomerHistory(customer.id)
        }
    }

    fun addItemFromProduct(product: ProductEntity) {
        viewModelScope.launch {
            val customerId = _selectedCustomer.value?.id
            val special = if (!customerId.isNullOrBlank()) {
                repository.getCustomerPriceForProduct(customerId, product.kodeBarang)
            } else {
                null
            }
            // Odoo: harga khusus customer -> harga terakhir customer ini untuk barang yang sama -> harga jual barang
            val kebiasaan = _kebiasaan.value.takeIf { !customerId.isNullOrBlank() }
            val harga = special ?: kebiasaan?.hargaTerakhir?.get(product.kodeBarang) ?: (product.hargaJual.takeIf { it > 0 } ?: product.harga)
            // Semua pesanan disablon: cetakan & warna bawaan dari pesanan terakhir customer, kalau belum ada pilihan sablon pertama + Hitam
            val opsiCetak = com.gudangku.admin.ui.theme.StitchDesignTokens.getPrintOptions(getApplication()).filter { it.isActive }.map { it.nama }
            val opsiWarna = com.gudangku.admin.ui.theme.StitchDesignTokens.getColorOptions(getApplication()).filter { it.isActive }.map { it.nama }
            val cetak = if (product.kategori.equals("TUTUP", ignoreCase = true)) "Polos"
                else kebiasaan?.printSablon?.takeIf { it in opsiCetak } ?: opsiCetak.firstOrNull { it != "Polos" } ?: "Polos"
            val warna = if (cetak == "Polos") "-"
                else kebiasaan?.warnaSablon?.takeIf { it in opsiWarna } ?: opsiWarna.firstOrNull { it.equals("Hitam", ignoreCase = true) } ?: opsiWarna.firstOrNull() ?: "-"
            val currentList = _draftItems.value.toMutableList()
            val existingIndex = currentList.indexOfFirst { it.kodeBarang == product.kodeBarang }
            if (existingIndex >= 0) {
                val ex = currentList[existingIndex]
                currentList[existingIndex] = ex.copy(qty = ex.qty + 1000)
            } else {
                currentList.add(
                    DraftInvoiceItem(
                        kodeBarang = product.kodeBarang,
                        namaBarang = product.namaBarang,
                        qty = 1000,
                        unit = product.unit,
                        hargaSatuan = harga,
                        itemType = product.kategori,
                        printSablon = cetak,
                        warnaSablon = warna
                    )
                )
            }
            _draftItems.value = currentList
        }
    }

    fun updateItemHarga(index: Int, harga: Double) {
        val list = _draftItems.value.toMutableList()
        if (index in list.indices) {
            list[index] = list[index].copy(hargaSatuan = harga.coerceAtLeast(0.0))
            _draftItems.value = list
        }
    }

    fun saveCustomerSpecialPrice(kodeBarang: String, harga: Double, onDone: () -> Unit = {}) {
        val customerId = _selectedCustomer.value?.id ?: return
        viewModelScope.launch {
            repository.saveCustomerSpecialPrice(customerId, kodeBarang, harga)
            onDone()
        }
    }

    fun exportCustomerOrderHistory(
        context: android.content.Context,
        customer: CustomerEntity,
        onSuccess: (java.io.File) -> Unit,
        onError: (String) -> Unit
    ) {
        viewModelScope.launch {
            try {
                val invoices = repository.getCustomerInvoices(customer.id)
                val itemsByInvoice = invoices.associate { inv ->
                    inv.id to repository.getInvoiceItems(inv.id)
                }
                val file = com.gudangku.admin.utils.ExcelService.exportCustomerOrderHistory(
                    context, customer, invoices, itemsByInvoice
                )
                onSuccess(file)
            } catch (e: Exception) {
                onError(e.message ?: "Gagal ekspor riwayat pesanan")
            }
        }
    }

    /**
     * Pasang / ganti tutup untuk barang body. Tutup jadi baris invoice sendiri (stok & harga sendiri),
     * body menunjuk ke kode tutupnya lewat pairedKode — relasi yang dibaca PdfService & laporan.
     */
    fun attachLid(bodyId: String, lid: ProductEntity) {
        viewModelScope.launch {
            val customerId = _selectedCustomer.value?.id
            val special = if (!customerId.isNullOrBlank()) {
                repository.getCustomerPriceForProduct(customerId, lid.kodeBarang)
            } else {
                null
            }
            val harga = special ?: (lid.hargaJual.takeIf { it > 0 } ?: lid.harga)
            val list = detachLidFrom(_draftItems.value.toMutableList(), bodyId)
            val bodyIndex = list.indexOfFirst { it.id == bodyId }
            if (bodyIndex < 0) return@launch
            val body = list[bodyIndex]
            list[bodyIndex] = body.copy(pairedKode = lid.kodeBarang)
            // shortcut: 2 body dengan tutup yang sama berbagi 1 baris tutup; pisahkan bila perlu qty beda per body
            if (list.none { it.kodeBarang == lid.kodeBarang && it.itemType.equals("TUTUP", true) }) {
                list.add(
                    bodyIndex + 1,
                    DraftInvoiceItem(
                        kodeBarang = lid.kodeBarang,
                        namaBarang = lid.namaBarang,
                        qty = body.qty,
                        unit = lid.unit,
                        hargaSatuan = harga,
                        itemType = "TUTUP"
                    )
                )
            }
            _draftItems.value = list
        }
    }

    fun detachLid(bodyId: String) {
        _draftItems.value = detachLidFrom(_draftItems.value.toMutableList(), bodyId)
    }

    private fun detachLidFrom(list: MutableList<DraftInvoiceItem>, bodyId: String): MutableList<DraftInvoiceItem> {
        val i = list.indexOfFirst { it.id == bodyId }
        val kode = list.getOrNull(i)?.pairedKode ?: return list
        list[i] = list[i].copy(pairedKode = null)
        if (list.none { it.pairedKode == kode && !it.itemType.equals("TUTUP", true) }) {
            list.removeAll { it.kodeBarang == kode && it.itemType.equals("TUTUP", true) }
        }
        return list
    }

    fun updateItemQty(index: Int, newQty: Int) {
        val list = _draftItems.value.toMutableList()
        if (index in list.indices) {
            list[index] = list[index].copy(qty = newQty)
            _draftItems.value = list
        }
    }

    fun updateItemUom(index: Int, uom: String) {
        val list = _draftItems.value.toMutableList()
        if (index in list.indices) {
            list[index] = list[index].copy(selectedUom = uom)
            _draftItems.value = list
        }
    }

    fun updateItemSablon(index: Int, sablon: String, warna: String, warna2: String? = null) {
        val list = _draftItems.value.toMutableList()
        if (index in list.indices) {
            val currentWarna2 = if (warna2 != null) warna2 else list[index].warnaSablon2
            list[index] = list[index].copy(
                printSablon = sablon,
                warnaSablon = warna,
                warnaSablon2 = if (sablon.contains("2 Warna", ignoreCase = true) || sablon.contains("2 Sisi 2 Warna", ignoreCase = true)) currentWarna2 else "-"
            )
            _draftItems.value = list
        }
    }

    fun updateItemUkuranLogo(index: Int, ukuran: String) {
        val list = _draftItems.value.toMutableList()
        if (index in list.indices) {
            list[index] = list[index].copy(ukuranLogo = ukuran.take(15))
            _draftItems.value = list
        }
    }

    fun updateItemWarnaSablon2(index: Int, warna2: String) {
        val list = _draftItems.value.toMutableList()
        if (index in list.indices) {
            list[index] = list[index].copy(warnaSablon2 = warna2)
            _draftItems.value = list
        }
    }

    fun updateItemWarnaTutup(index: Int, warnaTutup: String) {
        val list = _draftItems.value.toMutableList()
        if (index in list.indices) {
            val current = list[index]
            val newQtyTutup = if (warnaTutup == "-") 0 else if (current.qtyTutup > 0) current.qtyTutup else current.qty
            list[index] = current.copy(
                warnaTutup = warnaTutup,
                qtyTutup = newQtyTutup,
                autoDeductTutup = warnaTutup != "-"
            )
            _draftItems.value = list
        }
    }

    fun updateItemQtyTutup(index: Int, qtyTutup: Int) {
        val list = _draftItems.value.toMutableList()
        if (index in list.indices) {
            list[index] = list[index].copy(
                qtyTutup = qtyTutup.coerceAtLeast(0),
                autoDeductTutup = qtyTutup > 0
            )
            _draftItems.value = list
        }
    }

    fun toggleItemAutoDeductTutup(index: Int, autoDeduct: Boolean) {
        val list = _draftItems.value.toMutableList()
        if (index in list.indices) {
            val current = list[index]
            val newQty = if (autoDeduct) (if (current.qtyTutup > 0) current.qtyTutup else current.qty) else 0
            list[index] = current.copy(
                autoDeductTutup = autoDeduct,
                qtyTutup = newQty
            )
            _draftItems.value = list
        }
    }

    fun removeItem(index: Int) {
        val list = _draftItems.value.toMutableList()
        if (index in list.indices) {
            val id = list[index].id
            detachLidFrom(list, id) // tutup pasangannya ikut terhapus
            list.removeAll { it.id == id }
            _draftItems.value = list
        }
    }

    fun setDiskonPersen(persen: Double) {
        _diskonPersen.value = persen.coerceIn(0.0, 100.0)
    }

    fun setDownPayment(amount: Double) {
        dpManual = true // admin mengetik sendiri -> berhenti ikut 50% otomatis
        _downPayment.value = amount.coerceAtLeast(0.0)
    }

    fun setDeadlineTanggal(tanggal: String) {
        _deadlineTanggal.value = tanggal
    }

    fun submitInvoice(
        status: String = "Draft",
        buktiDpUri: String? = null,
        catatKeCashflow: Boolean = false,
        rekeningSumber: String = "BCA",
        asDraft: Boolean = false,
        onSuccess: (String) -> Unit
    ) {
        val cust = _selectedCustomer.value
        if (cust == null) {
            _errorMessage.value = "Pilih Customer terlebih dahulu!"
            return
        }
        val items = _draftItems.value
        if (items.isEmpty()) {
            _errorMessage.value = "Pilih minimal 1 barang untuk invoice ini!"
            return
        }

        // MOQ per barang dicek di repo: di bawah MOQ -> menunggu ACC Owner, bukan ditolak
        items.firstOrNull { it.qty <= 0 }?.let {
            _errorMessage.value = "Qty ${it.namaBarang} harus lebih dari 0."
            return
        }

        val effectiveProof = buktiDpUri ?: _buktiDpUri.value
        val effectiveStatus = if (_downPayment.value > 0 && status != "Draft") "DP" else status

        _errorMessage.value = null
        _isSaving.value = true

        viewModelScope.launch {
            try {
                val subtotalNow = subtotal.value
                val diskonNominalNow = diskonNominal.value
                val grandTotalNow = grandTotal.value
                val invoiceId = "INV-${System.currentTimeMillis()}"
                val invoiceNumber = repository.ambilNomorInvoiceResmi()

                val remaining = if (_paymentTerms.value == "CASH" && (_downPayment.value >= grandTotalNow || grandTotalNow == 0.0)) {
                    0.0
                } else {
                    (grandTotalNow - _downPayment.value).coerceAtLeast(0.0)
                }

                val invoiceEntity = InvoiceEntity(
                    id = invoiceId,
                    nomorInvoice = invoiceNumber,
                    tanggal = Formatters.getCurrentDateStr(),
                    customerId = cust.id,
                    subtotal = subtotalNow,
                    diskonPersen = _diskonPersen.value,
                    diskonNominal = diskonNominalNow,
                    downPayment = _downPayment.value,
                    totalAkhir = grandTotalNow,
                    statusPesanan = effectiveStatus,
                    deadlineTanggal = _deadlineTanggal.value.ifEmpty { null },
                    // urutan mengikuti Pengaturan, catatan khusus paling bawah; "" = tanpa catatan
                    catatan = (com.gudangku.admin.utils.InvoiceTemplateSettings.load(getApplication()).noteList
                        .filter { it in _catatanTerpilih.value } + _catatanKhusus.value.trim())
                        .filter { it.isNotEmpty() }
                        .joinToString("\n"),
                    desainPath = _desainPath.value,
                    alamatKirim = _alamatKirim.value?.takeIf { it != cust.alamat.trim() },
                    marketing = _marketing.value,
                    paymentTerms = _paymentTerms.value,
                    remainingAmount = remaining,
                    isCreditLocked = _isCustomerCreditLocked.value
                )

                val itemEntities = items.mapIndexed { idx, it ->
                    InvoiceItemEntity(
                        id = "INV-ITEM-${System.currentTimeMillis()}-$idx",
                        invoiceId = invoiceId,
                        no = idx + 1,
                        kodeBarang = it.kodeBarang,
                        namaBarang = it.namaBarang,
                        qty = it.qty,
                        unit = it.unit,
                        hargaSatuan = it.hargaSatuan,
                        subtotal = it.subtotal,
                        printSablon = it.printSablon,
                        warnaSablon = it.warnaSablon,
                        warnaSablon2 = it.warnaSablon2.takeIf { w -> w != "-" && w.isNotBlank() },
                        warnaTutup = it.warnaTutup.takeIf { w -> w != "-" && w.isNotBlank() },
                        qtyTutup = if (it.warnaTutup != "-" && it.warnaTutup.isNotBlank() && it.autoDeductTutup) {
                            if (it.qtyTutup > 0) it.qtyTutup else it.qty
                        } else 0,
                        pairedKodeBarang = it.pairedKode,
                        itemType = it.itemType,
                        ukuranLogo = it.ukuranLogo.trim().ifBlank { null }
                    )
                }

                if (asDraft) {
                    repository.saveDraftInvoice(invoiceEntity, itemEntities)
                } else {
                    repository.createInvoiceAtomic(
                        invoiceEntity,
                        itemEntities,
                        buktiDpPath = effectiveProof,
                        catatKeCashflow = catatKeCashflow,
                        rekeningSumber = rekeningSumber
                    )
                }

                _isSaving.value = false
                onSuccess(invoiceId)
            } catch (e: Exception) {
                _isSaving.value = false
                _errorMessage.value = e.message ?: "Gagal menyimpan invoice."
            }
        }
    }

    fun loadInvoiceDetails(invoiceId: String) {
        viewModelScope.launch {
            _currentInvoiceDetails.value = repository.getInvoiceWithDetails(invoiceId)
        }
    }

    fun updateOrderStatus(invoiceId: String, newStatus: String) {
        viewModelScope.launch {
            repository.updateOrderStatus(invoiceId, newStatus)
            loadInvoiceDetails(invoiceId)
        }
    }

    // BARU: ubah tenggat pengiriman invoice yang sudah tersimpan.
    // Dipanggil dari OrderDetailScreen (dialog "Ubah Tenggat Pengiriman").
    fun updateDeadline(invoiceId: String, deadlineTanggal: String) {
        viewModelScope.launch {
            repository.updateInvoiceDeadline(invoiceId, deadlineTanggal)
            loadInvoiceDetails(invoiceId)
        }
    }

    fun recordPayment(
        invoiceId: String,
        amount: Double,
        tanggal: String,
        metode: String,
        catatan: String?,
        buktiPath: String? = null,
        onSuccess: () -> Unit
    ) {
        viewModelScope.launch {
            try {
                if (!buktiPath.isNullOrBlank()) {
                    repository.recordInvoicePaymentWithProof(invoiceId, amount, tanggal, metode, buktiPath, repository.sumberDanaFromMetode(metode), catatan)
                } else {
                    repository.recordPayment(invoiceId, amount, tanggal, metode, catatan)
                }
                loadInvoiceDetails(invoiceId)
                onSuccess()
            } catch (e: Exception) {
                _errorMessage.value = e.message ?: "Gagal mencatat pembayaran"
            }
        }
    }

    /** Draft -> pesanan berjalan: stok, produksi, surat jalan, dan DP (jika sudah diterima) diproses saat ini. */
    fun confirmDraft(invoiceId: String, dpDiterima: Boolean, rekening: String, buktiPath: String? = null, onSuccess: () -> Unit) {
        viewModelScope.launch {
            try {
                repository.confirmDraftInvoice(invoiceId, dpDiterima, rekening, buktiPath)
                loadInvoiceDetails(invoiceId)
                onSuccess()
            } catch (e: Exception) {
                _errorMessage.value = e.message ?: "Gagal mengonfirmasi pesanan"
            }
        }
    }

    fun deleteDraft(invoiceId: String, onSuccess: () -> Unit) {
        viewModelScope.launch {
            try {
                repository.deleteDraftInvoice(invoiceId)
                _currentInvoiceDetails.value = null
                onSuccess()
            } catch (e: Exception) {
                _errorMessage.value = e.message ?: "Gagal menghapus draft"
            }
        }
    }

    fun clearError() {
        _errorMessage.value = null
    }

    /** Refund seluruh pembayaran bersih (kas KELUAR) lalu batalkan invoice. */
    fun refundAndCancelInvoice(
        invoiceId: String,
        jumlah: Double,
        metode: String,
        sumberDana: String?,
        qtyDisablon: Map<String, Int> = emptyMap(),
        onSuccess: () -> Unit
    ) {
        viewModelScope.launch {
            try {
                repository.recordInvoiceRefund(invoiceId, jumlah, Formatters.getCurrentDateStr(), metode, sumberDana, "Pembatalan pesanan")
                repository.cancelInvoice(invoiceId, qtyDisablon)
                loadInvoiceDetails(invoiceId)
                onSuccess()
            } catch (e: Exception) {
                _errorMessage.value = e.message ?: "Gagal refund & membatalkan invoice"
            }
        }
    }

    fun deleteCompletedInvoice(
        invoiceId: String,
        onSuccess: () -> Unit
    ) {
        viewModelScope.launch {
            try {
                repository.deleteCompletedInvoice(invoiceId)
                _currentInvoiceDetails.value = null
                onSuccess()
            } catch (e: Exception) {
                _errorMessage.value = e.message ?: "Gagal menghapus invoice"
            }
        }
    }

    suspend fun isProduksiDimulai(invoiceId: String): Boolean = repository.isProduksiDimulai(invoiceId)

    suspend fun totalOngkirPesanan(invoiceId: String): Double = repository.totalOngkirPesanan(invoiceId)

    suspend fun kreditReturCustomer(customerId: String): Double = repository.kreditReturCustomer(customerId)

    suspend fun labaPesanan(invoiceId: String) = repository.labaPesanan(invoiceId)

    suspend fun desainLamaCustomer(customerId: String) =
        com.gudangku.admin.ui.components.galeriDesain(repository.getCustomerInvoices(customerId))

    fun pakaiKreditRetur(invoiceId: String, onDone: (Double) -> Unit) {
        viewModelScope.launch {
            try {
                val dipakai = repository.pakaiKreditRetur(invoiceId)
                loadInvoiceDetails(invoiceId)
                onDone(dipakai)
            } catch (e: Exception) {
                _errorMessage.value = e.message ?: "Gagal memakai kredit retur"
            }
        }
    }

    fun catatOngkir(invoiceId: String, nominal: Double, rekening: String, onDone: () -> Unit) {
        viewModelScope.launch {
            try {
                repository.catatOngkirPesanan(invoiceId, nominal, rekening)
                onDone()
            } catch (e: Exception) {
                _errorMessage.value = e.message ?: "Gagal mencatat ongkir"
            }
        }
    }

    fun cancelInvoice(
        invoiceId: String,
        qtyDisablon: Map<String, Int> = emptyMap(),
        onSuccess: () -> Unit
    ) {
        viewModelScope.launch {
            try {
                repository.cancelInvoice(invoiceId, qtyDisablon)
                loadInvoiceDetails(invoiceId)
                onSuccess()
            } catch (e: Exception) {
                _errorMessage.value = e.message ?: "Gagal membatalkan invoice"
            }
        }
    }
}