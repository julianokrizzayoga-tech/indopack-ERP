package com.gudangku.admin.ui.screens.suratjalan

import com.gudangku.admin.data.local.entities.alamatTujuan
import android.content.Intent
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.PickVisualMediaRequest
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import androidx.core.content.FileProvider
import androidx.lifecycle.viewmodel.compose.viewModel
import androidx.navigation.NavController
import com.gudangku.admin.GudangKuApp
import com.gudangku.admin.data.local.entities.SuratJalanEntity
import com.gudangku.admin.data.repository.InvoiceWithDetails
import com.gudangku.admin.ui.navigation.Screen
import com.gudangku.admin.ui.theme.*
import com.gudangku.admin.utils.Formatters
import com.gudangku.admin.utils.PdfService
import com.gudangku.admin.utils.StorageHelper
import kotlinx.coroutines.launch

@Composable
fun SuratJalanScreen(
    navController: NavController,
    viewModel: SuratJalanViewModel = viewModel()
) {
    val context = LocalContext.current
    val coroutineScope = rememberCoroutineScope()
    val repo = (context.applicationContext as GudangKuApp).repository
    val allSuratJalan by viewModel.allSuratJalan.collectAsState()
    val invoiceMap by viewModel.invoiceMap.collectAsState()

    val isDark = MaterialTheme.colorScheme.background.red < 0.5f

    val bgPage = MaterialTheme.colorScheme.background
    val cardBg = if (isDark) CardDark else Color.White
    val subCardBg = if (isDark) CardDarkElevated else SurfaceContainerLow
    val borderCol = if (isDark) BorderDark else BorderLight
    val textPrimary = MaterialTheme.colorScheme.onBackground
    val textSecondary = if (isDark) TextSecondary else TextSecondaryLight
    val textTertiary = if (isDark) TextTertiary else TextTertiaryLight

    var searchQuery by remember { mutableStateOf("") }
    var selectedFilter by remember { mutableStateOf("Semua") } // Semua, Terkirim, Diproses
    var selectedSjForKurir by remember { mutableStateOf<SuratJalanEntity?>(null) }
    var selectedSjForReceipt by remember { mutableStateOf<SuratJalanEntity?>(null) }

    val filteredList = allSuratJalan.filter { sj ->
        val invDetails = invoiceMap[sj.invoiceId]
        val customerName = invDetails?.customer?.namaCustomer ?: ""
        val businessName = invDetails?.customer?.namaBisnis ?: ""
        val invoiceNo = invDetails?.invoice?.nomorInvoice ?: ""

        val matchesQuery = searchQuery.isEmpty() ||
                sj.nomorSuratJalan.contains(searchQuery, ignoreCase = true) ||
                (sj.namaKurir ?: "").contains(searchQuery, ignoreCase = true) ||
                customerName.contains(searchQuery, ignoreCase = true) ||
                businessName.contains(searchQuery, ignoreCase = true) ||
                invoiceNo.contains(searchQuery, ignoreCase = true)

        val isKurirMissing = sj.namaKurir.isNullOrBlank() || sj.catatan == "Kurir Belum Diisi"
        val matchesFilter = when (selectedFilter) {
            "Siap Muat" -> isKurirMissing
            "Dalam Pengiriman" -> !isKurirMissing
            "Terkirim Lengkap" -> !isKurirMissing && !sj.namaPenerima.isNullOrBlank()
            else -> true
        }

        matchesQuery && matchesFilter
    }

    if (selectedSjForKurir != null) {
        val targetSj = selectedSjForKurir!!
        IsiKurirDialog(
            suratJalan = targetSj,
            onDismiss = { selectedSjForKurir = null },
            onSave = { namaKurir, nopol, catatan ->
                viewModel.updateKurir(
                    suratJalanId = targetSj.id,
                    namaKurir = namaKurir,
                    nomorKendaraan = nopol,
                    catatan = catatan
                ) {
                    selectedSjForKurir = null
                }
            }
        )
    }

    if (selectedSjForReceipt != null) {
        val targetSj = selectedSjForReceipt!!
        val invDetails = invoiceMap[targetSj.invoiceId]
        KonfirmasiTerimaBarangDialog(
            suratJalan = targetSj,
            invDetails = invDetails,
            onDismiss = { selectedSjForReceipt = null },
            onConfirm = { namaPenerima, fotoPath, isCodPaid ->
                viewModel.confirmDeliveryReceipt(
                    suratJalanId = targetSj.id,
                    namaPenerima = namaPenerima,
                    buktiFotoPath = fotoPath,
                    isCodPaid = isCodPaid
                ) {
                    selectedSjForReceipt = null
                }
            }
        )
    }

    Scaffold(
        topBar = {
            Surface(
                color = cardBg,
                shadowElevation = 2.dp,
                modifier = Modifier.fillMaxWidth()
            ) {
                Column(
                    modifier = Modifier
                        .fillMaxWidth()
                        .statusBarsPadding()
                        .padding(horizontal = 16.dp, vertical = 12.dp)
                ) {
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.SpaceBetween,
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            IconButton(
                                onClick = {
                                    navController.navigate(Screen.Dashboard.route) {
                                        popUpTo(Screen.Dashboard.route) { inclusive = false }
                                        launchSingleTop = true
                                    }
                                },
                                modifier = Modifier.size(36.dp)
                            ) {
                                Icon(Icons.Default.ArrowBack, contentDescription = "Kembali ke Beranda", tint = textPrimary)
                            }
                            Spacer(modifier = Modifier.width(4.dp))
                            Box(
                                modifier = Modifier
                                    .size(36.dp)
                                    .clip(RoundedCornerShape(8.dp))
                                    .background(ApexRed),
                                contentAlignment = Alignment.Center
                            ) {
                                Icon(
                                    Icons.Default.LocalShipping,
                                    contentDescription = null,
                                    tint = Color.White,
                                    modifier = Modifier.size(20.dp)
                                )
                            }
                            Spacer(modifier = Modifier.width(10.dp))
                            Column {
                                Text(
                                    text = "IndoPack Lestari",
                                    fontSize = 15.sp,
                                    fontWeight = FontWeight.Bold,
                                    color = textPrimary
                                )
                                Text(
                                    text = "Logistik & Distribusi Pabrik",
                                    fontSize = 11.sp,
                                    color = textSecondary
                                )
                            }
                        }

                        Surface(
                            shape = RoundedCornerShape(20.dp),
                            color = ApexRedContainer.copy(alpha = 0.5f),
                            border = androidx.compose.foundation.BorderStroke(1.dp, ApexRed.copy(alpha = 0.3f))
                        ) {
                            Row(
                                modifier = Modifier.padding(horizontal = 10.dp, vertical = 5.dp),
                                verticalAlignment = Alignment.CenterVertically
                            ) {
                                Icon(Icons.Default.LocalShipping, contentDescription = null, tint = ApexRed, modifier = Modifier.size(13.dp))
                                Spacer(modifier = Modifier.width(5.dp))
                                Text("${allSuratJalan.size} Rit", fontSize = 11.sp, fontWeight = FontWeight.Bold, color = ApexRedDark)
                            }
                        }
                    }
                }
            }
        },
        containerColor = bgPage
    ) { padding ->
        LazyColumn(
            modifier = Modifier
                .fillMaxSize()
                .padding(padding),
            contentPadding = PaddingValues(bottom = 96.dp)
        ) {
            // 1. PAGE HEADER & METRIC PULSE
            item {
                Column(modifier = Modifier.padding(horizontal = 16.dp, vertical = 12.dp)) {
                    Text(
                        text = "Surat Jalan & Pengiriman",
                        fontSize = 20.sp,
                        fontWeight = FontWeight.Bold,
                        color = textPrimary
                    )
                    Text(
                        text = "Relasi 1:1 Invoice • Delivery Notes & Dispatch Monitoring",
                        fontSize = 12.sp,
                        color = textSecondary
                    )

                    Spacer(modifier = Modifier.height(14.dp))

                    // BENTO DISPATCH SUMMARY (3 Columns)
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.spacedBy(8.dp)
                    ) {
                        Card(
                            modifier = Modifier.weight(1f),
                            shape = RoundedCornerShape(12.dp),
                            colors = CardDefaults.cardColors(containerColor = cardBg),
                            border = androidx.compose.foundation.BorderStroke(1.dp, borderCol)
                        ) {
                            Column(modifier = Modifier.padding(10.dp)) {
                                Text("TOTAL DISPATCH", fontSize = 9.sp, fontWeight = FontWeight.Bold, color = textTertiary)
                                Spacer(modifier = Modifier.height(4.dp))
                                Text("${allSuratJalan.size} Rit", fontSize = 17.sp, fontWeight = FontWeight.Bold, color = textPrimary)
                                Text("Tercatat", fontSize = 10.sp, color = textSecondary)
                            }
                        }

                        Card(
                            modifier = Modifier.weight(1f),
                            shape = RoundedCornerShape(12.dp),
                            colors = CardDefaults.cardColors(containerColor = ApexRedContainer.copy(alpha = 0.3f)),
                            border = androidx.compose.foundation.BorderStroke(1.dp, ApexRed.copy(alpha = 0.4f))
                        ) {
                            Column(modifier = Modifier.padding(10.dp)) {
                                Text("PENGIRIMAN", fontSize = 9.sp, fontWeight = FontWeight.Bold, color = ApexRedDark)
                                Spacer(modifier = Modifier.height(4.dp))
                                Text("Aktif", fontSize = 17.sp, fontWeight = FontWeight.Bold, color = ApexRed)
                                Text("Armada Gudang", fontSize = 10.sp, color = textSecondary)
                            }
                        }

                        Card(
                            modifier = Modifier.weight(1f),
                            shape = RoundedCornerShape(12.dp),
                            colors = CardDefaults.cardColors(containerColor = cardBg),
                            border = androidx.compose.foundation.BorderStroke(1.dp, borderCol)
                        ) {
                            Column(modifier = Modifier.padding(10.dp)) {
                                Text("VERIFIKASI TTD", fontSize = 9.sp, fontWeight = FontWeight.Bold, color = StitchTertiary)
                                Spacer(modifier = Modifier.height(4.dp))
                                Text("4 Pihak", fontSize = 17.sp, fontWeight = FontWeight.Bold, color = StitchTertiary)
                                Text("Standar Pabrik", fontSize = 10.sp, color = textSecondary)
                            }
                        }
                    }

                    Spacer(modifier = Modifier.height(14.dp))

                    // Search input
                    OutlinedTextField(
                        value = searchQuery,
                        onValueChange = { searchQuery = it },
                        placeholder = { Text("Cari no surat jalan (OUT/IPL/..), kurir...", fontSize = 12.sp, color = textTertiary) },
                        leadingIcon = { Icon(Icons.Default.Search, contentDescription = null, tint = textSecondary, modifier = Modifier.size(20.dp)) },
                        trailingIcon = {
                            if (searchQuery.isNotEmpty()) {
                                IconButton(onClick = { searchQuery = "" }) {
                                    Icon(Icons.Default.Close, contentDescription = "Clear", tint = textSecondary, modifier = Modifier.size(18.dp))
                                }
                            }
                        },
                        modifier = Modifier.fillMaxWidth(),
                        shape = RoundedCornerShape(12.dp),
                        colors = OutlinedTextFieldDefaults.colors(
                            focusedContainerColor = cardBg,
                            unfocusedContainerColor = cardBg,
                            focusedBorderColor = ApexRed,
                            unfocusedBorderColor = borderCol,
                            focusedTextColor = textPrimary,
                            unfocusedTextColor = textPrimary
                        ),
                        singleLine = true
                    )

                    Spacer(modifier = Modifier.height(10.dp))

                    // Filter chips
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .horizontalScroll(rememberScrollState()),
                        horizontalArrangement = Arrangement.spacedBy(6.dp)
                    ) {
                        listOf("Semua (${allSuratJalan.size})", "Siap Muat", "Dalam Pengiriman", "Terkirim Lengkap").forEach { label ->
                            val isSelected = (selectedFilter == "Semua" && label.startsWith("Semua")) || selectedFilter == label
                            Surface(
                                shape = RoundedCornerShape(20.dp),
                                color = if (isSelected) ApexRed else cardBg,
                                border = androidx.compose.foundation.BorderStroke(1.dp, if (isSelected) ApexRed else borderCol),
                                modifier = Modifier.clickable { selectedFilter = if (label.startsWith("Semua")) "Semua" else label }
                            ) {
                                Text(
                                    text = label,
                                    fontSize = 11.sp,
                                    fontWeight = if (isSelected) FontWeight.Bold else FontWeight.Medium,
                                    color = if (isSelected) Color.White else textPrimary,
                                    modifier = Modifier.padding(horizontal = 12.dp, vertical = 6.dp)
                                )
                            }
                        }
                    }
                }
            }

            // 2. SURAT JALAN LIST
            if (filteredList.isEmpty()) {
                item {
                    Box(
                        modifier = Modifier
                            .fillMaxWidth()
                            .padding(top = 40.dp),
                        contentAlignment = Alignment.Center
                    ) {
                        Column(horizontalAlignment = Alignment.CenterHorizontally) {
                            Icon(Icons.Default.LocalShipping, contentDescription = null, tint = textTertiary, modifier = Modifier.size(56.dp))
                            Spacer(modifier = Modifier.height(12.dp))
                            Text("Belum ada Surat Jalan diterbitkan", color = textSecondary, fontWeight = FontWeight.Medium, fontSize = 14.sp)
                            Spacer(modifier = Modifier.height(4.dp))
                            Text("Buka menu Invoices ➔ Pilih Pesanan ➔ Klik 'Buat Surat Jalan'", color = textTertiary, fontSize = 11.sp)
                        }
                    }
                }
            } else {
                items(filteredList, key = { it.id }) { sj ->
                    val invDetails = invoiceMap[sj.invoiceId]
                    StitchSuratJalanCard(
                        sj = sj,
                        invDetails = invDetails,
                        cardBg = cardBg,
                        subCardBg = subCardBg,
                        borderCol = borderCol,
                        textPrimary = textPrimary,
                        textSecondary = textSecondary,
                        textTertiary = textTertiary,
                        onEditKurir = { selectedSjForKurir = sj },
                        onConfirmReceipt = { selectedSjForReceipt = sj },
                        onOpenPdf = {
                            coroutineScope.launch {
                                try {
                                    val details = invDetails ?: repo.getInvoiceWithDetails(sj.invoiceId)
                                    if (details != null) {
                                        val file = PdfService.generateSuratJalanPdf(
                                            context = context,
                                            suratJalan = sj,
                                            invoice = details.invoice,
                                            customer = details.customer,
                                            items = details.items
                                        )
                                        val uri = FileProvider.getUriForFile(context, "${context.packageName}.provider", file)
                                        val intent = Intent(Intent.ACTION_VIEW).apply {
                                            setDataAndType(uri, "application/pdf")
                                            flags = Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK
                                        }
                                        context.startActivity(intent)
                                    }
                                } catch (e: Exception) {
                                    e.printStackTrace()
                                }
                            }
                        }
                    )
                }
            }

            // 3. QUICK FLOATING ACTION BANNER
            item {
                Card(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(horizontal = 16.dp, vertical = 12.dp),
                    shape = RoundedCornerShape(14.dp),
                    colors = CardDefaults.cardColors(containerColor = ApexRed)
                ) {
                    Row(
                        modifier = Modifier.padding(16.dp),
                        horizontalArrangement = Arrangement.SpaceBetween,
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Column(modifier = Modifier.weight(1f)) {
                            Text(
                                text = "Muat Pengiriman Baru?",
                                fontSize = 14.sp,
                                fontWeight = FontWeight.Bold,
                                color = Color.White
                            )
                            Spacer(modifier = Modifier.height(2.dp))
                            Text(
                                text = "Tarik otomatis data pesanan siap kirim dari Invoice yang belum memiliki surat jalan.",
                                fontSize = 11.sp,
                                color = Color.White.copy(alpha = 0.85f)
                            )
                        }
                        Spacer(modifier = Modifier.width(12.dp))
                        Button(
                            onClick = { navController.navigate(Screen.Invoices.route) },
                            shape = CircleShape,
                            colors = ButtonDefaults.buttonColors(containerColor = Color.White, contentColor = ApexRed),
                            contentPadding = PaddingValues(10.dp)
                        ) {
                            Icon(Icons.Default.ArrowForward, contentDescription = null, modifier = Modifier.size(18.dp))
                        }
                    }
                }
            }
        }
    }
}

