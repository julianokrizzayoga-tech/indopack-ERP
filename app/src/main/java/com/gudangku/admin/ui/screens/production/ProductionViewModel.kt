package com.gudangku.admin.ui.screens.production

import android.app.Application
import androidx.lifecycle.AndroidViewModel
import androidx.lifecycle.viewModelScope
import com.gudangku.admin.GudangKuApp
import com.gudangku.admin.data.local.entities.ProductionTaskEntity
import com.gudangku.admin.data.repository.ALASAN_REJECT_BAWAAN
import com.gudangku.admin.data.repository.ALASAN_TELAT_BAWAAN
import com.gudangku.admin.data.repository.IndopackRepository
import com.gudangku.admin.data.repository.daftarAlasan
import com.gudangku.admin.utils.Formatters
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.*
import kotlinx.coroutines.launch
import java.text.SimpleDateFormat
import java.util.*

class ProductionViewModel(application: Application) : AndroidViewModel(application) {
    private val repository = (application as GudangKuApp).repository

    val allTasks = repository.getAllProductionTasksFlow()
        .stateIn(viewModelScope, SharingStarted.WhileSubscribed(5000), emptyList())

    val companyProfile = repository.getCompanyProfileFlow()
        .stateIn(viewModelScope, SharingStarted.WhileSubscribed(5000), null)

    val products = repository.getAllProductsFlow()
        .stateIn(viewModelScope, SharingStarted.WhileSubscribed(5000), emptyList())

    /** Jadwal dalam jam (screening + printing) disusun maju dari hari ini, ala Odoo work center. */
    val jadwal: StateFlow<IndopackRepository.HasilJadwal?> = combine(allTasks, companyProfile) { t, p -> repository.susunJadwal(t, p) }
        .flowOn(Dispatchers.Default)
        .stateIn(viewModelScope, SharingStarted.WhileSubscribed(5000), null)

    val alasanTelat = companyProfile.map { daftarAlasan(it?.alasanTelat, ALASAN_TELAT_BAWAAN) }
        .stateIn(viewModelScope, SharingStarted.WhileSubscribed(5000), ALASAN_TELAT_BAWAAN)
    val alasanReject = companyProfile.map { daftarAlasan(it?.alasanReject, ALASAN_REJECT_BAWAAN) }
        .stateIn(viewModelScope, SharingStarted.WhileSubscribed(5000), ALASAN_REJECT_BAWAAN)

    val runningTasks: StateFlow<List<ProductionTaskEntity>> = allTasks.map { list ->
        list.filter { it.status.equals("Proses", ignoreCase = true) }
    }.stateIn(viewModelScope, SharingStarted.WhileSubscribed(5000), emptyList())

    val completedTasksToday: StateFlow<List<ProductionTaskEntity>> = allTasks.map { list ->
        val cal = Calendar.getInstance()
        cal.set(Calendar.HOUR_OF_DAY, 0)
        cal.set(Calendar.MINUTE, 0)
        cal.set(Calendar.SECOND, 0)
        cal.set(Calendar.MILLISECOND, 0)
        val startOfDay = cal.timeInMillis

        cal.set(Calendar.HOUR_OF_DAY, 23)
        cal.set(Calendar.MINUTE, 59)
        cal.set(Calendar.SECOND, 59)
        cal.set(Calendar.MILLISECOND, 999)
        val endOfDay = cal.timeInMillis

        list.filter { task ->
            task.status.equals("Selesai", ignoreCase = true) &&
                    task.selesaiTimestamp != null &&
                    task.selesaiTimestamp in startOfDay..endOfDay
        }.sortedByDescending { it.selesaiTimestamp }
    }.stateIn(viewModelScope, SharingStarted.WhileSubscribed(5000), emptyList())

    // Filter Riwayat Task Selesai
    private val _completedTimeFilter = MutableStateFlow("Hari Ini") // "Hari Ini", "7 Hari Terakhir", "Bulan Ini", "Semua"
    val completedTimeFilter: StateFlow<String> = _completedTimeFilter.asStateFlow()

