package com.gudangku.admin.ui.screens.cashflow

import android.app.Application
import android.content.Context
import android.net.Uri
import androidx.lifecycle.AndroidViewModel
import androidx.lifecycle.viewModelScope
import com.gudangku.admin.GudangKuApp
import com.gudangku.admin.data.local.entities.*
import com.gudangku.admin.data.repository.KATEGORI_TRANSFER_INTERNAL
import com.gudangku.admin.utils.ExcelService
import com.gudangku.admin.utils.Formatters
import com.gudangku.admin.utils.OcrReceiptHelper
import com.gudangku.admin.utils.OcrReceiptResult
import kotlinx.coroutines.flow.*
import kotlinx.coroutines.launch
import java.io.File
import java.text.SimpleDateFormat
import java.util.*

typealias BankMutationItem = BankMutationEntity

enum class CashflowGranularity(val title: String) {
    DAILY_7("7 Hari"),
    DAILY_14("14 Hari"),
    DAILY_30("30 Hari"),
    WEEKLY("Mingguan"),
    MONTHLY("Bulanan"),
    CUSTOM("Pilih Tanggal")
}

data class CashflowPeriodBucket(
    val id: String,
    val label: String,
    val fullDateRange: String,
    val masuk: Double,
    val keluar: Double,
    val net: Double = masuk - keluar
)

/** ID buatan untuk piutang yang berasal dari pesanan (tidak tersimpan di tabel hutang_piutang). */
const val INVOICE_PIUTANG_PREFIX = "INV-PIUTANG-"

class CashflowViewModel(application: Application) : AndroidViewModel(application) {
    private val repository = (application as GudangKuApp).repository

    init {
        // Saldo awal lama di Room HP ini dipindah sekali ke cloud (transaksi kas "Saldo Awal").
        viewModelScope.launch { repository.pindahkanSaldoAwalKeCloud() }
    }

    // 0. Chart Granularity State
    private val _chartGranularity = MutableStateFlow(CashflowGranularity.DAILY_7)
    val chartGranularity: StateFlow<CashflowGranularity> = _chartGranularity.asStateFlow()

    fun setChartGranularity(granularity: CashflowGranularity) {
        _chartGranularity.value = granularity
    }

    // Rentang tanggal kustom (A s.d. B) untuk rekap periodik: pasangan "yyyy-MM-dd"
    private val _chartCustomRange = MutableStateFlow<Pair<String, String>?>(null)
    val chartCustomRange: StateFlow<Pair<String, String>?> = _chartCustomRange.asStateFlow()

    fun setChartCustomRange(start: String, end: String) {
        _chartCustomRange.value = if (start <= end) start to end else end to start
        _chartGranularity.value = CashflowGranularity.CUSTOM
    }

    // 1. Data Cashflow Modern
    val allTransactions = repository.getAllCashflowTransactionsFlow()
        .stateIn(viewModelScope, SharingStarted.Eagerly, emptyList())

    val categories = repository.getAllCashflowCategoriesFlow()
        .stateIn(viewModelScope, SharingStarted.Eagerly, emptyList())

    val initialBalance = repository.getInitialBalanceFlow()
        .stateIn(viewModelScope, SharingStarted.Eagerly, null)

    // 2. Filter State
    private val _selectedPeriod = MutableStateFlow("Bulan Ini") // Hari Ini, 7 Hari Terakhir, Bulan Ini, Bulan Lalu, Kustom
    val selectedPeriod: StateFlow<String> = _selectedPeriod.asStateFlow()

    private val _selectedAccount = MutableStateFlow("Semua Akun") // Semua Akun, Kas Tunai, Rekening BCA, Rekening Mandiri
    val selectedAccount: StateFlow<String> = _selectedAccount.asStateFlow()

    private val _selectedFlowType = MutableStateFlow("SEMUA") // SEMUA, MASUK, KELUAR
    val selectedFlowType: StateFlow<String> = _selectedFlowType.asStateFlow()

    private val _startDate = MutableStateFlow(
        SimpleDateFormat("yyyy-MM-01", Locale.US).format(Calendar.getInstance().time)
    )
    val startDate: StateFlow<String> = _startDate.asStateFlow()

    private val _endDate = MutableStateFlow(Formatters.getCurrentDateStr())
    val endDate: StateFlow<String> = _endDate.asStateFlow()