@Composable
fun StitchSuratJalanCard(
    sj: SuratJalanEntity,
    invDetails: InvoiceWithDetails?,
    cardBg: Color,
    subCardBg: Color,
    borderCol: Color,
    textPrimary: Color,
    textSecondary: Color,
    textTertiary: Color,
    onEditKurir: () -> Unit,
    onConfirmReceipt: () -> Unit,
    onOpenPdf: () -> Unit
) {
    val isKurirMissing = sj.namaKurir.isNullOrBlank() || sj.catatan == "Kurir Belum Diisi"
    val isDiterima = sj.status == "DITERIMA"

    val customerName = invDetails?.customer?.namaBisnis?.takeIf { it.isNotBlank() }
        ?: invDetails?.customer?.namaCustomer?.takeIf { it.isNotBlank() }
        ?: "Customer Umum"
    val customerPhone = invDetails?.customer?.phone?.takeIf { it.isNotBlank() }
    val alamatTujuan = invDetails?.let { it.invoice.alamatTujuan(it.customer) }
        ?: "Ambil di gudang / Lokasi toko"
    
    // Tampilkan HANYA 1 nomor faktur/SJ agar ringkas dan tidak memakan tempat
    val nomorDisplay = sj.nomorSuratJalan.takeIf { it.isNotBlank() }
        ?: (invDetails?.invoice?.nomorInvoice?.takeIf { it.isNotBlank() } ?: "SJ-${sj.invoiceId.takeLast(6)}")

    val items = invDetails?.items ?: emptyList()
    val totalPcs = items.sumOf { it.qty }
    val totalDus = items.sumOf { (it.qty / 1000).coerceAtLeast(1) }

    Card(
        modifier = Modifier
            .fillMaxWidth()
            .padding(horizontal = 14.dp, vertical = 4.dp),
        shape = RoundedCornerShape(10.dp),
        colors = CardDefaults.cardColors(containerColor = cardBg),
        border = androidx.compose.foundation.BorderStroke(1.dp, borderCol)
    ) {
        Column(
            modifier = Modifier.padding(12.dp),
            verticalArrangement = Arrangement.spacedBy(8.dp)
        ) {
            // Header: 1 Nomor Dokumen + Status Badge (Simetris Kiri-Kanan)
            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.SpaceBetween,
                verticalAlignment = Alignment.CenterVertically
            ) {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    Icon(
                        Icons.Default.LocalShipping,
                        contentDescription = null,
                        tint = ApexRed,
                        modifier = Modifier.size(16.dp)
                    )
                    Text(
                        text = nomorDisplay,
                        fontFamily = FontFamily.Monospace,
                        fontSize = 12.5.sp,
                        fontWeight = FontWeight.Bold,
                        color = ApexRed
                    )
                }

                Surface(
                    shape = RoundedCornerShape(6.dp),
                    color = when {
                        isDiterima -> Color(0xFFD1FAE5)
                        isKurirMissing -> ApexRedContainer
                        else -> Color(0xFFE0E7FF)
                    }
                ) {
                    Text(
                        text = when {
                            isDiterima -> "Diterima"
                            isKurirMissing -> "Siap Muat"
                            else -> "Dalam Kirim"
                        },
                        fontSize = 10.sp,
                        fontWeight = FontWeight.Bold,
                        color = when {
                            isDiterima -> Color(0xFF065F46)
                            isKurirMissing -> ApexRed
                            else -> Color(0xFF3730A3)
                        },
                        modifier = Modifier.padding(horizontal = 8.dp, vertical = 2.5.dp)
                    )
                }
            }

            // Info Pelanggan & Alamat (Ringkas, 1 baris alamat)
            Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.SpaceBetween,
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Text(
                        text = customerName,
                        fontSize = 12.5.sp,
                        fontWeight = FontWeight.Bold,
                        color = textPrimary,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                        modifier = Modifier.weight(1f, fill = false)
                    )
                    if (customerPhone != null) {
                        Text(
                            text = customerPhone,
                            fontSize = 11.sp,
                            color = textSecondary
                        )
                    }
                }
                Text(
                    text = alamatTujuan,
                    fontSize = 11.sp,
                    color = textSecondary,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis
                )
            }

            HorizontalDivider(thickness = 0.5.dp, color = borderCol)

            // Kolom Muatan & Kurir: 50% / 50% Sempurna Simetris
            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.SpaceBetween,
                verticalAlignment = Alignment.CenterVertically
            ) {
                Column(modifier = Modifier.weight(1f)) {
                    Text("Total Muatan", fontSize = 10.sp, color = textSecondary)
                    Text(
                        text = "${if (totalDus > 0) "$totalDus Dus • " else ""}${Formatters.formatNumber(totalPcs.toDouble())} Pcs",
                        fontSize = 11.5.sp,
                        fontWeight = FontWeight.SemiBold,
                        color = textPrimary,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis
                    )
                }

                Column(
                    modifier = Modifier.weight(1f),
                    horizontalAlignment = Alignment.End
                ) {
                    Text("Kurir / Armada", fontSize = 10.sp, color = textSecondary)
                    Text(
                        text = if (isKurirMissing) "Belum Diisi" else (sj.namaKurir ?: "-"),
                        fontSize = 11.5.sp,
                        fontWeight = FontWeight.SemiBold,
                        color = if (isKurirMissing) ApexRed else textPrimary,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis
                    )
                }
            }

            // Tombol Aksi: Bobot Simetris Rata (Weight 1f)
            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.spacedBy(8.dp),
                verticalAlignment = Alignment.CenterVertically
            ) {
                OutlinedButton(
                    onClick = onEditKurir,
                    modifier = Modifier.weight(1f).height(34.dp),
                    shape = RoundedCornerShape(8.dp),
                    border = androidx.compose.foundation.BorderStroke(1.dp, borderCol),
                    contentPadding = PaddingValues(horizontal = 4.dp, vertical = 0.dp)
                ) {
                    Icon(Icons.Default.Edit, contentDescription = null, modifier = Modifier.size(13.dp), tint = textSecondary)
                    Spacer(modifier = Modifier.width(4.dp))
                    Text(if (isKurirMissing) "Isi Kurir" else "Ubah Kurir", fontSize = 11.sp, color = textSecondary)
                }

                if (!isDiterima) {
                    Button(
                        onClick = onConfirmReceipt,
                        modifier = Modifier.weight(1f).height(34.dp),
                        shape = RoundedCornerShape(8.dp),
                        colors = ButtonDefaults.buttonColors(containerColor = Color(0xFF059669)),
                        contentPadding = PaddingValues(horizontal = 4.dp, vertical = 0.dp)
                    ) {
                        Icon(Icons.Default.CheckCircle, contentDescription = null, tint = Color.White, modifier = Modifier.size(13.dp))
                        Spacer(modifier = Modifier.width(4.dp))
                        Text("Terima", fontSize = 11.sp, fontWeight = FontWeight.Bold, color = Color.White)
                    }
                }

                Button(
                    onClick = onOpenPdf,
                    modifier = Modifier.weight(1f).height(34.dp),
                    shape = RoundedCornerShape(8.dp),
                    colors = ButtonDefaults.buttonColors(containerColor = ApexRed),
                    contentPadding = PaddingValues(horizontal = 4.dp, vertical = 0.dp)
                ) {
                    Icon(Icons.Default.PictureAsPdf, contentDescription = null, tint = Color.White, modifier = Modifier.size(13.dp))
                    Spacer(modifier = Modifier.width(4.dp))
                    Text("PDF", fontSize = 11.sp, fontWeight = FontWeight.Bold, color = Color.White)
                }
            }
        }
    }
}