    private val _completedOperatorFilter = MutableStateFlow<String?>(null)
    val completedOperatorFilter: StateFlow<String?> = _completedOperatorFilter.asStateFlow()

    fun setCompletedTimeFilter(filter: String) { _completedTimeFilter.value = filter }
    fun setCompletedOperatorFilter(operator: String?) { _completedOperatorFilter.value = operator }

    val completedOperators: StateFlow<List<String>> = allTasks.map { list ->
        list.filter { it.status.equals("Selesai", ignoreCase = true) }
            .mapNotNull { it.operator?.trim() }
            .filter { it.isNotBlank() }
            .distinct()
            .sorted()
    }.stateIn(viewModelScope, SharingStarted.WhileSubscribed(5000), emptyList())

    val filteredCompletedTasks: StateFlow<List<ProductionTaskEntity>> = combine(
        allTasks,
        _completedTimeFilter,
        _completedOperatorFilter
    ) { list, timeFilter, operatorFilter ->
        val now = System.currentTimeMillis()
        val cal = Calendar.getInstance()

        val filteredByTime = list.filter { task ->
            if (!task.status.equals("Selesai", ignoreCase = true)) return@filter false
            val timestamp = task.selesaiTimestamp ?: task.createdAt

            when (timeFilter) {
                "Hari Ini" -> {
                    cal.timeInMillis = now
                    cal.set(Calendar.HOUR_OF_DAY, 0)
                    cal.set(Calendar.MINUTE, 0)
                    cal.set(Calendar.SECOND, 0)
                    cal.set(Calendar.MILLISECOND, 0)
                    val startOfDay = cal.timeInMillis
                    timestamp >= startOfDay
                }
                "7 Hari Terakhir" -> {
                    val sevenDaysAgo = now - (7L * 24 * 60 * 60 * 1000)
                    timestamp >= sevenDaysAgo
                }
                "Bulan Ini" -> {
                    cal.timeInMillis = now
                    cal.set(Calendar.DAY_OF_MONTH, 1)
                    cal.set(Calendar.HOUR_OF_DAY, 0)
                    cal.set(Calendar.MINUTE, 0)
                    cal.set(Calendar.SECOND, 0)
                    cal.set(Calendar.MILLISECOND, 0)
                    val startOfMonth = cal.timeInMillis
                    timestamp >= startOfMonth
                }
                else -> true // "Semua"
            }
        }

        val filteredByOperator = if (operatorFilter == null) {
            filteredByTime
        } else {
            filteredByTime.filter { it.operator.equals(operatorFilter, ignoreCase = true) }
        }

        filteredByOperator.sortedByDescending { it.selesaiTimestamp ?: it.createdAt }
    }.stateIn(viewModelScope, SharingStarted.WhileSubscribed(5000), emptyList())

    private val _searchQuery = MutableStateFlow("")
    val searchQuery: StateFlow<String> = _searchQuery.asStateFlow()

    private val _statusFilter = MutableStateFlow("Semua") // Semua, Menunggu, Proses, Selesai
    val statusFilter: StateFlow<String> = _statusFilter.asStateFlow()

    private val _urgencyFilter = MutableStateFlow<String?>(null) // Urgent, Tinggi, Sedang, Rendah, null
    val urgencyFilter: StateFlow<String?> = _urgencyFilter.asStateFlow()

    private val _hideCompleted = MutableStateFlow(false)
    val hideCompleted: StateFlow<Boolean> = _hideCompleted.asStateFlow()

    fun setSearchQuery(query: String) { _searchQuery.value = query }
    fun setStatusFilter(status: String) { _statusFilter.value = status }
    fun setUrgencyFilter(urgency: String?) { _urgencyFilter.value = urgency }
    fun toggleHideCompleted() { _hideCompleted.value = !_hideCompleted.value }