    // Reactive Filtered Transactions StateFlow (Menjamin UI selalu terupdate saat filter diklik)
    val filteredTransactions: StateFlow<List<CashflowTransactionEntity>> = combine(
        allTransactions,
        _startDate,
        _endDate,
        _selectedAccount,
        _selectedFlowType
    ) { list, start, end, account, flowType ->
        list.filter { tx ->
            val dateMatch = tx.tanggal.trim().take(10) in start..end
            val accountMatch = when (account) {
                // Pindah dana antar rekening sendiri hanya relevan di tampilan per rekening
                "Semua Akun" -> tx.kategori != KATEGORI_TRANSFER_INTERNAL
                "Kas Tunai" -> tx.metodePembayaran.contains("Tunai", ignoreCase = true) || tx.sumberDana.isNullOrBlank()
                "Rekening BCA" -> tx.sumberDana?.contains("BCA", ignoreCase = true) == true || tx.metodePembayaran.contains("BCA", ignoreCase = true)
                "Rekening Mandiri" -> tx.sumberDana?.contains("Mandiri", ignoreCase = true) == true
                else -> true
            }
            val flowMatch = when (flowType) {
                "MASUK" -> tx.tipe.equals("MASUK", ignoreCase = true)
                "KELUAR" -> tx.tipe.equals("KELUAR", ignoreCase = true)
                else -> true
            }
            dateMatch && accountMatch && flowMatch
        }
    }.stateIn(viewModelScope, SharingStarted.Eagerly, emptyList())

    // 3. Hutang Piutang State (Otomatis gabungkan Invoice yang belum lunas / ada DP sebagai Piutang)
    val allHutangPiutang: StateFlow<List<HutangPiutangEntity>> = combine(
        repository.getAllHutangPiutangFlow(),
        repository.getAllInvoicesFlow(),
        repository.getAllCustomersFlow(),
        repository.getAllPaymentsFlow(),
        repository.getHutangPiutangPaidFlow()
    ) { manualHpList, invoices, customers, payments, paidList ->
        val customerMap = customers.associateBy { it.id }
        val paidByInvoice = payments.groupBy { it.invoiceId }.mapValues { e -> e.value.sumOf { it.jumlah } }
        val paidByHp = paidList.associate { it.id to it.paid }
        val dueFmt = SimpleDateFormat("yyyy-MM-dd", Locale.getDefault())

        // Piutang dari pesanan: sisa = total - semua pembayaran (bukan remainingAmount yang bisa basi)
        val invoicePiutangList = invoices.filter { inv ->
            val isBatal = inv.statusPesanan.equals("Dibatalkan", ignoreCase = true) || inv.statusPesanan.equals("Batal", ignoreCase = true)
            !isBatal && inv.statusApproval == "Disetujui"
        }.map { inv ->
            val cust = customerMap[inv.customerId]
            val namaCust = if (cust != null) {
                if (!cust.namaBisnis.isNullOrBlank()) "${cust.namaCustomer} (${cust.namaBisnis})" else cust.namaCustomer
            } else {
                "Customer Umum"
            }
            val sisa = (inv.totalAkhir - (paidByInvoice[inv.id] ?: 0.0)).coerceAtLeast(0.0)
            HutangPiutangEntity(
                id = "$INVOICE_PIUTANG_PREFIX${inv.id}",
                tipe = "PIUTANG",
                pihak = namaCust,
                nominal = sisa,
                tanggal = inv.tanggal,
                jatuhTempo = inv.dueDate?.let { dueFmt.format(Date(it)) },
                keterangan = "Pesanan #${inv.nomorInvoice} (sisa tagihan)",
                status = if (sisa <= 0.5) "Lunas" else "Belum Lunas"
            )
        }.filter { it.nominal > 0.5 }

        // Catatan manual: yang belum lunas ditampilkan dengan SISA-nya, supaya semua total di layar benar
        val manualWithSisa = manualHpList.map { hp ->
            val paid = paidByHp[hp.id] ?: 0.0
            if (paid > 0.0 && hp.status != "Lunas") {
                hp.copy(
                    nominal = (hp.nominal - paid).coerceAtLeast(0.0),
                    keterangan = "${hp.keterangan} • terbayar ${Formatters.formatRupiah(paid)} dari ${Formatters.formatRupiah(hp.nominal)}"
                )
            } else hp
        }
        (manualWithSisa + invoicePiutangList).sortedByDescending { it.tanggal }
    }.stateIn(viewModelScope, SharingStarted.Eagerly, emptyList())

