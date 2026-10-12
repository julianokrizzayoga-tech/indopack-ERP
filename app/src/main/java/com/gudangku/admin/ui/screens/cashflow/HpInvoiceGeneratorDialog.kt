package com.gudangku.admin.ui.screens.cashflow

import android.app.DatePickerDialog
import android.net.Uri
import android.widget.Toast
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import coil.compose.AsyncImage
import com.gudangku.admin.data.local.entities.CompanyProfileEntity
import com.gudangku.admin.data.local.entities.HutangPiutangEntity
import com.gudangku.admin.ui.components.FullScreenImageViewer
import com.gudangku.admin.ui.theme.*
import com.gudangku.admin.utils.Formatters
import com.gudangku.admin.utils.HpInvoiceData
import com.gudangku.admin.utils.HpInvoiceItem
import com.gudangku.admin.utils.HpInvoicePdfGenerator
import com.gudangku.admin.utils.StorageHelper
import kotlinx.coroutines.launch
import java.io.File
import java.text.SimpleDateFormat
import java.util.*

private class EditableHpItem(
    val id: String = UUID.randomUUID().toString(),
    deskripsi: String = "",
    qtyStr: String = "1",
    satuan: String = "Pcs",
    hargaStr: String = "",
    isLumpSum: Boolean = false,
    totalNominalStr: String = ""
) {
    var deskripsi by mutableStateOf(deskripsi)
    var isLumpSum by mutableStateOf(isLumpSum)
    var qtyStr by mutableStateOf(qtyStr)
    var satuan by mutableStateOf(satuan)
    var hargaStr by mutableStateOf(hargaStr)
    var totalNominalStr by mutableStateOf(totalNominalStr)

    val qty: Double get() = qtyStr.replace(',', '.').toDoubleOrNull() ?: 1.0
    val harga: Double get() = Formatters.parseInputRibuan(hargaStr)
    val totalNominal: Double get() = Formatters.parseInputRibuan(totalNominalStr)
    val subtotal: Double get() = if (isLumpSum) totalNominal else (qty * harga)
}

