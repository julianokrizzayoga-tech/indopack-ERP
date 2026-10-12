package com.gudangku.admin.ui.screens.suratjalan

import android.app.Application
import androidx.lifecycle.AndroidViewModel
import androidx.lifecycle.viewModelScope
import com.gudangku.admin.GudangKuApp
import com.gudangku.admin.data.local.entities.SuratJalanEntity
import com.gudangku.admin.data.repository.InvoiceWithDetails
import com.gudangku.admin.utils.Formatters
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.stateIn
import kotlinx.coroutines.launch

class SuratJalanViewModel(application: Application) : AndroidViewModel(application) {
    private val repository = (application as GudangKuApp).repository

    val allSuratJalan = repository.getAllSuratJalanFlow()
        .stateIn(viewModelScope, SharingStarted.WhileSubscribed(5000), emptyList())

    private val _targetInvoiceDetails = MutableStateFlow<InvoiceWithDetails?>(null)
    val targetInvoiceDetails: StateFlow<InvoiceWithDetails?> = _targetInvoiceDetails.asStateFlow()

    private val _invoiceMap = MutableStateFlow<Map<String, InvoiceWithDetails>>(emptyMap())
    val invoiceMap: StateFlow<Map<String, InvoiceWithDetails>> = _invoiceMap.asStateFlow()

    init {
        viewModelScope.launch {
            allSuratJalan.collect { list ->
                val currentMap = _invoiceMap.value.toMutableMap()
                var hasNew = false
                for (sj in list) {
                    if (!currentMap.containsKey(sj.invoiceId)) {
                        val details = repository.getInvoiceWithDetails(sj.invoiceId)
                        if (details != null) {
                            currentMap[sj.invoiceId] = details
                            hasNew = true
                        }
                    }
                }
                if (hasNew || currentMap.size != _invoiceMap.value.size) {
                    _invoiceMap.value = currentMap
                }
            }
        }
    }

    private val _nextSjNumber = MutableStateFlow("")
    val nextSjNumber: StateFlow<String> = _nextSjNumber.asStateFlow()

    private val _isSaving = MutableStateFlow(false)
    val isSaving: StateFlow<Boolean> = _isSaving.asStateFlow()

    fun loadInvoiceForSuratJalan(invoiceId: String) {
        viewModelScope.launch {
            _targetInvoiceDetails.value = repository.getInvoiceWithDetails(invoiceId)
            _nextSjNumber.value = repository.generateNextSuratJalanNumber()
        }
    }

    fun submitSuratJalan(
        invoiceId: String,
        jamDatang: String?,
        jamKeluar: String?,
        namaKurir: String?,
        catatan: String?,
        namaPenerima: String?,
        namaKepalaGudang: String?,
        onSuccess: (SuratJalanEntity) -> Unit
    ) {
        viewModelScope.launch {
            _isSaving.value = true
            val sjId = "SJ-${System.currentTimeMillis()}"
            val sjNumber = _nextSjNumber.value.ifEmpty { repository.generateNextSuratJalanNumber() }

            val sj = SuratJalanEntity(
                id = sjId,
                nomorSuratJalan = sjNumber,
                invoiceId = invoiceId,
                tanggal = Formatters.getCurrentDateStr(),
                jamDatang = jamDatang,
                jamKeluar = jamKeluar,
                namaKurir = namaKurir,
                catatan = catatan ?: "CLOSED",
                namaPenerima = namaPenerima,
                namaKepalaGudang = namaKepalaGudang ?: "Kepala Gudang Indopack"
            )

            repository.createSuratJalan(sj)
            _isSaving.value = false
            onSuccess(sj)
        }
    }

    fun updateKurir(
        suratJalanId: String,
        namaKurir: String,
        nomorKendaraan: String? = null,
        catatan: String? = null,
        onDone: () -> Unit = {}
    ) {
        viewModelScope.launch {
            val courierFormatted = if (nomorKendaraan.isNullOrBlank()) {
                namaKurir.trim()
            } else {
                "${namaKurir.trim()} - Plat: ${nomorKendaraan.trim()}"
            }
            repository.updateSuratJalanKurir(suratJalanId, courierFormatted, catatan)
            onDone()
        }
    }

    fun confirmDeliveryReceipt(
        suratJalanId: String,
        namaPenerima: String,
        buktiFotoPath: String? = null,
        isCodPaid: Boolean = false,
        onDone: () -> Unit = {}
    ) {
        viewModelScope.launch {
            repository.confirmDeliveryReceipt(
                suratJalanId = suratJalanId,
                namaPenerima = namaPenerima,
                buktiFotoPath = buktiFotoPath,
                isCodPaid = isCodPaid
            )
            onDone()
        }
    }
}