    // 4. OCR & Form State
    private val _isOcrProcessing = MutableStateFlow(false)
    val isOcrProcessing: StateFlow<Boolean> = _isOcrProcessing.asStateFlow()

    private val _ocrResult = MutableStateFlow<OcrReceiptResult?>(null)
    val ocrResult: StateFlow<OcrReceiptResult?> = _ocrResult.asStateFlow()

    // 5. Bank Reconciliation State (Persistent in Room DB)
    val bankMutations: StateFlow<List<BankMutationEntity>> = repository.getAllBankMutationsFlow()
        .stateIn(viewModelScope, SharingStarted.Eagerly, emptyList())

    // Backward-compatibility properties
    val expenses = repository.getAllExpensesFlow()
        .stateIn(viewModelScope, SharingStarted.Eagerly, emptyList())

    fun setPeriodPreset(preset: String) {
        _selectedPeriod.value = preset
        val today = Calendar.getInstance()
        val sdf = SimpleDateFormat("yyyy-MM-dd", Locale.getDefault())

        when (preset) {
            "Hari Ini" -> {
                val d = sdf.format(today.time)
                _startDate.value = d
                _endDate.value = d
            }
            "7 Hari Terakhir" -> {
                val end = sdf.format(today.time)
                today.add(Calendar.DAY_OF_YEAR, -7)
                val start = sdf.format(today.time)
                _startDate.value = start
                _endDate.value = end
            }
            "Bulan Ini" -> {
                today.set(Calendar.DAY_OF_MONTH, 1)
                val start = sdf.format(today.time)
                today.set(Calendar.DAY_OF_MONTH, today.getActualMaximum(Calendar.DAY_OF_MONTH))
                val end = sdf.format(today.time)
                _startDate.value = start
                _endDate.value = end
            }
            "Bulan Lalu" -> {
                today.add(Calendar.MONTH, -1)
                today.set(Calendar.DAY_OF_MONTH, 1)
                val start = sdf.format(today.time)
                today.set(Calendar.DAY_OF_MONTH, today.getActualMaximum(Calendar.DAY_OF_MONTH))
                val end = sdf.format(today.time)
                _startDate.value = start
                _endDate.value = end
            }
        }
    }

    fun setCustomDateRange(start: String, end: String) {
        _selectedPeriod.value = "Kustom"
        _startDate.value = start
        _endDate.value = end
    }

    fun setSelectedAccount(account: String) {
        _selectedAccount.value = account
    }

    fun setSelectedFlowType(flowType: String) {
        _selectedFlowType.value = flowType
    }


    // Hitung Saldo Berjalan Real-time
    fun getFilteredTransactions(): List<CashflowTransactionEntity> {
        val list = allTransactions.value
        val start = _startDate.value
        val end = _endDate.value
        val account = _selectedAccount.value
        val flowType = _selectedFlowType.value

        return list.filter { tx ->
            val dateMatch = tx.tanggal.trim().take(10) in start..end
            val accountMatch = when (account) {
                // Pindah dana antar rekening sendiri hanya relevan di tampilan per rekening
                "Semua Akun" -> tx.kategori != KATEGORI_TRANSFER_INTERNAL
                "Kas Tunai" -> tx.metodePembayaran.contains("Tunai", ignoreCase = true) || tx.sumberDana.isNullOrBlank()
                "Rekening BCA" -> tx.sumberDana?.contains("BCA", ignoreCase = true) == true || tx.metodePembayaran.contains("BCA", ignoreCase = true)
                "Rekening Mandiri" -> tx.sumberDana?.contains("Mandiri", ignoreCase = true) == true
                else -> true
            }
            val flowMatch = when (flowType) {
                "MASUK" -> tx.tipe.equals("MASUK", ignoreCase = true)
                "KELUAR" -> tx.tipe.equals("KELUAR", ignoreCase = true)
                else -> true
            }
            dateMatch && accountMatch && flowMatch
        }
    }

