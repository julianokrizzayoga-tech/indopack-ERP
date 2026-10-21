package com.gudangku.admin.ui.screens.dashboard

import android.app.Application
import androidx.lifecycle.AndroidViewModel
import androidx.lifecycle.viewModelScope
import com.gudangku.admin.GudangKuApp
import com.gudangku.admin.data.local.entities.ActivityLogEntity
import com.gudangku.admin.data.local.entities.ProductionTaskEntity
import com.gudangku.admin.data.repository.DashboardMetrics
import kotlinx.coroutines.flow.*
import kotlinx.coroutines.launch

class DashboardViewModel(application: Application) : AndroidViewModel(application) {
    private val repository = (application as GudangKuApp).repository

    private val _metrics = MutableStateFlow<DashboardMetrics?>(null)
    val metrics: StateFlow<DashboardMetrics?> = _metrics.asStateFlow()

    private val _recentLogs = MutableStateFlow<List<ActivityLogEntity>>(emptyList())
    val recentLogs: StateFlow<List<ActivityLogEntity>> = _recentLogs.asStateFlow()

    private val _isLoading = MutableStateFlow(true)
    val isLoading: StateFlow<Boolean> = _isLoading.asStateFlow()

    private val _tindakan = MutableStateFlow<List<com.gudangku.admin.data.repository.Tindakan>>(emptyList())
    val tindakan: StateFlow<List<com.gudangku.admin.data.repository.Tindakan>> = _tindakan.asStateFlow()

    private val _pendingApprovalsCount = MutableStateFlow(0)
    val pendingApprovalsCount: StateFlow<Int> = _pendingApprovalsCount.asStateFlow()

    val runningProductionTasks: StateFlow<List<ProductionTaskEntity>> =
        repository.getAllProductionTasksFlow()
            .map { list ->
                list.filter { it.status.equals("Proses", ignoreCase = true) }
            }.stateIn(viewModelScope, SharingStarted.WhileSubscribed(5000), emptyList())

    /** Kapasitas produksi dalam jam (screening + printing), sama dengan layar Jadwal Produksi. */
    val jadwal: StateFlow<com.gudangku.admin.data.repository.IndopackRepository.HasilJadwal?> =
        combine(repository.getAllProductionTasksFlow(), repository.getCompanyProfileFlow()) { t, p -> repository.susunJadwal(t, p) }
            .flowOn(kotlinx.coroutines.Dispatchers.Default)
            .stateIn(viewModelScope, SharingStarted.WhileSubscribed(5000), null)

    /** Barang jual (bukan bahan/arsip) yang stoknya di bawah batas minimal, paling kritis dulu. */
    val stokMenipis: StateFlow<List<com.gudangku.admin.data.local.entities.ProductEntity>> =
        repository.getAllProductsFlow().map { ps ->
            ps.filter { !it.isArchived && it.reorderPoint > 0 && it.stockQty <= it.reorderPoint && !it.kategori.contains("bahan", ignoreCase = true) }
                .sortedBy { it.stockQty.toDouble() / it.reorderPoint }
        }.stateIn(viewModelScope, SharingStarted.WhileSubscribed(5000), emptyList())

    init {
        observeTindakan()
        loadData()
        observePendingApprovals()
        observeActivityLogs()
    }

    private fun observeActivityLogs() {
        viewModelScope.launch {
            repository.getActivityLogsFlow().collect { logs ->
                _recentLogs.value = logs.take(8)
            }
        }
    }

    private fun observePendingApprovals() {
        viewModelScope.launch {
            kotlinx.coroutines.flow.combine(
                repository.getPendingApprovalTransactionsFlow(),
                repository.getPendingApprovalInvoicesFlow()
            ) { txs, invs ->
                txs.size + invs.size
            }.collect { count ->
                _pendingApprovalsCount.value = count
                muatTindakan()
            }
        }
    }

    private suspend fun muatTindakan() {
        try {
            val daftar = repository.perluTindakan().toMutableList()
            // Owner: jurnal yang tidak cocok dengan data operasional = ada data bolong
            if (com.gudangku.admin.auth.FirebaseAuthManager.isOwner()) {
                val hariIni = java.time.LocalDate.now()
                val cekGagal = repository.laporanJurnal(hariIni.withDayOfMonth(1).toString(), hariIni.toString())?.cek?.count { !it.cocok } ?: 0
                if (cekGagal > 0) {
                    daftar += com.gudangku.admin.data.repository.Tindakan("Data akuntansi perlu dicek", "Ada selisih jurnal vs data (lihat Laporan)", cekGagal, "reports")
                }
            }
            _tindakan.value = daftar
        } catch (e: Exception) {
            e.printStackTrace()
        }
    }

    /** Perlu Tindakan ikut berubah saat pesanan, pembayaran, utang, atau task produksi berubah. */
    private fun observeTindakan() {
        viewModelScope.launch {
            combine(
                repository.getAllInvoicesFlow(),
                repository.getAllPaymentsFlow(),
                repository.getAllHutangPiutangFlow(),
                repository.getAllProductionTasksFlow()
            ) { _, _, _, _ -> Unit }.collectLatest {
                kotlinx.coroutines.delay(500)
                muatTindakan()
            }
        }
    }

    fun loadData() {
        viewModelScope.launch {
            _isLoading.value = true
            try {
                muatTindakan()
                _metrics.value = repository.getDashboardMetrics()
            } catch (e: Exception) {
                e.printStackTrace()
            } finally {
                _isLoading.value = false
            }
        }
    }
}