@Composable
fun IsiKurirDialog(
    suratJalan: SuratJalanEntity,
    onDismiss: () -> Unit,
    onSave: (namaKurir: String, nopol: String?, catatan: String?) -> Unit
) {
    var kurir by remember { mutableStateOf(suratJalan.namaKurir ?: "") }
    var nopol by remember { mutableStateOf("") }
    var catatan by remember { mutableStateOf(if (suratJalan.catatan == "Kurir Belum Diisi") "" else (suratJalan.catatan ?: "")) }

    androidx.compose.ui.window.Dialog(onDismissRequest = onDismiss) {
        Card(
            shape = RoundedCornerShape(16.dp),
            colors = CardDefaults.cardColors(containerColor = MaterialTheme.colorScheme.surface),
            border = androidx.compose.foundation.BorderStroke(1.dp, MaterialTheme.colorScheme.outlineVariant),
            modifier = Modifier
                .fillMaxWidth()
                .padding(16.dp)
        ) {
            Column(
                modifier = Modifier.padding(20.dp),
                verticalArrangement = Arrangement.spacedBy(14.dp)
            ) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Box(
                        modifier = Modifier
                            .size(36.dp)
                            .clip(CircleShape)
                            .background(ApexRed.copy(alpha = 0.12f)),
                        contentAlignment = Alignment.Center
                    ) {
                        Icon(Icons.Default.LocalShipping, contentDescription = null, tint = ApexRed, modifier = Modifier.size(20.dp))
                    }
                    Spacer(modifier = Modifier.width(10.dp))
                    Column {
                        Text("Lengkapi Info Kurir", fontWeight = FontWeight.Bold, fontSize = 16.sp)
                        Text(suratJalan.nomorSuratJalan, fontSize = 11.sp, fontFamily = FontFamily.Monospace, color = MaterialTheme.colorScheme.onSurfaceVariant)
                    }
                }

                OutlinedTextField(
                    value = kurir,
                    onValueChange = { kurir = it },
                    label = { Text("Nama Pengangkut / Kurir *") },
                    placeholder = { Text("Contoh: Budi / JNE / Driver Toko") },
                    singleLine = true,
                    modifier = Modifier.fillMaxWidth(),
                    shape = RoundedCornerShape(10.dp)
                )

                OutlinedTextField(
                    value = nopol,
                    onValueChange = { nopol = it },
                    label = { Text("Nomor Kendaraan / Plat (Opsional)") },
                    placeholder = { Text("Contoh: B 1234 CD") },
                    singleLine = true,
                    modifier = Modifier.fillMaxWidth(),
                    shape = RoundedCornerShape(10.dp)
                )

                OutlinedTextField(
                    value = catatan,
                    onValueChange = { catatan = it },
                    label = { Text("Catatan Pengiriman (Opsional)") },
                    placeholder = { Text("Contoh: Titip ke satpam / Barang rapuh") },
                    modifier = Modifier.fillMaxWidth(),
                    shape = RoundedCornerShape(10.dp)
                )

                Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    OutlinedButton(
                        onClick = onDismiss,
                        modifier = Modifier.weight(1f),
                        shape = RoundedCornerShape(10.dp)
                    ) {
                        Text("Batal")
                    }
                    Button(
                        onClick = {
                            if (kurir.isNotBlank()) {
                                onSave(kurir.trim(), nopol.trim().ifBlank { null }, catatan.trim().ifBlank { null })
                            }
                        },
                        modifier = Modifier.weight(1f),
                        shape = RoundedCornerShape(10.dp),
                        colors = ButtonDefaults.buttonColors(containerColor = ApexRed),
                        enabled = kurir.isNotBlank()
                    ) {
                        Text("Simpan", color = Color.White, fontWeight = FontWeight.Bold)
                    }
                }
            }
        }
    }
}