    // Rekap Periodik Kas & Grafik (Dual-series Masuk vs Keluar)
    fun getPeriodicBuckets(
        granularity: CashflowGranularity = _chartGranularity.value,
        transactions: List<CashflowTransactionEntity> = allTransactions.value
    ): List<CashflowPeriodBucket> {
        val sdfDate = SimpleDateFormat("yyyy-MM-dd", Locale.getDefault())
        val sdfDayLabel = SimpleDateFormat("dd/MM", Locale.getDefault())
        val sdfMonthKey = SimpleDateFormat("yyyy-MM", Locale.getDefault())
        val sdfMonthLabel = SimpleDateFormat("MMM yy", Locale("id", "ID"))
        val sdfFullIndo = SimpleDateFormat("dd MMMM yyyy", Locale("id", "ID"))

        return when (granularity) {
            CashflowGranularity.DAILY_7 -> buildDailyBuckets(transactions, 7, sdfDate, sdfDayLabel, sdfFullIndo)
            CashflowGranularity.DAILY_14 -> buildDailyBuckets(transactions, 14, sdfDate, sdfDayLabel, sdfFullIndo)
            CashflowGranularity.DAILY_30 -> buildDailyBuckets(transactions, 30, sdfDate, sdfDayLabel, sdfFullIndo)
            CashflowGranularity.WEEKLY -> buildWeeklyBuckets(transactions, 8, sdfDate, sdfDayLabel)
            CashflowGranularity.MONTHLY -> buildMonthlyBuckets(transactions, 6, sdfMonthKey, sdfMonthLabel)
            CashflowGranularity.CUSTOM -> {
                val r = _chartCustomRange.value
                if (r == null) emptyList() else buildCustomBuckets(transactions, r.first, r.second)
            }
        }
    }

    /**
     * Bucket untuk rentang tanggal bebas. Otomatis menyesuaikan resolusi agar grafik tetap terbaca:
     * <= 31 hari per hari, <= 120 hari per 7 hari, lebih dari itu per bulan kalender.
     */
    private fun buildCustomBuckets(
        transactions: List<CashflowTransactionEntity>,
        startIso: String,
        endIso: String
    ): List<CashflowPeriodBucket> {
        val sdf = SimpleDateFormat("yyyy-MM-dd", Locale.US)
        val dayLabel = SimpleDateFormat("dd/MM", Locale.US)
        val full = SimpleDateFormat("dd MMM yyyy", Locale("id", "ID"))
        val monthLabel = SimpleDateFormat("MMM yy", Locale("id", "ID"))
        val startCal = Calendar.getInstance().apply { time = sdf.parse(startIso)!! }
        val endCal = Calendar.getInstance().apply { time = sdf.parse(endIso)!! }
        val totalDays = ((endCal.timeInMillis - startCal.timeInMillis) / 86_400_000L).toInt() + 1

        val buckets = mutableListOf<CashflowPeriodBucket>()
        var cursor = startCal.clone() as Calendar
        while (!cursor.after(endCal)) {
            val bStart = cursor.clone() as Calendar
            val bEnd = cursor.clone() as Calendar
            when {
                totalDays <= 31 -> {}
                totalDays <= 120 -> bEnd.add(Calendar.DAY_OF_YEAR, 6)
                else -> bEnd.set(Calendar.DAY_OF_MONTH, bEnd.getActualMaximum(Calendar.DAY_OF_MONTH))
            }
            if (bEnd.after(endCal)) bEnd.time = endCal.time
            val s = sdf.format(bStart.time)
            val e = sdf.format(bEnd.time)
            val txs = transactions.filter { it.tanggal.trim().take(10) in s..e }
            buckets.add(
                CashflowPeriodBucket(
                    id = "$s..$e",
                    label = when {
                        totalDays <= 31 -> dayLabel.format(bStart.time)
                        totalDays <= 120 -> dayLabel.format(bStart.time)
                        else -> monthLabel.format(bStart.time)
                    },
                    fullDateRange = if (s == e) full.format(bStart.time) else "${full.format(bStart.time)} - ${full.format(bEnd.time)}",
                    masuk = txs.filter { it.tipe.equals("MASUK", ignoreCase = true) }.sumOf { it.nominal },
                    keluar = txs.filter { it.tipe.equals("KELUAR", ignoreCase = true) }.sumOf { it.nominal }
                )
            )
            cursor = bEnd.clone() as Calendar
            cursor.add(Calendar.DAY_OF_YEAR, 1)
        }
        return buckets
    }