    fun normalizeDate(raw: String): String {
        val trimmed = raw.trim()
        if (trimmed.isEmpty()) return ""
        if (trimmed.contains("/")) {
            val parts = trimmed.split("/")
            if (parts.size == 3) {
                val day = parts[0].padStart(2, '0')
                val month = parts[1].padStart(2, '0')
                val year = parts[2]
                return "$year-$month-$day"
            }
        }
        return trimmed
    }

    /**
     * Hybrid Sorting Algorithm IndoPack:
     * 1. Bobot Urgensi (Urgent = 100, Tinggi = 75, Sedang = 50, Rendah = 25)
     * 2. Status (Proses > Menunggu > Selesai)
     * 3. Kedekatan Deadline Tanggal & Jam
     * 4. CreatedAt terbaru
     */
    fun getSortedAndFilteredTasks(tasks: List<ProductionTaskEntity> = allTasks.value): List<ProductionTaskEntity> {
        val q = _searchQuery.value.trim().lowercase()
        val s = _statusFilter.value
        val u = _urgencyFilter.value
        val hideDone = _hideCompleted.value

        return tasks.filter { task ->
            val matchQuery = q.isEmpty() ||
                    task.namaBarang.lowercase().contains(q) ||
                    task.kodeBarang.lowercase().contains(q) ||
                    task.nomorTask.lowercase().contains(q) ||
                    (task.catatan?.lowercase()?.contains(q) == true)

            val matchStatus = when (s) {
                "Semua" -> true
                else -> task.status.equals(s, ignoreCase = true)
            }

            val matchUrgency = u == null ||
                    task.urgency.equals(u, ignoreCase = true) ||
                    (u.equals("Sedang", ignoreCase = true) && task.urgency.equals("Normal", ignoreCase = true))
            val matchHideDone = !hideDone || task.status != "Selesai"

            matchQuery && matchStatus && matchUrgency && matchHideDone
        }.sortedWith(
            compareByDescending<ProductionTaskEntity> { getStatusWeight(it.status) }
                .thenByDescending { getUrgencyWeight(it.urgency) }
                .thenBy { normalizeDate(it.deadlineTanggal) }
                .thenBy { it.deadlineJam }
                .thenByDescending { it.createdAt }
        )
    }

    private fun getUrgencyWeight(urgency: String): Int = when (urgency.lowercase()) {
        "urgent" -> 100
        "tinggi" -> 75
        "sedang" -> 50
        "normal" -> 50
        "rendah" -> 25
        else -> 25
    }

    private fun getStatusWeight(status: String): Int = when (status.lowercase()) {
        "terkendala" -> 35
        "proses" -> 30
        "menunggu" -> 20
        "selesai" -> 10
        else -> 0
    }

    fun startTask(taskId: String, operatorName: String) {
        viewModelScope.launch {
            repository.startProductionTask(taskId, operatorName)
        }
    }

    fun updateTaskStatus(
        taskId: String,
        newStatus: String,
        alasanKendala: String? = null,
        buktiFotoSelesai: String? = null,
        qtyReject: Int = 0,
        hasilQc: String? = null,
        alasanTelat: String? = null,
        alasanReject: String? = null,
        qtyLebih: Int = 0
    ) {
        viewModelScope.launch {
            repository.updateProductionTaskStatus(taskId, newStatus, alasanKendala, buktiFotoSelesai, qtyReject, hasilQc, alasanTelat, alasanReject, qtyLebih)
        }
    }

    fun updateTaskDeadline(taskId: String, newDeadlineDate: String, newDeadlineTime: String? = null) {
        viewModelScope.launch {
            val task = allTasks.value.find { it.id == taskId } ?: return@launch
            val updated = task.copy(
                deadlineTanggal = newDeadlineDate,
                deadlineJam = newDeadlineTime ?: task.deadlineJam
            )
            repository.saveProductionTask(updated)
        }
    }