@Composable
fun KonfirmasiTerimaBarangDialog(
    suratJalan: SuratJalanEntity,
    invDetails: InvoiceWithDetails?,
    onDismiss: () -> Unit,
    onConfirm: (namaPenerima: String, buktiFotoPath: String?, isCodPaid: Boolean) -> Unit
) {
    val context = LocalContext.current
    val invoice = invDetails?.invoice
    val remaining = invoice?.remainingAmount ?: invDetails?.remainingBalance ?: 0.0
    val terms = invoice?.paymentTerms ?: "CASH"

    val coroutineScope = rememberCoroutineScope()
    var namaPenerima by remember {
        mutableStateOf(suratJalan.namaPenerima ?: invDetails?.customer?.namaCustomer ?: "")
    }
    var buktiFotoUri by remember { mutableStateOf<android.net.Uri?>(null) }
    var buktiFotoPath by remember { mutableStateOf(suratJalan.buktiFotoPath) }
    var isCodPaid by remember { mutableStateOf(remaining > 0.0 && terms == "DP_COD") }

    val photoPickerLauncher = rememberLauncherForActivityResult(
        contract = ActivityResultContracts.PickVisualMedia()
    ) { uri: android.net.Uri? ->
        if (uri != null) {
            buktiFotoUri = uri
            coroutineScope.launch {
                val saved = StorageHelper.saveUriToInternalStorage(context, uri, "bukti_terima_sj", "sj_${suratJalan.id}")
                if (saved != null) {
                    buktiFotoPath = saved
                }
            }
        }
    }

    Dialog(onDismissRequest = onDismiss) {
        Card(
            shape = RoundedCornerShape(16.dp),
            colors = CardDefaults.cardColors(containerColor = MaterialTheme.colorScheme.surface),
            border = androidx.compose.foundation.BorderStroke(1.dp, MaterialTheme.colorScheme.outlineVariant),
            modifier = Modifier
                .fillMaxWidth()
                .padding(16.dp)
        ) {
            Column(
                modifier = Modifier
                    .padding(20.dp)
                    .verticalScroll(rememberScrollState()),
                verticalArrangement = Arrangement.spacedBy(14.dp)
            ) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Box(
                        modifier = Modifier
                            .size(36.dp)
                            .clip(CircleShape)
                            .background(Color(0xFF10B981).copy(alpha = 0.15f)),
                        contentAlignment = Alignment.Center
                    ) {
                        Icon(
                            Icons.Default.Verified,
                            contentDescription = null,
                            tint = Color(0xFF10B981),
                            modifier = Modifier.size(20.dp)
                        )
                    }
                    Spacer(modifier = Modifier.width(10.dp))
                    Column {
                        Text("Konfirmasi Terima Barang", fontWeight = FontWeight.Bold, fontSize = 16.sp)
                        Text(
                            suratJalan.nomorSuratJalan,
                            fontSize = 11.sp,
                            fontFamily = FontFamily.Monospace,
                            color = MaterialTheme.colorScheme.onSurfaceVariant
                        )
                    }
                }

                // Info Syarat Pembayaran & Otomasi Jatuh Tempo
                Surface(
                    shape = RoundedCornerShape(8.dp),
                    color = Color(0xFFEFF6FF),
                    border = androidx.compose.foundation.BorderStroke(1.dp, Color(0xFFBFDBFE)),
                    modifier = Modifier.fillMaxWidth()
                ) {
                    Column(modifier = Modifier.padding(10.dp)) {
                        Text(
                            text = "SYARAT PEMBAYARAN: ${when (terms) {
                                "DP_COD" -> "DP + Pelunasan COD Saat Barang Tiba"
                                "TEMPO_7" -> "Tempo 7 Hari sejak Diterima"
                                "TEMPO_14" -> "Tempo 14 Hari sejak Diterima"
                                "TEMPO_30" -> "Tempo 30 Hari sejak Diterima"
                                else -> "Lunas Tunai / Cash"
                            }}",
                            fontWeight = FontWeight.Bold,
                            fontSize = 10.5.sp,
                            color = Color(0xFF1E40AF)
                        )
                        Spacer(modifier = Modifier.height(2.dp))
                        Text(
                            text = when {
                                terms.startsWith("TEMPO") -> "Tanggal terima hari ini menjadi acuan hitungan jatuh tempo piutang di sistem."
                                terms == "DP_COD" -> "Sisa tagihan senilai ${Formatters.formatRupiah(remaining)} dapat dilunasi ke kurir."
                                else -> "Barang serah terima lunas. Alokasi HPP stok gudang terpotong via FIFO."
                            },
                            fontSize = 10.sp,
                            color = Color(0xFF1E3A8A)
                        )
                    }
                }

                OutlinedTextField(
                    value = namaPenerima,
                    onValueChange = { namaPenerima = it },
                    label = { Text("Nama Penerima di Lokasi *") },
                    placeholder = { Text("Contoh: Pak Anton (Owner / Gudang)") },
                    singleLine = true,
                    modifier = Modifier.fillMaxWidth(),
                    shape = RoundedCornerShape(10.dp)
                )

                // Tombol Foto Bukti / Tanda Terima
                OutlinedButton(
                    onClick = {
                        photoPickerLauncher.launch(
                            PickVisualMediaRequest(ActivityResultContracts.PickVisualMedia.ImageOnly)
                        )
                    },
                    modifier = Modifier.fillMaxWidth(),
                    shape = RoundedCornerShape(10.dp)
                ) {
                    Icon(
                        Icons.Default.CameraAlt,
                        contentDescription = null,
                        modifier = Modifier.size(16.dp)
                    )
                    Spacer(modifier = Modifier.width(8.dp))
                    Text(
                        text = if (!buktiFotoPath.isNullOrBlank()) "Ganti Bukti Tanda Terima / TTD" else "Upload Bukti Tanda Terima / TTD",
                        fontSize = 11.5.sp
                    )
                }

                if (!buktiFotoPath.isNullOrBlank()) {
                    Text(
                        text = "✓ Bukti foto / TTD tersimpan",
                        fontSize = 10.5.sp,
                        color = Color(0xFF059669),
                        fontWeight = FontWeight.Medium
                    )
                }

                // Pelunasan COD jika terms == DP_COD atau ada sisa tagihan
                if (remaining > 0.0) {
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .clip(RoundedCornerShape(8.dp))
                            .background(Color(0xFFFEF3C7))
                            .border(1.dp, Color(0xFFFDE68A), RoundedCornerShape(8.dp))
                            .padding(horizontal = 10.dp, vertical = 6.dp),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.SpaceBetween
                    ) {
                        Column(modifier = Modifier.weight(1f)) {
                            Text(
                                "Pelunasan COD di Tempat",
                                fontWeight = FontWeight.Bold,
                                fontSize = 11.sp,
                                color = Color(0xFF92400E)
                            )
                            Text(
                                "Nominal: ${Formatters.formatRupiah(remaining)}",
                                fontSize = 10.5.sp,
                                color = Color(0xFF78350F)
                            )
                        }
                        Checkbox(
                            checked = isCodPaid,
                            onCheckedChange = { isCodPaid = it }
                        )
                    }
                }

                Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    OutlinedButton(
                        onClick = onDismiss,
                        modifier = Modifier.weight(1f),
                        shape = RoundedCornerShape(10.dp)
                    ) {
                        Text("Batal")
                    }
                    Button(
                        onClick = {
                            if (namaPenerima.isNotBlank()) {
                                onConfirm(namaPenerima.trim(), buktiFotoPath, isCodPaid)
                            }
                        },
                        modifier = Modifier.weight(1f),
                        shape = RoundedCornerShape(10.dp),
                        colors = ButtonDefaults.buttonColors(containerColor = Color(0xFF10B981)),
                        enabled = namaPenerima.isNotBlank()
                    ) {
                        Text("Konfirmasi", color = Color.White, fontWeight = FontWeight.Bold)
                    }
                }
            }
        }
    }
}