    private fun buildDailyBuckets(
        transactions: List<CashflowTransactionEntity>,
        days: Int,
        sdfDate: SimpleDateFormat,
        sdfDayLabel: SimpleDateFormat,
        sdfFullIndo: SimpleDateFormat
    ): List<CashflowPeriodBucket> {
        val buckets = mutableListOf<CashflowPeriodBucket>()
        val cal = Calendar.getInstance()
        cal.set(Calendar.HOUR_OF_DAY, 0)
        cal.set(Calendar.MINUTE, 0)
        cal.set(Calendar.SECOND, 0)
        cal.set(Calendar.MILLISECOND, 0)

        val grouped = transactions.groupBy { it.tanggal.trim().take(10) }

        for (offset in (days - 1) downTo 0) {
            val c = Calendar.getInstance().apply {
                time = cal.time
                add(Calendar.DAY_OF_YEAR, -offset)
            }
            val dateKey = sdfDate.format(c.time)
            val dayTxs = grouped[dateKey] ?: emptyList()
            val masuk = dayTxs.filter { it.tipe.equals("MASUK", ignoreCase = true) }.sumOf { it.nominal }
            val keluar = dayTxs.filter { it.tipe.equals("KELUAR", ignoreCase = true) }.sumOf { it.nominal }

            buckets.add(
                CashflowPeriodBucket(
                    id = dateKey,
                    label = sdfDayLabel.format(c.time),
                    fullDateRange = sdfFullIndo.format(c.time),
                    masuk = masuk,
                    keluar = keluar
                )
            )
        }
        return buckets
    }

    private fun buildWeeklyBuckets(
        transactions: List<CashflowTransactionEntity>,
        weeksCount: Int,
        sdfDate: SimpleDateFormat,
        sdfDayLabel: SimpleDateFormat
    ): List<CashflowPeriodBucket> {
        val buckets = mutableListOf<CashflowPeriodBucket>()
        for (i in (weeksCount - 1) downTo 0) {
            val startCal = Calendar.getInstance().apply {
                add(Calendar.DAY_OF_YEAR, -(i * 7 + 6))
                set(Calendar.HOUR_OF_DAY, 0)
                set(Calendar.MINUTE, 0)
                set(Calendar.SECOND, 0)
            }
            val endCal = Calendar.getInstance().apply {
                add(Calendar.DAY_OF_YEAR, -(i * 7))
                set(Calendar.HOUR_OF_DAY, 23)
                set(Calendar.MINUTE, 59)
                set(Calendar.SECOND, 59)
            }
            val startStr = sdfDate.format(startCal.time)
            val endStr = sdfDate.format(endCal.time)
            val label = if (i == 0) "Mgg Ini" else "W-${i}"
            val rangeLabel = "${sdfDayLabel.format(startCal.time)} - ${sdfDayLabel.format(endCal.time)}"

            val weekTxs = transactions.filter {
                val tDate = it.tanggal.trim().take(10)
                tDate in startStr..endStr
            }
            val masuk = weekTxs.filter { it.tipe.equals("MASUK", ignoreCase = true) }.sumOf { it.nominal }
            val keluar = weekTxs.filter { it.tipe.equals("KELUAR", ignoreCase = true) }.sumOf { it.nominal }

            buckets.add(
                CashflowPeriodBucket(
                    id = "week-$i",
                    label = label,
                    fullDateRange = rangeLabel,
                    masuk = masuk,
                    keluar = keluar
                )
            )
        }
        return buckets
    }

    private fun buildMonthlyBuckets(
        transactions: List<CashflowTransactionEntity>,
        monthsCount: Int,
        sdfMonthKey: SimpleDateFormat,
        sdfMonthLabel: SimpleDateFormat
    ): List<CashflowPeriodBucket> {
        val buckets = mutableListOf<CashflowPeriodBucket>()
        val sdfFullMonth = SimpleDateFormat("MMMM yyyy", Locale("id", "ID"))

        for (i in (monthsCount - 1) downTo 0) {
            val cal = Calendar.getInstance().apply {
                add(Calendar.MONTH, -i)
            }
            val monthKey = sdfMonthKey.format(cal.time)
            val monthTxs = transactions.filter { it.tanggal.trim().startsWith(monthKey) }
            val masuk = monthTxs.filter { it.tipe.equals("MASUK", ignoreCase = true) }.sumOf { it.nominal }
            val keluar = monthTxs.filter { it.tipe.equals("KELUAR", ignoreCase = true) }.sumOf { it.nominal }

            buckets.add(
                CashflowPeriodBucket(
                    id = monthKey,
                    label = sdfMonthLabel.format(cal.time),
                    fullDateRange = sdfFullMonth.format(cal.time),
                    masuk = masuk,
                    keluar = keluar
                )
            )
        }
        return buckets
    }