    fun updateTaskUrgency(taskId: String, newUrgency: String) {
        viewModelScope.launch {
            repository.updateProductionTaskUrgency(taskId, newUrgency)
        }
    }

    fun deleteTask(taskId: String) {
        viewModelScope.launch {
            repository.deleteProductionTask(taskId)
        }
    }

    fun createManualTask(
        kodeBarang: String,
        namaBarang: String,
        qty: Int,
        deadlineTanggal: String,
        deadlineJam: String,
        urgency: String,
        catatan: String?,
        operator: String?,
        onSuccess: () -> Unit,
        onError: (String) -> Unit = {}
    ) {
        viewModelScope.launch {
            try {
                val normalizedDate = normalizeDate(deadlineTanggal).ifEmpty { Formatters.getCurrentDateStr() }
                val cleanUrgency = when (urgency.trim().lowercase()) {
                    "urgent" -> "Urgent"
                    "tinggi" -> "Tinggi"
                    "rendah" -> "Rendah"
                    else -> "Sedang"
                }
                val taskNumber = "PRD-${SimpleDateFormat("yyMMdd-HHmm", Locale.getDefault()).format(Date())}-${(100..999).random()}"
                val task = ProductionTaskEntity(
                    id = "TASK-${System.currentTimeMillis()}-${(100..999).random()}",
                    nomorTask = taskNumber,
                    kodeBarang = kodeBarang.ifBlank { "CUSTOM" },
                    namaBarang = namaBarang.trim(),
                    qtyTarget = qty,
                    deadlineTanggal = normalizedDate,
                    deadlineJam = deadlineJam.ifEmpty { "17:00" },
                    urgency = cleanUrgency,
                    isAutoMTO = false,
                    status = "Menunggu",
                    catatan = catatan,
                    operator = operator,
                    createdAt = System.currentTimeMillis()
                )
                repository.saveProductionTask(task)
                onSuccess()
            } catch (e: Exception) {
                onError(e.message ?: "Gagal menyimpan task produksi")
            }
        }
    }

    fun reorderTasks(tasks: List<ProductionTaskEntity>) {
        viewModelScope.launch {
            repository.reorderProductionTasks(tasks)
        }
    }

    fun aturJamTanggal(tanggal: java.time.LocalDate, jam: Double?) {
        viewModelScope.launch { repository.aturJamKerjaTanggal(tanggal, jam) }
    }

    fun simpanAturanProduksi(jamKerja: Double, screenBaru: Double, screenAda: Double, cup: Int, bowl: Int, telat: List<String>, reject: List<String>) {
        viewModelScope.launch { repository.simpanAturanProduksi(jamKerja, screenBaru, screenAda, cup, bowl, telat, reject) }
    }

    suspend fun kecepatanNyata() = repository.kecepatanNyata()

    /** Sebelum dijadikan Urgent: order mana yang jadi lewat deadline karena antreannya tergeser. */
    fun cekDampakUrgent(taskId: String, onHasil: (List<ProductionTaskEntity>) -> Unit) {
        viewModelScope.launch { onHasil(repository.dampakUrgent(taskId)) }
    }

    fun aturLogoBaru(taskId: String, logoBaru: Boolean) {
        viewModelScope.launch { repository.aturLogoBaru(taskId, logoBaru) }
    }

    /** Sisa sablon customer pesanan task ini untuk barang yang sama (0 kalau tidak ada / bukan dari pesanan). */
    suspend fun sisaSablonUntuk(task: ProductionTaskEntity): Int {
        val customer = repository.customerUntukTask(task.id) ?: return 0
        return repository.sisaSablonCustomer(customer.id).firstOrNull { it.kodeBarang == task.kodeBarang }?.qty ?: 0
    }

    fun pakaiSisaSablon(taskId: String, qty: Int, onSelesai: (String?) -> Unit) {
        viewModelScope.launch {
            onSelesai(runCatching { repository.pakaiSisaSablon(taskId, qty) }.exceptionOrNull()?.message)
        }
    }
}