@Composable
private fun HpProofPhotoCard(
    title: String,
    proofPath: String?,
    isRecommended: Boolean,
    cardBg: Color,
    borderCol: Color,
    textPrimary: Color,
    textSecondary: Color,
    accentColor: Color,
    onPickPhoto: () -> Unit,
    onPreviewPhoto: () -> Unit,
    onRemovePhoto: () -> Unit
) {
    if (proofPath.isNullOrBlank()) {
        Surface(
            shape = RoundedCornerShape(10.dp),
            color = cardBg,
            border = androidx.compose.foundation.BorderStroke(
                1.dp,
                if (isRecommended) ApexRed.copy(alpha = 0.5f) else borderCol
            ),
            modifier = Modifier
                .fillMaxWidth()
                .clip(RoundedCornerShape(10.dp))
                .clickable { onPickPhoto() }
        ) {
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = 14.dp, vertical = 12.dp),
                verticalAlignment = Alignment.CenterVertically
            ) {
                Surface(
                    shape = RoundedCornerShape(8.dp),
                    color = if (isRecommended) ApexRedContainer else SurfaceContainerLow,
                    border = androidx.compose.foundation.BorderStroke(1.dp, if (isRecommended) ApexRed.copy(alpha = 0.4f) else borderCol),
                    modifier = Modifier.size(42.dp)
                ) {
                    Box(contentAlignment = Alignment.Center) {
                        Icon(
                            Icons.Default.Image,
                            contentDescription = null,
                            tint = if (isRecommended) ApexRed else accentColor,
                            modifier = Modifier.size(20.dp)
                        )
                    }
                }
                Spacer(modifier = Modifier.width(12.dp))
                Column(modifier = Modifier.weight(1f)) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Text(
                            text = title,
                            fontSize = 12.sp,
                            fontWeight = FontWeight.Bold,
                            color = textPrimary
                        )
                    }
                    Spacer(modifier = Modifier.height(2.dp))
                    Text(
                        text = "Format JPG, PNG • Ketuk untuk pilih dari galeri",
                        fontSize = 10.sp,
                        color = textSecondary
                    )
                }
                Surface(
                    shape = RoundedCornerShape(6.dp),
                    color = if (isRecommended) ApexRedContainer else SurfaceContainerLow,
                    border = androidx.compose.foundation.BorderStroke(0.8.dp, if (isRecommended) ApexRed.copy(alpha = 0.5f) else borderCol)
                ) {
                    Row(
                        modifier = Modifier.padding(horizontal = 8.dp, vertical = 5.dp),
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Icon(Icons.Default.UploadFile, contentDescription = null, modifier = Modifier.size(13.dp), tint = if (isRecommended) ApexRed else textPrimary)
                        Spacer(modifier = Modifier.width(4.dp))
                        Text("Pilih Foto", fontSize = 10.sp, fontWeight = FontWeight.Bold, color = if (isRecommended) ApexRed else textPrimary)
                    }
                }
            }
        }
    } else {
        Surface(
            shape = RoundedCornerShape(10.dp),
            color = cardBg,
            border = androidx.compose.foundation.BorderStroke(1.dp, borderCol),
            modifier = Modifier.fillMaxWidth()
        ) {
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(10.dp),
                verticalAlignment = Alignment.CenterVertically
            ) {
                Box(
                    modifier = Modifier
                        .size(48.dp)
                        .clip(RoundedCornerShape(8.dp))
                        .clickable { onPreviewPhoto() }
                ) {
                    AsyncImage(
                        model = File(proofPath),
                        contentDescription = "Bukti Transfer",
                        contentScale = ContentScale.Crop,
                        modifier = Modifier.fillMaxSize()
                    )
                    Surface(
                        color = Color.Black.copy(alpha = 0.5f),
                        modifier = Modifier
                            .align(Alignment.BottomEnd)
                            .padding(2.dp),
                        shape = RoundedCornerShape(3.dp)
                    ) {
                        Icon(
                            Icons.Default.Visibility,
                            contentDescription = null,
                            tint = Color.White,
                            modifier = Modifier.size(11.dp)
                        )
                    }
                }

                Spacer(modifier = Modifier.width(10.dp))

                Column(
                    modifier = Modifier
                        .weight(1f)
                        .clickable { onPreviewPhoto() }
                ) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Icon(
                            Icons.Default.CheckCircle,
                            contentDescription = null,
                            tint = Color(0xFF15803D),
                            modifier = Modifier.size(14.dp)
                        )
                        Spacer(modifier = Modifier.width(4.dp))
                        Text(
                            text = title,
                            fontSize = 11.5.sp,
                            fontWeight = FontWeight.Bold,
                            color = textPrimary,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis
                        )
                    }
                    Spacer(modifier = Modifier.height(2.dp))
                    Text(
                        text = "Foto terlampir • Ketuk untuk perbesar",
                        fontSize = 9.5.sp,
                        color = Color(0xFF2563EB)
                    )
                }

                Spacer(modifier = Modifier.width(6.dp))

                Row(
                    horizontalArrangement = Arrangement.spacedBy(6.dp),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    OutlinedButton(
                        onClick = onPickPhoto,
                        shape = RoundedCornerShape(6.dp),
                        contentPadding = PaddingValues(horizontal = 8.dp, vertical = 0.dp),
                        modifier = Modifier.height(30.dp),
                        border = androidx.compose.foundation.BorderStroke(1.dp, borderCol)
                    ) {
                        Icon(Icons.Default.Refresh, contentDescription = null, modifier = Modifier.size(12.dp), tint = textPrimary)
                        Spacer(modifier = Modifier.width(3.dp))
                        Text("Ganti", fontSize = 10.sp, fontWeight = FontWeight.SemiBold, color = textPrimary)
                    }

                    Surface(
                        onClick = onRemovePhoto,
                        shape = RoundedCornerShape(6.dp),
                        color = ApexRedContainer,
                        border = androidx.compose.foundation.BorderStroke(1.dp, ApexRed.copy(alpha = 0.4f)),
                        modifier = Modifier.size(30.dp)
                    ) {
                        Box(contentAlignment = Alignment.Center) {
                            Icon(Icons.Default.DeleteOutline, contentDescription = "Hapus Foto", tint = ApexRed, modifier = Modifier.size(15.dp))
                        }
                    }
                }
            }
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun HpInvoiceGeneratorDialog(
    initialItem: HutangPiutangEntity? = null,
    companyProfile: CompanyProfileEntity? = null,
    onDismiss: () -> Unit,
    onSaveToLedger: (
        tipe: String,
        pihak: String,
        nominal: Double,
        tanggal: String,
        jatuhTempo: String?,
        keterangan: String,
        status: String
    ) -> Unit
) {
    val context = LocalContext.current
    val isDark = MaterialTheme.colorScheme.background.red < 0.5f

    val cardBg = if (isDark) CardDark else Color.White
    val subCardBg = if (isDark) CardDarkElevated else SurfaceContainerLow
    val inputFieldBg = if (isDark) CardDark else Color.White
    val borderCol = if (isDark) BorderDark else BorderLight
    val textPrimary = MaterialTheme.colorScheme.onBackground
    val textSecondary = if (isDark) TextSecondary else TextSecondaryLight

    val sdf = remember { SimpleDateFormat("dd MMM yyyy", Locale("id", "ID")) }
    val sdfIso = remember { SimpleDateFormat("yyyy-MM-dd", Locale.getDefault()) }
    val todayCal = remember { Calendar.getInstance() }

    // State Fields
    var tipe by remember { mutableStateOf(initialItem?.tipe ?: "PIUTANG") } // PIUTANG or HUTANG
    var nomorInvoice by remember {
        val randomSuffix = (1000..9999).random()
        val prefix = if (initialItem?.tipe == "HUTANG") "INV-HTG" else "INV-PTG"
        mutableStateOf("$prefix-${SimpleDateFormat("yyyyMM", Locale.getDefault()).format(Date())}-$randomSuffix")
    }
    var pihak by remember { mutableStateOf(initialItem?.pihak ?: "") }
    var pihakKontak by remember { mutableStateOf("") }
    var pihakAlamat by remember { mutableStateOf("") }

    var tanggalStr by remember { mutableStateOf(initialItem?.tanggal ?: sdf.format(todayCal.time)) }
    var jatuhTempoStr by remember { mutableStateOf(initialItem?.jatuhTempo ?: "") }

    // Items list (Free-text item, non-cup, supporting flexible pricing)
    val items = remember {
        mutableStateListOf<EditableHpItem>().apply {
            if (initialItem != null && initialItem.nominal > 0) {
                add(
                    EditableHpItem(
                        deskripsi = initialItem.keterangan.ifBlank { "Tagihan ${initialItem.pihak}" },
                        qtyStr = "1",
                        satuan = "",
                        hargaStr = "",
                        isLumpSum = true,
                        totalNominalStr = Formatters.formatInputRibuan(initialItem.nominal.toLong().toString())
                    )
                )
            } else {
                add(EditableHpItem(deskripsi = "", qtyStr = "1", satuan = "", hargaStr = "", isLumpSum = false))
            }
        }
    }

    var diskonStr by remember { mutableStateOf("0") }
    val diskonVal = Formatters.parseInputRibuan(diskonStr)

    // Payment DP & Pelunasan
    var dpStr by remember { mutableStateOf("0") }
    var dpTanggal by remember { mutableStateOf("") }
    var dpProofPath by remember { mutableStateOf<String?>(null) }

    var pelunasanStr by remember { mutableStateOf("0") }
    var pelunasanTanggal by remember { mutableStateOf("") }
    var pelunasanProofPath by remember { mutableStateOf<String?>(null) }
    var isPelunasanExpanded by remember { mutableStateOf(false) }

    var catatan by remember {
        mutableStateOf(
            if (initialItem?.keterangan?.isNotBlank() == true) initialItem.keterangan
            else "Pembayaran via transfer bank sesuai rekening yang tertera."
        )
    }

    // Full screen image preview state
    var previewImagePath by remember { mutableStateOf<String?>(null) }
    var previewImageTitle by remember { mutableStateOf("Bukti Transfer") }

    val coroutineScope = rememberCoroutineScope()

    // Image pickers with Smart Compression
    val dpPhotoPicker = rememberLauncherForActivityResult(
        contract = ActivityResultContracts.GetContent()
    ) { uri: Uri? ->
        uri?.let {
            coroutineScope.launch {
                try {
                    val savedPath = StorageHelper.saveUriToInternalStorage(
                        context = context,
                        uri = it,
                        subDir = "hutang_piutang",
                        prefix = "hp_dp"
                    )
                    if (savedPath != null) {
                        dpProofPath = savedPath
                        if (dpTanggal.isBlank()) dpTanggal = sdf.format(Date())
                        Toast.makeText(context, "Bukti DP berhasil diunggah & dikompres rapi", Toast.LENGTH_SHORT).show()
                    } else {
                        Toast.makeText(context, "Gagal memproses gambar bukti DP", Toast.LENGTH_SHORT).show()
                    }
                } catch (e: Exception) {
                    Toast.makeText(context, "Gagal simpan gambar: ${e.message}", Toast.LENGTH_SHORT).show()
                }
            }
        }
    }

    val pelunasanPhotoPicker = rememberLauncherForActivityResult(
        contract = ActivityResultContracts.GetContent()
    ) { uri: Uri? ->
        uri?.let {
            coroutineScope.launch {
                try {
                    val savedPath = StorageHelper.saveUriToInternalStorage(
                        context = context,
                        uri = it,
                        subDir = "hutang_piutang",
                        prefix = "hp_lunas"
                    )
                    if (savedPath != null) {
                        pelunasanProofPath = savedPath
                        if (pelunasanTanggal.isBlank()) pelunasanTanggal = sdf.format(Date())
                        Toast.makeText(context, "Bukti pelunasan berhasil diunggah & dikompres rapi", Toast.LENGTH_SHORT).show()
                    } else {
                        Toast.makeText(context, "Gagal memproses gambar bukti pelunasan", Toast.LENGTH_SHORT).show()
                    }
                } catch (e: Exception) {
                    Toast.makeText(context, "Gagal simpan gambar: ${e.message}", Toast.LENGTH_SHORT).show()
                }
            }
        }
    }

    // Calculations
    val subtotal = items.sumOf { it.subtotal }
    val totalTagihan = (subtotal - diskonVal).coerceAtLeast(0.0)
    val dpVal = Formatters.parseInputRibuan(dpStr)
    val pelunasanVal = Formatters.parseInputRibuan(pelunasanStr)
    val totalDibayar = dpVal + pelunasanVal
    val sisaTagihan = (totalTagihan - totalDibayar).coerceAtLeast(0.0)

    val currentStatus = when {
        totalTagihan > 0 && sisaTagihan <= 0 -> "Lunas"
        dpVal > 0 -> "DP"
        else -> "Belum Bayar"
    }

    // Date picker dialog helper
    fun showDatePicker(currentValue: String, onSelected: (String) -> Unit) {
        val c = Calendar.getInstance()
        DatePickerDialog(
            context,
            { _, year, month, dayOfMonth ->
                val chosen = Calendar.getInstance().apply { set(year, month, dayOfMonth) }
                onSelected(sdf.format(chosen.time))
            },
            c.get(Calendar.YEAR),
            c.get(Calendar.MONTH),
            c.get(Calendar.DAY_OF_MONTH)
        ).show()
    }

    fun validateItems(): String? {
        if (items.isEmpty()) return "Tambahkan minimal 1 item tagihan!"
        for ((idx, item) in items.withIndex()) {
            if (item.deskripsi.isBlank()) {
                item.deskripsi = "Tagihan #${idx + 1}"
            }
            if (item.isLumpSum) {
                if (item.totalNominal <= 0.0) return "Item #${idx + 1}: Masukkan total nominal (Rp)!"
            } else {
                if (item.qty <= 0.0) item.qtyStr = "1"
                if (item.harga <= 0.0) return "Item #${idx + 1}: Masukkan harga satuan (Rp)!"
            }
        }
        return null
    }

    fun buildInvoiceData(): HpInvoiceData {
        return HpInvoiceData(
            nomorInvoice = nomorInvoice.trim(),
            tipe = tipe,
            pihak = pihak.trim(),
            pihakKontak = pihakKontak.trim(),
            pihakAlamat = pihakAlamat.trim(),
            tanggal = tanggalStr,
            jatuhTempo = jatuhTempoStr.ifBlank { null },
            items = items.map {
                HpInvoiceItem(
                    deskripsi = it.deskripsi.ifBlank { "Item" },
                    qty = if (it.isLumpSum) 1.0 else it.qty,
                    satuan = it.satuan.trim(),
                    hargaSatuan = if (it.isLumpSum) it.totalNominal else it.harga,
                    isLumpSum = it.isLumpSum,
                    totalNominal = it.totalNominal
                )
            },
            diskon = diskonVal,
            catatan = catatan.trim(),
            status = currentStatus,
            dpNominal = dpVal,
            dpTanggal = dpTanggal.ifBlank { null },
            pelunasanNominal = pelunasanVal,
            pelunasanTanggal = pelunasanTanggal.ifBlank { null },
            buktiDpPath = dpProofPath,
            buktiPelunasanPath = pelunasanProofPath
        )
    }

    Dialog(
        onDismissRequest = onDismiss,
        properties = DialogProperties(usePlatformDefaultWidth = false)
    ) {
        Surface(
            modifier = Modifier.fillMaxSize(),
            color = MaterialTheme.colorScheme.background
        ) {
            Scaffold(
                topBar = {
                    Surface(color = cardBg, shadowElevation = 2.dp) {
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .statusBarsPadding()
                                .padding(horizontal = 14.dp, vertical = 12.dp),
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            IconButton(onClick = onDismiss) {
                                Icon(Icons.Default.Close, contentDescription = "Tutup")
                            }
                            Spacer(modifier = Modifier.width(6.dp))
                            Column(modifier = Modifier.weight(1f)) {
                                Row(verticalAlignment = Alignment.CenterVertically) {
                                    Text(
                                        text = "Proforma Invoice",
                                        fontWeight = FontWeight.Bold,
                                        fontSize = 16.sp,
                                        color = textPrimary
                                    )
                                    Spacer(modifier = Modifier.width(8.dp))
                                    Surface(
                                        shape = RoundedCornerShape(4.dp),
                                        color = if (tipe == "PIUTANG") Color(0xFFE8F5E9) else Color(0xFFFFEBEE)
                                    ) {
                                        Text(
                                            text = tipe,
                                            fontSize = 9.sp,
                                            fontWeight = FontWeight.Bold,
                                            color = if (tipe == "PIUTANG") Color(0xFF005321) else ApexRed,
                                            modifier = Modifier.padding(horizontal = 6.dp, vertical = 2.dp)
                                        )
                                    }
                                }
                                Text(
                                    text = "Faktur Tagihan Resmi & Pembayaran Tempo",
                                    fontSize = 11.sp,
                                    color = textSecondary
                                )
                            }
                        }
                    }
                },
                bottomBar = {
                    Surface(
                        color = cardBg,
                        shadowElevation = 8.dp,
                        border = androidx.compose.foundation.BorderStroke(1.dp, borderCol)
                    ) {
                        Column(
                            modifier = Modifier
                                .fillMaxWidth()
                                .padding(horizontal = 14.dp, vertical = 10.dp),
                            verticalArrangement = Arrangement.spacedBy(8.dp)
                        ) {
                            Row(
                                modifier = Modifier.fillMaxWidth(),
                                horizontalArrangement = Arrangement.SpaceBetween,
                                verticalAlignment = Alignment.CenterVertically
                            ) {
                                Column {
                                    Text("Total Tagihan", fontSize = 11.sp, color = textSecondary)
                                    Text(
                                        Formatters.formatRupiah(totalTagihan),
                                        fontSize = 16.sp,
                                        fontWeight = FontWeight.Bold,
                                        color = if (tipe == "PIUTANG") Color(0xFF005321) else ApexRed
                                    )
                                }
                                Column(horizontalAlignment = Alignment.End) {
                                    Text("Sisa Tagihan", fontSize = 11.sp, color = textSecondary)
                                    Text(
                                        Formatters.formatRupiah(sisaTagihan),
                                        fontSize = 15.sp,
                                        fontWeight = FontWeight.Bold,
                                        color = if (sisaTagihan <= 0) Color(0xFF15803D) else ApexRed
                                    )
                                }
                            }

                            Row(
                                modifier = Modifier.fillMaxWidth(),
                                horizontalArrangement = Arrangement.spacedBy(8.dp)
                            ) {
                                OutlinedButton(
                                    onClick = {
                                        if (pihak.isBlank()) {
                                            Toast.makeText(context, "Nama pihak wajib diisi!", Toast.LENGTH_SHORT).show()
                                            return@OutlinedButton
                                        }
                                        val itemErr = validateItems()
                                        if (itemErr != null) {
                                            Toast.makeText(context, itemErr, Toast.LENGTH_SHORT).show()
                                            return@OutlinedButton
                                        }
                                        if (totalTagihan <= 0) {
                                            Toast.makeText(context, "Total tagihan harus lebih dari 0!", Toast.LENGTH_SHORT).show()
                                            return@OutlinedButton
                                        }
                                        try {
                                            val invoiceData = buildInvoiceData()
                                            val pdfFile = HpInvoicePdfGenerator.generatePdf(context, invoiceData, companyProfile)
                                            HpInvoicePdfGenerator.openPdf(context, pdfFile)
                                        } catch (e: Exception) {
                                            Toast.makeText(context, "Gagal membuat PDF: ${e.message}", Toast.LENGTH_SHORT).show()
                                        }
                                    },
                                    modifier = Modifier.weight(1f).height(46.dp),
                                    contentPadding = PaddingValues(horizontal = 6.dp, vertical = 0.dp),
                                    shape = RoundedCornerShape(10.dp)
                                ) {
                                    Icon(Icons.Default.PictureAsPdf, contentDescription = null, modifier = Modifier.size(16.dp))
                                    Spacer(modifier = Modifier.width(4.dp))
                                    Text("Lihat PDF", fontSize = 12.sp, fontWeight = FontWeight.Bold, maxLines = 1)
                                }

                                Button(
                                    onClick = {
                                        if (pihak.isBlank()) {
                                            Toast.makeText(context, "Nama pihak wajib diisi!", Toast.LENGTH_SHORT).show()
                                            return@Button
                                        }
                                        val itemErr = validateItems()
                                        if (itemErr != null) {
                                            Toast.makeText(context, itemErr, Toast.LENGTH_SHORT).show()
                                            return@Button
                                        }
                                        if (totalTagihan <= 0) {
                                            Toast.makeText(context, "Total tagihan harus lebih dari 0!", Toast.LENGTH_SHORT).show()
                                            return@Button
                                        }
                                        // Catatan jika pembayaran belum dilengkapi foto bukti
                                        if (dpVal > 0 && dpProofPath.isNullOrBlank()) {
                                            Toast.makeText(context, "Invoice dibuat. Bukti DP dapat diunggah menyusul.", Toast.LENGTH_SHORT).show()
                                        }
                                        if (pelunasanVal > 0 && pelunasanProofPath.isNullOrBlank()) {
                                            Toast.makeText(context, "Invoice dibuat. Bukti pelunasan dapat diunggah menyusul.", Toast.LENGTH_SHORT).show()
                                        }
                                        try {
                                            val invoiceData = buildInvoiceData()
                                            val pdfFile = HpInvoicePdfGenerator.generatePdf(context, invoiceData, companyProfile)

                                            // Simpan juga ke ledger Hutang Piutang
                                            val summaryKet = buildString {
                                                append("No Inv: $nomorInvoice")
                                                if (items.isNotEmpty()) {
                                                    append(" - ")
                                                    append(
                                                        items.joinToString(", ") {
                                                            if (it.isLumpSum) {
                                                                if (it.satuan.isNotBlank()) "${it.deskripsi} [${it.satuan}]" else it.deskripsi
                                                            } else {
                                                                val unitStr = if (it.satuan.isNotBlank()) " ${it.satuan}" else ""
                                                                "${it.deskripsi} (${it.qtyStr}$unitStr)"
                                                            }
                                                        }.take(80)
                                                    )
                                                }
                                            }
                                            val ledgerStatus = if (sisaTagihan <= 0) "Lunas" else "Belum Lunas"

                                            onSaveToLedger(
                                                tipe,
                                                pihak,
                                                totalTagihan,
                                                tanggalStr,
                                                jatuhTempoStr.ifBlank { null },
                                                summaryKet,
                                                ledgerStatus
                                            )

                                            // Buka share PDF
                                            HpInvoicePdfGenerator.sharePdf(context, pdfFile, "Bagikan Invoice $nomorInvoice")
                                            Toast.makeText(context, "Invoice tersimpan & siap dibagikan!", Toast.LENGTH_SHORT).show()
                                            onDismiss()
                                        } catch (e: Exception) {
                                            Toast.makeText(context, "Gagal memproses invoice: ${e.message}", Toast.LENGTH_SHORT).show()
                                        }
                                    },
                                    modifier = Modifier.weight(1f).height(46.dp),
                                    contentPadding = PaddingValues(horizontal = 6.dp, vertical = 0.dp),
                                    colors = ButtonDefaults.buttonColors(
                                        containerColor = if (tipe == "PIUTANG") Color(0xFF005321) else ApexRed
                                    ),
                                    shape = RoundedCornerShape(10.dp)
                                ) {
                                    Icon(Icons.Default.Share, contentDescription = null, modifier = Modifier.size(16.dp))
                                    Spacer(modifier = Modifier.width(4.dp))
                                    Text("Simpan & Share", fontSize = 11.5.sp, fontWeight = FontWeight.Bold, maxLines = 1)
                                }
                            }
                        }
                    }
                }
            ) { padding ->
                Column(
                    modifier = Modifier
                        .fillMaxSize()
                        .padding(padding)
                        .verticalScroll(rememberScrollState())
                        .padding(horizontal = 14.dp, vertical = 12.dp),
                    verticalArrangement = Arrangement.spacedBy(14.dp)
                ) {
                    // 1. Tipe Transaksi (Utang / Piutang)
                    Card(
                        colors = CardDefaults.cardColors(containerColor = cardBg),
                        shape = RoundedCornerShape(12.dp),
                        border = CardDefaults.outlinedCardBorder().copy(brush = androidx.compose.ui.graphics.SolidColor(borderCol)),
                        modifier = Modifier.fillMaxWidth()
                    ) {
                        Column(modifier = Modifier.padding(12.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                            Text("Tipe Transaksi", fontSize = 11.sp, fontWeight = FontWeight.Bold, color = textSecondary)
                            Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                                Surface(
                                    onClick = { tipe = "PIUTANG" },
                                    shape = RoundedCornerShape(10.dp),
                                    color = if (tipe == "PIUTANG") Color(0xFF005321) else subCardBg,
                                    border = androidx.compose.foundation.BorderStroke(1.dp, if (tipe == "PIUTANG") Color(0xFF005321) else borderCol),
                                    modifier = Modifier.weight(1f).height(42.dp)
                                ) {
                                    Row(
                                        modifier = Modifier.fillMaxSize(),
                                        horizontalArrangement = Arrangement.Center,
                                        verticalAlignment = Alignment.CenterVertically
                                    ) {
                                        Icon(
                                            Icons.Default.ArrowDownward,
                                            contentDescription = null,
                                            tint = if (tipe == "PIUTANG") Color.White else textSecondary,
                                            modifier = Modifier.size(16.dp)
                                        )
                                        Spacer(modifier = Modifier.width(6.dp))
                                        Text(
                                            text = "Piutang",
                                            fontWeight = FontWeight.Bold,
                                            fontSize = 13.sp,
                                            color = if (tipe == "PIUTANG") Color.White else textPrimary
                                        )
                                    }
                                }
                                Surface(
                                    onClick = { tipe = "HUTANG" },
                                    shape = RoundedCornerShape(10.dp),
                                    color = if (tipe == "HUTANG") ApexRed else subCardBg,
                                    border = androidx.compose.foundation.BorderStroke(1.dp, if (tipe == "HUTANG") ApexRed else borderCol),
                                    modifier = Modifier.weight(1f).height(42.dp)
                                ) {
                                    Row(
                                        modifier = Modifier.fillMaxSize(),
                                        horizontalArrangement = Arrangement.Center,
                                        verticalAlignment = Alignment.CenterVertically
                                    ) {
                                        Icon(
                                            Icons.Default.ArrowOutward,
                                            contentDescription = null,
                                            tint = if (tipe == "HUTANG") Color.White else textSecondary,
                                            modifier = Modifier.size(16.dp)
                                        )
                                        Spacer(modifier = Modifier.width(6.dp))
                                        Text(
                                            text = "Utang",
                                            fontWeight = FontWeight.Bold,
                                            fontSize = 13.sp,
                                            color = if (tipe == "HUTANG") Color.White else textPrimary
                                        )
                                    }
                                }
                            }
                        }
                    }

                    // 2. Data Invoice & Pihak
                    Card(
                        colors = CardDefaults.cardColors(containerColor = cardBg),
                        shape = RoundedCornerShape(12.dp),
                        border = CardDefaults.outlinedCardBorder().copy(brush = androidx.compose.ui.graphics.SolidColor(borderCol)),
                        modifier = Modifier.fillMaxWidth()
                    ) {
                        Column(modifier = Modifier.padding(12.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                            Text("Identitas Invoice & Pihak", fontSize = 12.sp, fontWeight = FontWeight.Bold, color = textPrimary)

                            OutlinedTextField(
                                value = nomorInvoice,
                                onValueChange = { nomorInvoice = it },
                                label = { Text("No. Invoice", fontSize = 11.sp) },
                                modifier = Modifier.fillMaxWidth(),
                                singleLine = true,
                                shape = RoundedCornerShape(8.dp)
                            )

                            Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                                OutlinedTextField(
                                    value = pihak,
                                    onValueChange = { pihak = it },
                                    label = { Text(if (tipe == "PIUTANG") "Nama Customer / Klien *" else "Nama Supplier / Vendor *", fontSize = 11.sp) },
                                    modifier = Modifier.weight(1.1f),
                                    singleLine = true,
                                    shape = RoundedCornerShape(8.dp)
                                )

                                OutlinedTextField(
                                    value = pihakKontak,
                                    onValueChange = { pihakKontak = it },
                                    label = { Text("Kontak / HP", fontSize = 11.sp) },
                                    modifier = Modifier.weight(0.9f),
                                    singleLine = true,
                                    shape = RoundedCornerShape(8.dp),
                                    keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Phone)
                                )
                            }

                            // Tanggal Terbit & Jatuh Tempo
                            Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                                Box(modifier = Modifier.weight(1f)) {
                                    OutlinedTextField(
                                        value = tanggalStr,
                                        onValueChange = { },
                                        readOnly = true,
                                        label = { Text("Tgl Terbit", fontSize = 11.sp) },
                                        trailingIcon = {
                                            Icon(Icons.Default.DateRange, contentDescription = null, modifier = Modifier.size(16.dp), tint = textSecondary)
                                        },
                                        modifier = Modifier.fillMaxWidth(),
                                        singleLine = true,
                                        textStyle = TextStyle(fontSize = 12.sp, fontWeight = FontWeight.Medium),
                                        shape = RoundedCornerShape(8.dp)
                                    )
                                    Box(
                                        modifier = Modifier
                                            .matchParentSize()
                                            .clickable { showDatePicker(tanggalStr) { tanggalStr = it } }
                                    )
                                }

                                Box(modifier = Modifier.weight(1f)) {
                                    OutlinedTextField(
                                        value = jatuhTempoStr,
                                        onValueChange = { },
                                        readOnly = true,
                                        label = { Text("Jatuh Tempo", fontSize = 11.sp) },
                                        trailingIcon = {
                                            if (jatuhTempoStr.isNotBlank()) {
                                                IconButton(
                                                    onClick = { jatuhTempoStr = "" },
                                                    modifier = Modifier.size(24.dp)
                                                ) {
                                                    Icon(
                                                        Icons.Default.Close,
                                                        contentDescription = "Hapus Tempo",
                                                        tint = ApexRed,
                                                        modifier = Modifier.size(14.dp)
                                                    )
                                                }
                                            } else {
                                                Icon(Icons.Default.Event, contentDescription = null, modifier = Modifier.size(16.dp), tint = textSecondary)
                                            }
                                        },
                                        placeholder = { Text("Pilih tgl", fontSize = 11.sp) },
                                        modifier = Modifier.fillMaxWidth(),
                                        singleLine = true,
                                        textStyle = TextStyle(fontSize = 12.sp, fontWeight = FontWeight.Medium),
                                        shape = RoundedCornerShape(8.dp)
                                    )
                                    Box(
                                        modifier = Modifier
                                            .matchParentSize()
                                            .clickable { showDatePicker(jatuhTempoStr) { jatuhTempoStr = it } }
                                    )
                                }
                            }

                            // Preset jatuh tempo chips & Hapus Tempo Button (Simetris & Rapi)
                            Row(
                                modifier = Modifier.fillMaxWidth(),
                                horizontalArrangement = Arrangement.spacedBy(6.dp),
                                verticalAlignment = Alignment.CenterVertically
                            ) {
                                listOf(7, 14, 30).forEach { days ->
                                    Surface(
                                        onClick = {
                                            val c = Calendar.getInstance()
                                            c.add(Calendar.DAY_OF_YEAR, days)
                                            jatuhTempoStr = sdf.format(c.time)
                                        },
                                        shape = RoundedCornerShape(6.dp),
                                        color = subCardBg,
                                        border = androidx.compose.foundation.BorderStroke(1.dp, borderCol),
                                        modifier = Modifier
                                            .weight(1f)
                                            .height(32.dp)
                                    ) {
                                        Box(contentAlignment = Alignment.Center) {
                                            Text(
                                                "+$days hari",
                                                fontSize = 11.sp,
                                                fontWeight = FontWeight.Medium,
                                                color = textPrimary
                                            )
                                        }
                                    }
                                }

                                if (jatuhTempoStr.isNotBlank()) {
                                    Surface(
                                        onClick = { jatuhTempoStr = "" },
                                        shape = RoundedCornerShape(6.dp),
                                        color = ApexRedContainer,
                                        border = androidx.compose.foundation.BorderStroke(1.dp, ApexRed.copy(alpha = 0.5f)),
                                        modifier = Modifier
                                            .weight(1f)
                                            .height(32.dp)
                                    ) {
                                        Row(
                                            modifier = Modifier.fillMaxSize(),
                                            horizontalArrangement = Arrangement.Center,
                                            verticalAlignment = Alignment.CenterVertically
                                        ) {
                                            Icon(
                                                Icons.Default.Close,
                                                contentDescription = "Hapus Tempo",
                                                modifier = Modifier.size(13.dp),
                                                tint = ApexRedDark
                                            )
                                            Spacer(modifier = Modifier.width(4.dp))
                                            Text(
                                                "Hapus",
                                                fontSize = 11.sp,
                                                fontWeight = FontWeight.Bold,
                                                color = ApexRedDark
                                            )
                                        }
                                    }
                                }
                            }

                            OutlinedTextField(
                                value = pihakAlamat,
                                onValueChange = { pihakAlamat = it },
                                label = { Text("Alamat Pihak (Opsional)", fontSize = 11.sp) },
                                modifier = Modifier.fillMaxWidth(),
                                singleLine = true,
                                shape = RoundedCornerShape(8.dp)
                            )
                        }
                    }

                    // 3. DAFTAR ITEM (Bebas / Free-text, Bukan Cup)
                    Card(
                        colors = CardDefaults.cardColors(containerColor = cardBg),
                        shape = RoundedCornerShape(12.dp),
                        border = CardDefaults.outlinedCardBorder().copy(brush = androidx.compose.ui.graphics.SolidColor(borderCol)),
                        modifier = Modifier.fillMaxWidth()
                    ) {
                        Column(modifier = Modifier.padding(12.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                            Row(
                                modifier = Modifier.fillMaxWidth(),
                                horizontalArrangement = Arrangement.SpaceBetween,
                                verticalAlignment = Alignment.CenterVertically
                            ) {
                                Column(modifier = Modifier.weight(1f)) {
                                    Text("Daftar Item / Rincian Tagihan", fontSize = 12.sp, fontWeight = FontWeight.Bold, color = textPrimary)
                                    Text("Bisa nominal total langsung atau rincian satuan", fontSize = 10.sp, color = textSecondary)
                                }
                                Surface(
                                    onClick = { items.add(EditableHpItem()) },
                                    shape = RoundedCornerShape(8.dp),
                                    color = if (tipe == "PIUTANG") Color(0xFFE8F5E9) else Color(0xFFFFEBEE),
                                    border = androidx.compose.foundation.BorderStroke(1.dp, if (tipe == "PIUTANG") Color(0xFF005321).copy(alpha = 0.3f) else ApexRed.copy(alpha = 0.3f))
                                ) {
                                    Row(
                                        modifier = Modifier.padding(horizontal = 10.dp, vertical = 6.dp),
                                        verticalAlignment = Alignment.CenterVertically
                                    ) {
                                        Icon(
                                            Icons.Default.Add,
                                            contentDescription = null,
                                            modifier = Modifier.size(14.dp),
                                            tint = if (tipe == "PIUTANG") Color(0xFF005321) else ApexRed
                                        )
                                        Spacer(modifier = Modifier.width(4.dp))
                                        Text(
                                            "Tambah Item",
                                            fontSize = 11.sp,
                                            fontWeight = FontWeight.Bold,
                                            color = if (tipe == "PIUTANG") Color(0xFF005321) else ApexRed
                                        )
                                    }
                                }
                            }

                            items.forEachIndexed { index, item ->
                                key(item.id) {
                                    Surface(
                                        color = cardBg,
                                        shape = RoundedCornerShape(12.dp),
                                        border = androidx.compose.foundation.BorderStroke(1.2.dp, borderCol),
                                        shadowElevation = 1.dp,
                                        modifier = Modifier.fillMaxWidth()
                                    ) {
                                        Column(
                                            modifier = Modifier.padding(12.dp),
                                            verticalArrangement = Arrangement.spacedBy(10.dp)
                                        ) {
                                            Row(
                                                modifier = Modifier.fillMaxWidth(),
                                                horizontalArrangement = Arrangement.SpaceBetween,
                                                verticalAlignment = Alignment.CenterVertically
                                            ) {
                                                Row(
                                                    verticalAlignment = Alignment.CenterVertically,
                                                    horizontalArrangement = Arrangement.spacedBy(6.dp)
                                                ) {
                                                    Surface(
                                                        shape = RoundedCornerShape(6.dp),
                                                        color = subCardBg,
                                                        border = androidx.compose.foundation.BorderStroke(1.dp, borderCol)
                                                    ) {
                                                        Text(
                                                            "Item #${index + 1}",
                                                            fontSize = 11.sp,
                                                            fontWeight = FontWeight.Bold,
                                                            color = textPrimary,
                                                            modifier = Modifier.padding(horizontal = 8.dp, vertical = 3.dp)
                                                        )
                                                    }

                                                    // Switcher Mode: Rincian Satuan vs Nominal Langsung
                                                    Surface(
                                                        shape = RoundedCornerShape(6.dp),
                                                        color = if (isDark) Color(0xFF1E1E1E) else Color(0xFFF1F3F5),
                                                        border = androidx.compose.foundation.BorderStroke(0.8.dp, borderCol)
                                                    ) {
                                                        Row(
                                                            modifier = Modifier.padding(2.dp),
                                                            horizontalArrangement = Arrangement.spacedBy(2.dp),
                                                            verticalAlignment = Alignment.CenterVertically
                                                        ) {
                                                            Surface(
                                                                onClick = { item.isLumpSum = false },
                                                                shape = RoundedCornerShape(4.dp),
                                                                color = if (!item.isLumpSum) cardBg else Color.Transparent,
                                                                border = if (!item.isLumpSum) androidx.compose.foundation.BorderStroke(0.6.dp, borderCol) else null
                                                            ) {
                                                                Text(
                                                                    "Hitung Satuan",
                                                                    fontSize = 10.sp,
                                                                    fontWeight = if (!item.isLumpSum) FontWeight.Bold else FontWeight.Normal,
                                                                    color = if (!item.isLumpSum) textPrimary else textSecondary,
                                                                    modifier = Modifier.padding(horizontal = 6.dp, vertical = 2.dp)
                                                                )
                                                            }

                                                            Surface(
                                                                onClick = { item.isLumpSum = true },
                                                                shape = RoundedCornerShape(4.dp),
                                                                color = if (item.isLumpSum) cardBg else Color.Transparent,
                                                                border = if (item.isLumpSum) androidx.compose.foundation.BorderStroke(0.6.dp, borderCol) else null
                                                            ) {
                                                                Text(
                                                                    "Nominal Langsung",
                                                                    fontSize = 10.sp,
                                                                    fontWeight = if (item.isLumpSum) FontWeight.Bold else FontWeight.Normal,
                                                                    color = if (item.isLumpSum) textPrimary else textSecondary,
                                                                    modifier = Modifier.padding(horizontal = 6.dp, vertical = 2.dp)
                                                                )
                                                            }
                                                        }
                                                    }
                                                }

                                                if (items.size > 1) {
                                                    Surface(
                                                        onClick = { items.remove(item) },
                                                        shape = RoundedCornerShape(6.dp),
                                                        color = ApexRedContainer,
                                                        border = androidx.compose.foundation.BorderStroke(0.8.dp, ApexRed.copy(alpha = 0.5f)),
                                                        modifier = Modifier.size(26.dp)
                                                    ) {
                                                        Box(contentAlignment = Alignment.Center) {
                                                            Icon(
                                                                Icons.Default.Delete,
                                                                contentDescription = "Hapus Item",
                                                                tint = ApexRedDark,
                                                                modifier = Modifier.size(15.dp)
                                                            )
                                                        }
                                                    }
                                                }
                                            }

                                            OutlinedTextField(
                                                value = item.deskripsi,
                                                onValueChange = { item.deskripsi = it },
                                                label = { Text("Deskripsi Tagihan / Jasa / Barang *", fontSize = 11.sp) },
                                                placeholder = { Text("Contoh: Ongkos Kirim Truk, Sewa Mesin, Beli Bahan...", fontSize = 11.sp) },
                                                modifier = Modifier.fillMaxWidth(),
                                                singleLine = true,
                                                shape = RoundedCornerShape(8.dp)
                                            )

                                            if (item.isLumpSum) {
                                                // MODE NOMINAL LANGSUNG / GLOBAL
                                                Row(
                                                    modifier = Modifier.fillMaxWidth(),
                                                    horizontalArrangement = Arrangement.spacedBy(8.dp)
                                                ) {
                                                    OutlinedTextField(
                                                        value = item.satuan,
                                                        onValueChange = { item.satuan = it },
                                                        label = { Text("Keterangan Satuan (Opsional)", fontSize = 11.sp) },
                                                        placeholder = { Text("Borongan / Global", fontSize = 11.sp) },
                                                        modifier = Modifier.weight(1f),
                                                        singleLine = true,
                                                        shape = RoundedCornerShape(8.dp)
                                                    )

                                                    Column(modifier = Modifier.weight(1.2f)) {
                                                        OutlinedTextField(
                                                            value = item.totalNominalStr,
                                                            onValueChange = { item.totalNominalStr = Formatters.formatInputRibuan(it) },
                                                            label = { Text("Total Nominal (Rp) *", fontSize = 11.sp) },
                                                            placeholder = { Text("0", fontSize = 11.sp) },
                                                            prefix = { Text("Rp ", fontSize = 11.sp, color = textSecondary) },
                                                            modifier = Modifier.fillMaxWidth(),
                                                            singleLine = true,
                                                            shape = RoundedCornerShape(8.dp),
                                                            keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number)
                                                        )
                                                        if (item.totalNominal > 0) {
                                                            Text(
                                                                text = Formatters.formatRupiah(item.totalNominal),
                                                                fontSize = 10.sp,
                                                                color = textSecondary,
                                                                fontWeight = FontWeight.Medium,
                                                                modifier = Modifier.padding(start = 4.dp, top = 2.dp)
                                                            )
                                                        }
                                                    }
                                                }
                                             } else {
                                                // MODE HITUNG SATUAN (Qty, Satuan & Harga Satuan)
                                                Surface(
                                                    color = subCardBg,
                                                    shape = RoundedCornerShape(10.dp),
                                                    border = androidx.compose.foundation.BorderStroke(1.dp, borderCol),
                                                    modifier = Modifier.fillMaxWidth()
                                                ) {
                                                    Column(
                                                        modifier = Modifier.padding(12.dp),
                                                        verticalArrangement = Arrangement.spacedBy(10.dp)
                                                    ) {
                                                        // Baris 1: Qty & Satuan Berdampingan secara seimbang
                                                        Row(
                                                            modifier = Modifier.fillMaxWidth(),
                                                            horizontalArrangement = Arrangement.spacedBy(10.dp),
                                                            verticalAlignment = Alignment.CenterVertically
                                                        ) {
                                                            OutlinedTextField(
                                                                value = item.qtyStr,
                                                                onValueChange = { item.qtyStr = it.replace(',', '.') },
                                                                label = { Text("Jumlah (Qty) *", fontSize = 11.sp) },
                                                                placeholder = { Text("0", fontSize = 11.sp) },
                                                                modifier = Modifier.weight(1f),
                                                                singleLine = true,
                                                                shape = RoundedCornerShape(8.dp),
                                                                keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Decimal)
                                                            )

                                                            OutlinedTextField(
                                                                value = item.satuan,
                                                                onValueChange = { item.satuan = it },
                                                                label = { Text("Satuan Unit", fontSize = 11.sp) },
                                                                placeholder = { Text("Pcs / Dus / Kg", fontSize = 11.sp) },
                                                                trailingIcon = {
                                                                    if (item.satuan.isNotBlank()) {
                                                                        IconButton(
                                                                            onClick = { item.satuan = "" },
                                                                            modifier = Modifier.size(24.dp)
                                                                        ) {
                                                                            Icon(
                                                                                Icons.Default.Close,
                                                                                contentDescription = "Bersihkan Satuan",
                                                                                tint = textSecondary,
                                                                                modifier = Modifier.size(15.dp)
                                                                            )
                                                                        }
                                                                    }
                                                                },
                                                                modifier = Modifier.weight(1.2f),
                                                                singleLine = true,
                                                                shape = RoundedCornerShape(8.dp)
                                                            )
                                                        }

                                                        // Quick Unit Chips - Rapi, presisi & tanpa tombol hapus berulang yang jelek
                                                        Row(
                                                            modifier = Modifier
                                                                .fillMaxWidth()
                                                                .horizontalScroll(rememberScrollState()),
                                                            horizontalArrangement = Arrangement.spacedBy(6.dp),
                                                            verticalAlignment = Alignment.CenterVertically
                                                        ) {
                                                            Text(
                                                                "Pilihan:",
                                                                fontSize = 10.sp,
                                                                fontWeight = FontWeight.Medium,
                                                                color = textSecondary
                                                            )

                                                            listOf("Pcs", "Dus", "Pack", "Kg", "Roll", "Set", "Unit", "Hari", "Bulan").forEach { u ->
                                                                val isSel = item.satuan.equals(u, ignoreCase = true)
                                                                val activeBg = if (tipe == "PIUTANG") Color(0xFFE8F5E9) else ApexRedContainer
                                                                val activeBorder = if (tipe == "PIUTANG") Color(0xFF005321) else ApexRed
                                                                val activeText = if (tipe == "PIUTANG") Color(0xFF005321) else ApexRedDark

                                                                Surface(
                                                                    shape = RoundedCornerShape(6.dp),
                                                                    color = if (isSel) activeBg else cardBg,
                                                                    border = androidx.compose.foundation.BorderStroke(
                                                                        1.dp,
                                                                        if (isSel) activeBorder else borderCol
                                                                    ),
                                                                    modifier = Modifier.clickable {
                                                                        item.satuan = if (isSel) "" else u
                                                                    }
                                                                ) {
                                                                    Text(
                                                                        text = u,
                                                                        fontSize = 10.sp,
                                                                        fontWeight = if (isSel) FontWeight.Bold else FontWeight.Medium,
                                                                        color = if (isSel) activeText else textPrimary,
                                                                        modifier = Modifier.padding(horizontal = 8.dp, vertical = 4.dp)
                                                                    )
                                                                }
                                                            }
                                                        }

                                                        // Baris 2: Harga Satuan (Full Width dengan preview Rupiah terformat)
                                                        Column(modifier = Modifier.fillMaxWidth()) {
                                                            OutlinedTextField(
                                                                value = item.hargaStr,
                                                                onValueChange = { item.hargaStr = Formatters.formatInputRibuan(it) },
                                                                label = { Text("Harga Satuan (Rp) *", fontSize = 11.sp) },
                                                                placeholder = { Text("0", fontSize = 11.sp) },
                                                                modifier = Modifier.fillMaxWidth(),
                                                                singleLine = true,
                                                                shape = RoundedCornerShape(8.dp),
                                                                keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number)
                                                            )
                                                            if (item.harga > 0) {
                                                                Text(
                                                                    text = Formatters.formatRupiah(item.harga),
                                                                    fontSize = 10.sp,
                                                                    color = textSecondary,
                                                                    fontWeight = FontWeight.Medium,
                                                                    modifier = Modifier.padding(start = 4.dp, top = 3.dp)
                                                                )
                                                            }
                                                        }
                                                    }
                                                }
                                            }

                                            // Subtotal Baris Item
                                            Row(
                                                modifier = Modifier.fillMaxWidth(),
                                                horizontalArrangement = Arrangement.End,
                                                verticalAlignment = Alignment.CenterVertically
                                            ) {
                                                Text(
                                                    "Subtotal Item: ",
                                                    fontSize = 11.sp,
                                                    color = textSecondary
                                                )
                                                Text(
                                                    Formatters.formatRupiah(item.subtotal),
                                                    fontSize = 12.sp,
                                                    fontWeight = FontWeight.Bold,
                                                    color = if (item.subtotal > 0) textPrimary else textSecondary
                                                )
                                            }
                                        }
                                    }
                                }
                            }

                            // Tombol Tambah Item Bawah (Full-width simetris bergaris putus-putus/outline)
                            Surface(
                                onClick = { items.add(EditableHpItem()) },
                                shape = RoundedCornerShape(8.dp),
                                color = cardBg,
                                border = androidx.compose.foundation.BorderStroke(1.dp, borderCol),
                                modifier = Modifier.fillMaxWidth().height(38.dp)
                            ) {
                                Row(
                                    modifier = Modifier.fillMaxSize(),
                                    horizontalArrangement = Arrangement.Center,
                                    verticalAlignment = Alignment.CenterVertically
                                ) {
                                    Icon(
                                        Icons.Default.AddCircleOutline,
                                        contentDescription = null,
                                        modifier = Modifier.size(15.dp),
                                        tint = if (tipe == "PIUTANG") Color(0xFF005321) else ApexRed
                                    )
                                    Spacer(modifier = Modifier.width(6.dp))
                                    Text(
                                        "Tambah Rincian Item Lain",
                                        fontSize = 11.5.sp,
                                        fontWeight = FontWeight.SemiBold,
                                        color = if (tipe == "PIUTANG") Color(0xFF005321) else ApexRed
                                    )
                                }
                            }

                            // Diskon
                            Row(
                                modifier = Modifier.fillMaxWidth(),
                                horizontalArrangement = Arrangement.SpaceBetween,
                                verticalAlignment = Alignment.CenterVertically
                            ) {
                                Text("Diskon / Potongan", fontSize = 11.sp, fontWeight = FontWeight.Medium, color = textSecondary)
                                OutlinedTextField(
                                    value = diskonStr,
                                    onValueChange = { diskonStr = Formatters.formatInputRibuan(it) },
                                    prefix = { Text("Rp ", fontSize = 11.sp) },
                                    modifier = Modifier.width(160.dp),
                                    singleLine = true,
                                    shape = RoundedCornerShape(8.dp),
                                    keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number)
                                )
                            }
                        }
                    }

                    // 4. PEMBAYARAN DP & PELUNASAN BESERTA UPLOAD BUKTI FOTO
                    Card(
                        colors = CardDefaults.cardColors(containerColor = cardBg),
                        shape = RoundedCornerShape(12.dp),
                        border = CardDefaults.outlinedCardBorder().copy(brush = androidx.compose.ui.graphics.SolidColor(borderCol)),
                        modifier = Modifier.fillMaxWidth()
                    ) {
                        Column(modifier = Modifier.padding(12.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
                            Row(
                                modifier = Modifier.fillMaxWidth(),
                                horizontalArrangement = Arrangement.SpaceBetween,
                                verticalAlignment = Alignment.CenterVertically
                            ) {
                                Text("Riwayat DP & Pelunasan", fontSize = 12.sp, fontWeight = FontWeight.Bold, color = textPrimary)
                                Surface(
                                    color = when (currentStatus) {
                                        "Lunas" -> Color(0xFFDCFCE7)
                                        "DP" -> Color(0xFFFEF3C7)
                                        else -> Color(0xFFFEE2E2)
                                    },
                                    shape = RoundedCornerShape(6.dp)
                                ) {
                                    Text(
                                        text = currentStatus.uppercase(),
                                        fontSize = 10.sp,
                                        fontWeight = FontWeight.Bold,
                                        color = when (currentStatus) {
                                            "Lunas" -> Color(0xFF15803D)
                                            "DP" -> Color(0xFFB45309)
                                            else -> Color(0xFFB91C1C)
                                        },
                                        modifier = Modifier.padding(horizontal = 8.dp, vertical = 3.dp)
                                    )
                                }
                            }

                            // Section DP
                            Surface(color = subCardBg, shape = RoundedCornerShape(10.dp), modifier = Modifier.fillMaxWidth()) {
                                Column(modifier = Modifier.padding(12.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                                    Text("1. Pembayaran DP (Uang Muka)", fontSize = 11.sp, fontWeight = FontWeight.Bold, color = textPrimary)

                                    Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                                        Column(modifier = Modifier.weight(1f)) {
                                            OutlinedTextField(
                                                value = dpStr,
                                                onValueChange = { dpStr = Formatters.formatInputRibuan(it) },
                                                label = { Text("Nominal DP (Rp)", fontSize = 11.sp) },
                                                placeholder = { Text("0", fontSize = 11.sp) },
                                                prefix = { Text("Rp ", fontSize = 11.sp, color = textSecondary) },
                                                modifier = Modifier.fillMaxWidth(),
                                                singleLine = true,
                                                shape = RoundedCornerShape(8.dp),
                                                keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number)
                                            )
                                            if (dpVal > 0) {
                                                Text(
                                                    text = Formatters.formatRupiah(dpVal),
                                                    fontSize = 10.sp,
                                                    color = textSecondary,
                                                    fontWeight = FontWeight.Medium,
                                                    modifier = Modifier.padding(start = 4.dp, top = 2.dp)
                                                )
                                            }
                                        }

                                        Box(modifier = Modifier.weight(1f)) {
                                            OutlinedTextField(
                                                value = dpTanggal,
                                                onValueChange = { },
                                                readOnly = true,
                                                label = { Text("Tgl DP", fontSize = 11.sp) },
                                                placeholder = { Text("Pilih tgl", fontSize = 11.sp) },
                                                trailingIcon = {
                                                    Icon(
                                                        Icons.Default.CalendarToday,
                                                        contentDescription = "Pilih Tanggal DP",
                                                        modifier = Modifier.size(16.dp),
                                                        tint = textSecondary
                                                    )
                                                },
                                                modifier = Modifier.fillMaxWidth(),
                                                singleLine = true,
                                                shape = RoundedCornerShape(8.dp)
                                            )
                                            Box(
                                                modifier = Modifier
                                                    .matchParentSize()
                                                    .clickable { showDatePicker(dpTanggal) { dpTanggal = it } }
                                            )
                                        }
                                    }

                                    // Upload Foto Bukti DP (Sleek Modern Component)
                                    HpProofPhotoCard(
                                        title = "Bukti Transfer DP",
                                        proofPath = dpProofPath,
                                        isRecommended = dpVal > 0,
                                        cardBg = cardBg,
                                        borderCol = borderCol,
                                        textPrimary = textPrimary,
                                        textSecondary = textSecondary,
                                        accentColor = if (tipe == "PIUTANG") Color(0xFF005321) else ApexRed,
                                        onPickPhoto = { dpPhotoPicker.launch("image/*") },
                                        onPreviewPhoto = {
                                            previewImagePath = dpProofPath
                                            previewImageTitle = "Bukti Transfer DP - $pihak"
                                        },
                                        onRemovePhoto = { dpProofPath = null }
                                    )
                                }
                            }

                            // Section Pelunasan / Lunasi Sisa Tagihan
                            val isPelunasanFilled = pelunasanVal > 0 || pelunasanProofPath != null
                            if (!isPelunasanExpanded && !isPelunasanFilled) {
                                if (sisaTagihan > 0) {
                                    Surface(
                                        color = subCardBg,
                                        shape = RoundedCornerShape(10.dp),
                                        border = androidx.compose.foundation.BorderStroke(1.dp, borderCol),
                                        modifier = Modifier.fillMaxWidth()
                                    ) {
                                        Column(
                                            modifier = Modifier.padding(12.dp),
                                            verticalArrangement = Arrangement.spacedBy(8.dp)
                                        ) {
                                            Row(
                                                modifier = Modifier.fillMaxWidth(),
                                                horizontalArrangement = Arrangement.SpaceBetween,
                                                verticalAlignment = Alignment.CenterVertically
                                            ) {
                                                Column(modifier = Modifier.weight(1f)) {
                                                    Text("Sisa Tagihan Tertunda", fontSize = 11.sp, color = textSecondary)
                                                    Text(
                                                        Formatters.formatRupiah(sisaTagihan),
                                                        fontSize = 15.sp,
                                                        fontWeight = FontWeight.Bold,
                                                        color = if (tipe == "PIUTANG") Color(0xFF005321) else ApexRed
                                                    )
                                                }
                                                Button(
                                                    onClick = {
                                                        isPelunasanExpanded = true
                                                        pelunasanStr = Formatters.formatInputRibuan(sisaTagihan.toLong().toString())
                                                        if (pelunasanTanggal.isBlank()) pelunasanTanggal = sdf.format(Date())
                                                    },
                                                    colors = ButtonDefaults.buttonColors(
                                                        containerColor = if (tipe == "PIUTANG") Color(0xFF005321) else ApexRed
                                                    ),
                                                    shape = RoundedCornerShape(8.dp),
                                                    contentPadding = PaddingValues(horizontal = 12.dp, vertical = 6.dp)
                                                ) {
                                                    Icon(Icons.Default.CheckCircle, contentDescription = null, modifier = Modifier.size(15.dp))
                                                    Spacer(modifier = Modifier.width(6.dp))
                                                    Text("Lunasi Sisa Tagihan", fontSize = 11.5.sp, fontWeight = FontWeight.Bold)
                                                }
                                            }
                                            Text(
                                                "Ketuk tombol di atas jika sudah ada pembayaran untuk melunasi sisa tagihan ini.",
                                                fontSize = 10.sp,
                                                color = textSecondary
                                            )
                                        }
                                    }
                                } else {
                                    Surface(
                                        color = Color(0xFFDCFCE7),
                                        shape = RoundedCornerShape(10.dp),
                                        modifier = Modifier.fillMaxWidth()
                                    ) {
                                        Row(
                                            modifier = Modifier.padding(12.dp),
                                            verticalAlignment = Alignment.CenterVertically
                                        ) {
                                            Icon(Icons.Default.CheckCircle, contentDescription = null, tint = Color(0xFF15803D), modifier = Modifier.size(18.dp))
                                            Spacer(modifier = Modifier.width(8.dp))
                                            Text("Tagihan ini sudah lunas sepenuhnya.", fontSize = 11.sp, fontWeight = FontWeight.Bold, color = Color(0xFF15803D))
                                        }
                                    }
                                }
                            } else {
                                Surface(color = subCardBg, shape = RoundedCornerShape(10.dp), modifier = Modifier.fillMaxWidth()) {
                                    Column(modifier = Modifier.padding(12.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                                        Row(
                                            modifier = Modifier.fillMaxWidth(),
                                            horizontalArrangement = Arrangement.SpaceBetween,
                                            verticalAlignment = Alignment.CenterVertically
                                        ) {
                                            Text("2. Pembayaran Pelunasan", fontSize = 11.sp, fontWeight = FontWeight.Bold, color = textPrimary)
                                            Text(
                                                text = "Batal / Tutup",
                                                fontSize = 11.sp,
                                                color = ApexRed,
                                                fontWeight = FontWeight.Bold,
                                                modifier = Modifier.clickable {
                                                    isPelunasanExpanded = false
                                                    pelunasanStr = "0"
                                                    pelunasanProofPath = null
                                                }
                                            )
                                        }

                                    Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                                        Column(modifier = Modifier.weight(1f)) {
                                            OutlinedTextField(
                                                value = pelunasanStr,
                                                onValueChange = { pelunasanStr = Formatters.formatInputRibuan(it) },
                                                label = { Text("Nominal Pelunasan (Rp)", fontSize = 11.sp) },
                                                placeholder = { Text("0", fontSize = 11.sp) },
                                                prefix = { Text("Rp ", fontSize = 11.sp, color = textSecondary) },
                                                modifier = Modifier.fillMaxWidth(),
                                                singleLine = true,
                                                shape = RoundedCornerShape(8.dp),
                                                keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number)
                                            )
                                            if (pelunasanVal > 0) {
                                                Text(
                                                    text = Formatters.formatRupiah(pelunasanVal),
                                                    fontSize = 10.sp,
                                                    color = textSecondary,
                                                    fontWeight = FontWeight.Medium,
                                                    modifier = Modifier.padding(start = 4.dp, top = 2.dp)
                                                )
                                            }
                                        }

                                        Box(modifier = Modifier.weight(1f)) {
                                            OutlinedTextField(
                                                value = pelunasanTanggal,
                                                onValueChange = { },
                                                readOnly = true,
                                                label = { Text("Tgl Pelunasan", fontSize = 11.sp) },
                                                placeholder = { Text("Pilih tgl", fontSize = 11.sp) },
                                                trailingIcon = {
                                                    Icon(
                                                        Icons.Default.CalendarToday,
                                                        contentDescription = "Pilih Tanggal Pelunasan",
                                                        modifier = Modifier.size(16.dp),
                                                        tint = textSecondary
                                                    )
                                                },
                                                modifier = Modifier.fillMaxWidth(),
                                                singleLine = true,
                                                shape = RoundedCornerShape(8.dp)
                                            )
                                            Box(
                                                modifier = Modifier
                                                    .matchParentSize()
                                                    .clickable { showDatePicker(pelunasanTanggal) { pelunasanTanggal = it } }
                                            )
                                        }
                                    }

                                    // Upload Foto Bukti Pelunasan (Sleek Modern Component)
                                    HpProofPhotoCard(
                                        title = "Bukti Transfer Pelunasan",
                                        proofPath = pelunasanProofPath,
                                        isRecommended = pelunasanVal > 0,
                                        cardBg = cardBg,
                                        borderCol = borderCol,
                                        textPrimary = textPrimary,
                                        textSecondary = textSecondary,
                                        accentColor = if (tipe == "PIUTANG") Color(0xFF005321) else ApexRed,
                                        onPickPhoto = { pelunasanPhotoPicker.launch("image/*") },
                                        onPreviewPhoto = {
                                            previewImagePath = pelunasanProofPath
                                            previewImageTitle = "Bukti Transfer Pelunasan - $pihak"
                                        },
                                        onRemovePhoto = { pelunasanProofPath = null }
                                    )
                                }
                            }
                        }
                    }
                }

                    // 5. Catatan / Petunjuk Pembayaran
                    Card(
                        colors = CardDefaults.cardColors(containerColor = cardBg),
                        shape = RoundedCornerShape(12.dp),
                        border = CardDefaults.outlinedCardBorder().copy(brush = androidx.compose.ui.graphics.SolidColor(borderCol)),
                        modifier = Modifier.fillMaxWidth()
                    ) {
                        Column(modifier = Modifier.padding(12.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                            Text("Catatan / Instruksi Pembayaran", fontSize = 11.sp, fontWeight = FontWeight.Bold, color = textSecondary)
                            OutlinedTextField(
                                value = catatan,
                                onValueChange = { catatan = it },
                                modifier = Modifier.fillMaxWidth(),
                                minLines = 2,
                                maxLines = 4,
                                shape = RoundedCornerShape(8.dp)
                            )
                        }
                    }

                    Spacer(modifier = Modifier.height(30.dp))
                }
            }
        }
    }

    // Full screen image preview dialog
    if (previewImagePath != null) {
        FullScreenImageViewer(
            model = previewImagePath,
            title = previewImageTitle,
            onDismiss = { previewImagePath = null }
        )
    }
}