    // OCR Bukti Transfer
    fun processReceiptOcr(context: Context, imageUri: Uri) {
        viewModelScope.launch {
            _isOcrProcessing.value = true
            try {
                val result = OcrReceiptHelper.parseReceiptImage(context, imageUri)
                _ocrResult.value = result
            } finally {
                _isOcrProcessing.value = false
            }
        }
    }

    fun clearOcrResult() {
        _ocrResult.value = null
    }

    // Catat Transaksi Kas Manual
    fun saveCashTransaction(
        nominal: Double,
        tanggal: String,
        kategori: String,
        tipe: String, // MASUK / KELUAR
        metode: String,
        sumberDana: String?,
        keterangan: String,
        buktiPath: String?,
        onSuccess: () -> Unit
    ) {
        viewModelScope.launch {
            val tx = CashflowTransactionEntity(
                id = "CSH-${System.currentTimeMillis()}-${(100..999).random()}",
                tanggal = tanggal.ifEmpty { Formatters.getCurrentDateStr() },
                nominal = nominal,
                kategori = kategori,
                tipe = tipe,
                metodePembayaran = metode,
                sumberDana = if (metode.equals("Tunai", ignoreCase = true)) null else sumberDana,
                keterangan = keterangan,
                buktiPath = buktiPath,
                invoiceId = null,
                statusApproval = "APPROVED"
            )
            repository.recordManualCashflow(tx)
            onSuccess()
        }
    }

    fun deleteTransaction(tx: CashflowTransactionEntity, onSuccess: () -> Unit, onError: (String) -> Unit) {
        if (!com.gudangku.admin.auth.FirebaseAuthManager.isOwner()) {
            onError("Hanya Owner yang bisa menghapus transaksi kas. Untuk koreksi, catat transaksi pembalik.")
            return
        }
        viewModelScope.launch {
            try {
                repository.deleteManualCashflow(tx)
                onSuccess()
            } catch (e: Exception) {
                onError(e.message ?: "Gagal menghapus transaksi")
            }
        }
    }

    // Ekspor Excel
    fun exportCashflowExcel(context: Context, formatLedger: Boolean): File {
        val txs = getFilteredTransactions()
        val saldoAwal = initialBalance.value?.jumlah ?: 0.0
        val periode = "${_startDate.value} - ${_endDate.value}"

        return if (formatLedger) {
            ExcelService.exportCashflowLedgerBulanan(context, txs, saldoAwal, _selectedPeriod.value)
        } else {
            ExcelService.exportCashflowRingkas(context, txs, saldoAwal, periode)
        }
    }

    fun exportCashflowExcelWithRange(
        context: Context,
        startDate: String,
        endDate: String,
        labelPeriode: String
    ): File {
        val allTxs = allTransactions.value
        val txs = allTxs.filter {
            val d = it.tanggal.trim().take(10)
            d in startDate..endDate
        }.sortedBy { it.tanggal }
        val initBase = initialBalance.value?.jumlah ?: 0.0
        val priorTxs = allTxs.filter {
            val d = it.tanggal.trim().take(10)
            d < startDate
        }
        val priorMasuk = priorTxs.filter { it.tipe.equals("MASUK", ignoreCase = true) }.sumOf { it.nominal }
        val priorKeluar = priorTxs.filter { it.tipe.equals("KELUAR", ignoreCase = true) }.sumOf { it.nominal }
        val saldoAwalBulan = initBase + priorMasuk - priorKeluar

        return ExcelService.exportCashflowRingkas(context, txs, saldoAwalBulan, labelPeriode)
    }

    // Hutang Piutang
    fun saveHutangPiutang(
        tipe: String,
        pihak: String,
        keterangan: String,
        nominal: Double,
        tanggal: String,
        jatuhTempo: String?,
        dpNominal: Double = 0.0,
        dpRekening: String = "BCA",
        onSuccess: () -> Unit
    ) {
        viewModelScope.launch {
            val item = HutangPiutangEntity(
                id = "HP-${System.currentTimeMillis()}-${(100..999).random()}",
                tipe = tipe,
                pihak = pihak,
                keterangan = keterangan,
                nominal = nominal,
                tanggal = tanggal.ifEmpty { Formatters.getCurrentDateStr() },
                jatuhTempo = jatuhTempo,
                status = "Belum Lunas"
            )
            repository.saveHutangPiutang(item)
            if (dpNominal > 0.0) {
                // DP = cicilan pertama, tertaut ke catatan ini sehingga sisanya langsung berkurang
                try {
                    repository.recordHutangPiutangPayment(
                        item.id, dpNominal, item.tanggal,
                        metode = if (dpRekening.contains("Tunai", ignoreCase = true)) "Kas Tunai" else "Transfer Bank $dpRekening",
                        sumberDana = dpRekening.takeUnless { it.contains("Tunai", ignoreCase = true) },
                        catatan = "Uang muka"
                    )
                } catch (e: Exception) {
                    notify(e.message ?: "DP gagal dicatat")
                }
            }
            onSuccess()
        }
    }

    /** Membuka kembali catatan yang ditandai lunas tanpa pembayaran (data lama). */
    fun toggleHutangPiutangStatus(id: String, isLunas: Boolean) {
        viewModelScope.launch {
            try {
                repository.setHutangPiutangLunas(id, isLunas)
            } catch (e: Exception) {
                notify(e.message ?: "Gagal mengubah status")
            }
        }
    }

    fun deleteHutangPiutang(id: String, onSuccess: () -> Unit = {}) {
        if (!com.gudangku.admin.auth.FirebaseAuthManager.isOwner()) {
            notify("Hanya Owner yang bisa menghapus catatan utang/piutang.")
            return
        }
        if (id.startsWith(INVOICE_PIUTANG_PREFIX)) {
            notify("Piutang ini berasal dari pesanan. Batalkan lewat halaman pesanannya.")
            return
        }
        viewModelScope.launch {
            try {
                repository.deleteHutangPiutang(id)
                onSuccess()
            } catch (e: Exception) {
                notify(e.message ?: "Gagal menghapus")
            }
        }
    }

    /**
     * Satu pintu pelunasan dari layar utang/piutang. Piutang pesanan dicatat sebagai pembayaran pesanan,
     * catatan manual sebagai cicilan. Keduanya otomatis mencatat kas di rekening yang dipilih.
     */
    /** Nomor WA pihak: piutang pesanan -> customer pesanan itu; piutang manual -> customer bernama sama; hutang -> kontak supplier. */
    suspend fun nomorWa(item: HutangPiutangEntity): String {
        val phone = if (item.tipe.equals("PIUTANG", ignoreCase = true)) {
            val dariPesanan = item.id.takeIf { it.startsWith(INVOICE_PIUTANG_PREFIX) }
                ?.let { repository.getInvoiceWithDetails(it.removePrefix(INVOICE_PIUTANG_PREFIX))?.customer }
            (dariPesanan ?: repository.getAllCustomersFlow().first()
                .firstOrNull { it.namaCustomer.equals(item.pihak, ignoreCase = true) || it.namaBisnis.equals(item.pihak, ignoreCase = true) })?.phone
        } else {
            repository.getAllSuppliersFlow().first().firstOrNull { it.nama.equals(item.pihak, ignoreCase = true) }?.kontak
        }
        return com.gudangku.admin.utils.PenawaranHarga.normalisasiNomor(phone)
    }

    fun recordPelunasan(item: HutangPiutangEntity, jumlah: Double, rekening: String, buktiPath: String? = null, onSuccess: () -> Unit = {}) {
        val tunai = isRekeningTunai(rekening)
        val metode = if (tunai) "Kas Tunai" else "Transfer Bank $rekening"
        val sumberDana = rekening.takeIf { !tunai }
        val today = Formatters.getCurrentDateStr()
        viewModelScope.launch {
            try {
                if (item.id.startsWith(INVOICE_PIUTANG_PREFIX)) {
                    repository.recordInvoicePaymentWithProof(
                        invoiceId = item.id.removePrefix(INVOICE_PIUTANG_PREFIX),
                        jumlah = jumlah, tanggal = today, metode = metode, buktiPath = buktiPath, sumberDana = sumberDana
                    )
                } else {
                    repository.recordHutangPiutangPayment(item.id, jumlah, today, metode, sumberDana, buktiPath = buktiPath)
                }
                notify("Pembayaran ${Formatters.formatRupiah(jumlah)} tercatat di $rekening")
                onSuccess()
            } catch (e: Exception) {
                notify(e.message ?: "Gagal mencatat pembayaran")
            }
        }
    }

    fun recordInternalTransfer(dari: String, ke: String, nominal: Double, keterangan: String, onSuccess: () -> Unit = {}) {
        viewModelScope.launch {
            try {
                repository.recordInternalTransfer(dari, ke, nominal, Formatters.getCurrentDateStr(), keterangan)
                notify("Dana ${Formatters.formatRupiah(nominal)} dipindah dari $dari ke $ke")
                onSuccess()
            } catch (e: Exception) {
                notify(e.message ?: "Gagal memindah dana")
            }
        }
    }

    fun completeSupplierInvoice(item: HutangPiutangEntity, nomor: String, tanggal: String, biaya: Double, potongan: Double, onSuccess: () -> Unit = {}) {
        viewModelScope.launch {
            try {
                repository.completeSupplierInvoice(item.id, nomor, tanggal, biaya, potongan)
                notify("Faktur ${nomor.trim()} tersimpan")
                onSuccess()
            } catch (e: Exception) {
                notify(e.message ?: "Gagal menyimpan faktur")
            }
        }
    }

    private fun notify(message: String) {
        android.widget.Toast.makeText(getApplication(), message, android.widget.Toast.LENGTH_LONG).show()
    }

    // Bank Reconciliation (Persistent Room DB)
    fun insertBankMutation(
        tanggal: String,
        nominal: Double,
        keterangan: String,
        onDone: () -> Unit = {}
    ) {
        viewModelScope.launch {
            val entity = BankMutationEntity(
                id = "BM-${System.currentTimeMillis()}-${(100..999).random()}",
                tanggal = tanggal,
                nominal = nominal,
                keterangan = keterangan,
                isMatched = false,
                matchedTransactionId = null
            )
            repository.insertBankMutation(entity)
            repository.runPersistentBankReconciliation()
            onDone()
        }
    }

    fun updateBankMutation(mutation: BankMutationEntity, onDone: () -> Unit = {}) {
        viewModelScope.launch {
            repository.updateBankMutation(mutation)
            repository.runPersistentBankReconciliation()
            onDone()
        }
    }

    fun deleteBankMutation(id: String, onDone: () -> Unit = {}) {
        viewModelScope.launch {
            repository.deleteBankMutation(id)
            onDone()
        }
    }

    fun rematchBankMutations(onDone: () -> Unit = {}) {
        viewModelScope.launch {
            repository.runPersistentBankReconciliation()
            onDone()
        }
    }

    fun autoMatchBankMutations(onDone: (Int) -> Unit = {}) {
        viewModelScope.launch {
            repository.runPersistentBankReconciliation()
            val matched = bankMutations.value.count { it.isMatched }
            onDone(matched)
        }
    }

    fun saveTransaction(
        tipe: String,
        nominal: Double,
        kategori: String,
        keterangan: String,
        metodePembayaran: String = "Tunai",
        sumberDana: String? = null,
        tanggal: String = "",
        receiptUri: String? = null,
        onSuccess: () -> Unit = {}
    ) {
        saveCashTransaction(
            nominal = nominal,
            tanggal = tanggal.ifEmpty { com.gudangku.admin.utils.Formatters.getCurrentDateStr() },
            kategori = kategori,
            tipe = tipe,
            metode = metodePembayaran,
            sumberDana = sumberDana,
            keterangan = keterangan,
            buktiPath = receiptUri,
            onSuccess = onSuccess
        )
    }

    fun addBankMutationManual(tanggal: String, nominal: Double, keterangan: String) {
        insertBankMutation(tanggal, nominal, keterangan)
    }

    // Backward-compatibility
    fun setInitialBalance(amount: Double, date: String) {
        viewModelScope.launch {
            repository.setInitialBalance(amount, date)
        }
    }

    fun recordExpense(
        tanggal: String,
        kategori: String,
        jumlah: Double,
        keterangan: String,
        onDone: () -> Unit
    ) {
        saveCashTransaction(
            nominal = jumlah,
            tanggal = tanggal,
            kategori = kategori,
            tipe = "KELUAR",
            metode = "Tunai",
            sumberDana = null,
            keterangan = keterangan,
            buktiPath = null,
            onSuccess = onDone
        )
    }
}
