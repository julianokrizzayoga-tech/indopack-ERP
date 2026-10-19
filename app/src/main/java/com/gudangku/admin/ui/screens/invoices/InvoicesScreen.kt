package com.gudangku.admin.ui.screens.invoices

import android.widget.Toast
import androidx.compose.animation.core.*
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
import androidx.lifecycle.viewmodel.compose.viewModel
import androidx.navigation.NavController
import com.gudangku.admin.data.local.entities.InvoiceEntity
import com.gudangku.admin.ui.navigation.Screen
import com.gudangku.admin.ui.screens.orders.PaymentRecordDialog
import com.gudangku.admin.ui.theme.*
import com.gudangku.admin.utils.Formatters

@Composable
fun InvoicesScreen(
    navController: NavController,
    viewModel: InvoicesViewModel = viewModel()
) {
    val context = LocalContext.current
    val errorMessage by viewModel.errorMessage.collectAsState()
    LaunchedEffect(errorMessage) {
        errorMessage?.let {
            Toast.makeText(context, it, Toast.LENGTH_LONG).show()
            viewModel.clearError()
        }
    }
    val isDark = MaterialTheme.colorScheme.background.red < 0.5f

    val bgPage = MaterialTheme.colorScheme.background
    val cardBg = if (isDark) CardDark else Color.White
    val subCardBg = if (isDark) CardDarkElevated else SurfaceContainerLow
    val borderCol = if (isDark) BorderDark else BorderLight
    val textPrimary = MaterialTheme.colorScheme.onBackground
    val textSecondary = if (isDark) TextSecondary else TextSecondaryLight
    val textTertiary = if (isDark) TextTertiary else TextTertiaryLight

    val allInvoices by viewModel.allInvoices.collectAsState()
    val allPayments by viewModel.allPayments.collectAsState()
    val customers by viewModel.customers.collectAsState()
    val custMap = remember(customers) { customers.associateBy { it.id } }

    val paymentMap = remember(allPayments) {
        allPayments.groupBy { it.invoiceId }.mapValues { (_, list) -> list.sumOf { it.jumlah } }
    }

    fun isInvoiceBatal(inv: InvoiceEntity): Boolean {
        return inv.statusPesanan.equals("Dibatalkan", ignoreCase = true) ||
                inv.statusPesanan.equals("Batal", ignoreCase = true)
    }

    fun isInvoiceLunas(inv: InvoiceEntity): Boolean {
        if (isInvoiceBatal(inv)) return false
        val totalPaid = paymentMap[inv.id] ?: 0.0 // DP di form hanya rencana; yang dihitung pembayaran nyata
        val remaining = (inv.totalAkhir - totalPaid).coerceAtLeast(0.0)
        return inv.statusPesanan.equals("Selesai", ignoreCase = true) ||
                inv.statusPesanan.equals("Lunas", ignoreCase = true) ||
                (inv.totalAkhir > 0 && remaining <= 0.0)
    }

    fun getRemainingBalance(inv: InvoiceEntity): Double {
        if (isInvoiceBatal(inv)) return 0.0
        val totalPaid = paymentMap[inv.id] ?: 0.0 // DP di form hanya rencana; yang dihitung pembayaran nyata
        return (inv.totalAkhir - totalPaid).coerceAtLeast(0.0)
    }

    var activeTab by remember { mutableStateOf("BERJALAN") } // "BERJALAN" vs "RIWAYAT"
    var invoiceToDelete by remember { mutableStateOf<InvoiceEntity?>(null) }
    var invoiceToPay by remember { mutableStateOf<InvoiceEntity?>(null) }
    var selectedPhysicalStatus by remember { mutableStateOf("SEMUA") }
    var searchQuery by remember { mutableStateOf("") }

    val activeInvoices = allInvoices.filter { !isInvoiceLunas(it) && !isInvoiceBatal(it) }
    val historyInvoices = allInvoices.filter { isInvoiceLunas(it) || isInvoiceBatal(it) }

    val totalBerjalan = activeInvoices.size
    val totalSelesai = historyInvoices.size
    // Draft belum jadi tagihan: tidak dihitung sebagai piutang/belum lunas
    val belumLunasCount = activeInvoices.count { !isInvoiceLunas(it) && !isInvoiceBatal(it) && it.statusApproval != "Draft" }
    val lunasCount = allInvoices.count { isInvoiceLunas(it) }
    val batalCount = allInvoices.count { isInvoiceBatal(it) }
    val totalPiutang = activeInvoices.filter { it.statusApproval != "Draft" }.sumOf { getRemainingBalance(it) }
    val siapKirimCount = activeInvoices.count { it.statusPesanan.equals("Siap Kirim", ignoreCase = true) }
    val dikirimCount = activeInvoices.count { it.statusPesanan.equals("Dikirim", ignoreCase = true) }
    val diprosesCount = activeInvoices.count { it.statusPesanan.equals("Diproses", ignoreCase = true) }
    val draftCount = activeInvoices.count { it.statusPesanan.equals("Draft", ignoreCase = true) }
    val dpCount = activeInvoices.count { it.statusPesanan.equals("DP", ignoreCase = true) }
    val deadlineHariIniCount = activeInvoices.count {
        val days = Formatters.getDaysUntilDeadline(it.deadlineTanggal)
        days != null && days <= 0
    }
    val deadlineH3Count = activeInvoices.count {
        val days = Formatters.getDaysUntilDeadline(it.deadlineTanggal)
        days != null && days in 1..3
    }

    val currentTabList = if (activeTab == "BERJALAN") activeInvoices else historyInvoices

    val filteredInvoices = currentTabList.filter { inv ->
        val matchPhysical = when (selectedPhysicalStatus) {
            "SEMUA" -> true
            "BELUM_LUNAS" -> !isInvoiceLunas(inv) && !isInvoiceBatal(inv)
            "LUNAS" -> isInvoiceLunas(inv)
            "DIBATALKAN" -> isInvoiceBatal(inv)
            "DEADLINE_TODAY" -> {
                val days = Formatters.getDaysUntilDeadline(inv.deadlineTanggal)
                days != null && days <= 0
            }
            "DEADLINE_H3" -> {
                val days = Formatters.getDaysUntilDeadline(inv.deadlineTanggal)
                days != null && days in 1..3
            }
            else -> inv.statusPesanan.equals(selectedPhysicalStatus, ignoreCase = true)
        }
        val custName = custMap[inv.customerId]?.namaCustomer ?: ""
        val custBisnis = custMap[inv.customerId]?.namaBisnis ?: ""
        val matchSearch = searchQuery.isEmpty() ||
                inv.nomorInvoice.contains(searchQuery, ignoreCase = true) ||
                custName.contains(searchQuery, ignoreCase = true) ||
                custBisnis.contains(searchQuery, ignoreCase = true)
        matchPhysical && matchSearch
    }

    Scaffold(
        topBar = {
            Surface(
                color = cardBg,
                shadowElevation = 0.dp,
                border = androidx.compose.foundation.BorderStroke(1.dp, borderCol),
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
                                modifier = Modifier.size(40.dp)
                            ) {
                                Icon(Icons.Default.ArrowBack, contentDescription = "Kembali ke Beranda", tint = textPrimary)
                            }
                            Spacer(modifier = Modifier.width(6.dp))
                            Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
                                Text(
                                    text = "Invoices & Pesanan",
                                    fontSize = 15.sp,
                                    fontWeight = FontWeight.Bold,
                                    color = textPrimary,
                                    maxLines = 1
                                )
                                Text(
                                    text = "Billing & Dispatch",
                                    fontSize = 11.sp,
                                    color = textSecondary,
                                    maxLines = 1
                                )
                            }
                        }

                        // Tombol Cepat Buka Masterlist BOM (Simetris 36dp)
                        FilledTonalButton(
                            onClick = { navController.navigate(Screen.MasterListBom.route) },
                            shape = RoundedCornerShape(10.dp),
                            colors = ButtonDefaults.filledTonalButtonColors(
                                containerColor = StitchTertiaryContainer,
                                contentColor = StitchTertiaryDark
                            ),
                            contentPadding = PaddingValues(horizontal = 12.dp, vertical = 0.dp),
                            modifier = Modifier.height(36.dp)
                        ) {
                            Icon(Icons.Default.TableView, contentDescription = null, modifier = Modifier.size(15.dp))
                            Spacer(modifier = Modifier.width(6.dp))
                            Text("Masterlist", fontSize = 11.sp, fontWeight = FontWeight.Bold)
                        }
                    }
                }
            }
        },
        floatingActionButton = {
            FloatingActionButton(
                onClick = { navController.navigate(Screen.CreateInvoice.createRoute()) },
                containerColor = ApexRed,
                contentColor = Color.White,
                shape = RoundedCornerShape(16.dp)
            ) {
                Row(
                    modifier = Modifier.padding(horizontal = 14.dp),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Icon(Icons.Default.Add, contentDescription = "Buat Invoice")
                    Spacer(modifier = Modifier.width(6.dp))
                    Text("Buat Invoice Baru", fontWeight = FontWeight.Bold, fontSize = 13.sp)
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
            // 1. SECTION HEADER & SEGMENTED VIEW SWITCHER
            item {
                Column(modifier = Modifier.padding(horizontal = 16.dp, vertical = 12.dp)) {
                    Text(
                        text = "Daftar Invoice & Pesanan",
                        fontSize = 20.sp,
                        fontWeight = FontWeight.Bold,
                        color = textPrimary
                    )
                    Text(
                        text = "Manajemen faktur penjualan & kontrol piutang",
                        fontSize = 12.sp,
                        color = textSecondary
                    )

                    Spacer(modifier = Modifier.height(14.dp))

                    // Segmented Control: "Invoice Berjalan" vs "Riwayat Selesai" (Simetris dengan border 1.dp)
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .clip(RoundedCornerShape(12.dp))
                            .background(subCardBg)
                            .border(1.dp, borderCol, RoundedCornerShape(12.dp))
                            .padding(4.dp),
                        horizontalArrangement = Arrangement.spacedBy(4.dp)
                    ) {
                        // TAB 1: INVOICE BERJALAN
                        Box(
                            modifier = Modifier
                                .weight(1f)
                                .height(36.dp)
                                .clip(RoundedCornerShape(8.dp))
                                .background(if (activeTab == "BERJALAN") cardBg else Color.Transparent)
                                .then(
                                    if (activeTab == "BERJALAN") Modifier.border(1.dp, borderCol, RoundedCornerShape(8.dp))
                                    else Modifier
                                )
                                .clickable { activeTab = "BERJALAN"; selectedPhysicalStatus = "SEMUA" },
                            contentAlignment = Alignment.Center
                        ) {
                            Row(verticalAlignment = Alignment.CenterVertically) {
                                Text(
                                    text = "Invoice Berjalan",
                                    fontSize = 12.sp,
                                    fontWeight = if (activeTab == "BERJALAN") FontWeight.Bold else FontWeight.Medium,
                                    color = if (activeTab == "BERJALAN") ApexRed else textSecondary
                                )
                                Spacer(modifier = Modifier.width(6.dp))
                                Surface(
                                    shape = RoundedCornerShape(10.dp),
                                    color = if (activeTab == "BERJALAN") ApexRedContainer else borderCol.copy(alpha = 0.5f)
                                ) {
                                    Text(
                                        text = "$totalBerjalan",
                                        fontSize = 10.sp,
                                        fontWeight = FontWeight.Bold,
                                        color = if (activeTab == "BERJALAN") ApexRedDark else textSecondary,
                                        modifier = Modifier.padding(horizontal = 6.dp, vertical = 2.dp)
                                    )
                                }
                            }
                        }

                        // TAB 2: RIWAYAT SELESAI
                        Box(
                            modifier = Modifier
                                .weight(1f)
                                .height(36.dp)
                                .clip(RoundedCornerShape(8.dp))
                                .background(if (activeTab == "RIWAYAT") cardBg else Color.Transparent)
                                .then(
                                    if (activeTab == "RIWAYAT") Modifier.border(1.dp, borderCol, RoundedCornerShape(8.dp))
                                    else Modifier
                                )
                                .clickable { activeTab = "RIWAYAT"; selectedPhysicalStatus = "SEMUA" },
                            contentAlignment = Alignment.Center
                        ) {
                            Row(verticalAlignment = Alignment.CenterVertically) {
                                Text(
                                    text = "Riwayat Selesai",
                                    fontSize = 12.sp,
                                    fontWeight = if (activeTab == "RIWAYAT") FontWeight.Bold else FontWeight.Medium,
                                    color = if (activeTab == "RIWAYAT") StitchTertiary else textSecondary
                                )
                                Spacer(modifier = Modifier.width(6.dp))
                                Surface(
                                    shape = RoundedCornerShape(10.dp),
                                    color = if (activeTab == "RIWAYAT") StitchTertiaryContainer else borderCol.copy(alpha = 0.5f)
                                ) {
                                    Text(
                                        text = "$totalSelesai",
                                        fontSize = 10.sp,
                                        fontWeight = FontWeight.Bold,
                                        color = if (activeTab == "RIWAYAT") StitchTertiaryDark else textSecondary,
                                        modifier = Modifier.padding(horizontal = 6.dp, vertical = 2.dp)
                                    )
                                }
                            }
                        }
                    }

                    Spacer(modifier = Modifier.height(14.dp))

                    if (activeTab == "BERJALAN") {
                        // 2. KPI OVERVIEW CARDS (3-COLUMN GRID - SIMETRIS TINGGI SAMA)
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .height(IntrinsicSize.Min),
                            horizontalArrangement = Arrangement.spacedBy(10.dp)
                        ) {
                            // Card 1: Total Belum Lunas (Piutang)
                            Card(
                                modifier = Modifier
                                    .weight(1f)
                                    .fillMaxHeight(),
                                shape = RoundedCornerShape(12.dp),
                                colors = CardDefaults.cardColors(containerColor = cardBg),
                                border = androidx.compose.foundation.BorderStroke(1.dp, borderCol)
                            ) {
                                Column(
                                    modifier = Modifier
                                        .fillMaxSize()
                                        .padding(12.dp),
                                    verticalArrangement = Arrangement.SpaceBetween
                                ) {
                                    Row(
                                        modifier = Modifier.fillMaxWidth(),
                                        horizontalArrangement = Arrangement.SpaceBetween,
                                        verticalAlignment = Alignment.CenterVertically
                                    ) {
                                        Text("BELUM LUNAS", fontSize = 9.sp, fontWeight = FontWeight.Bold, color = AccentAmber)
                                        Icon(Icons.Default.HourglassBottom, contentDescription = null, tint = AccentAmber, modifier = Modifier.size(14.dp))
                                    }
                                    Column(modifier = Modifier.padding(top = 6.dp)) {
                                        Text(
                                            text = "$belumLunasCount",
                                            fontSize = 17.sp,
                                            fontWeight = FontWeight.Bold,
                                            color = AccentAmber,
                                            maxLines = 1
                                        )
                                        Text("Faktur Aktif", fontSize = 10.sp, color = textSecondary, maxLines = 1)
                                    }
                                }
                            }

                            // Card 2: Total Piutang Aktif
                            Card(
                                modifier = Modifier
                                    .weight(1f)
                                    .fillMaxHeight(),
                                shape = RoundedCornerShape(12.dp),
                                colors = CardDefaults.cardColors(containerColor = cardBg),
                                border = androidx.compose.foundation.BorderStroke(1.dp, borderCol)
                            ) {
                                Column(
                                    modifier = Modifier
                                        .fillMaxSize()
                                        .padding(12.dp),
                                    verticalArrangement = Arrangement.SpaceBetween
                                ) {
                                    Row(
                                        modifier = Modifier.fillMaxWidth(),
                                        horizontalArrangement = Arrangement.SpaceBetween,
                                        verticalAlignment = Alignment.CenterVertically
                                    ) {
                                        Text("SISA TAGIHAN", fontSize = 9.sp, fontWeight = FontWeight.Bold, color = ApexRed)
                                        Icon(Icons.Default.AccountBalanceWallet, contentDescription = null, tint = ApexRed, modifier = Modifier.size(14.dp))
                                    }
                                    Column(modifier = Modifier.padding(top = 6.dp)) {
                                        Text(
                                            text = Formatters.formatRupiah(totalPiutang),
                                            fontFamily = JetBrainsMono,
                                            fontSize = 13.sp,
                                            fontWeight = FontWeight.Bold,
                                            color = ApexRed,
                                            maxLines = 1,
                                            overflow = androidx.compose.ui.text.style.TextOverflow.Ellipsis
                                        )
                                        Text("Total Piutang", fontSize = 10.sp, color = textSecondary, maxLines = 1)
                                    }
                                }
                            }

                            // Card 3: Siap Kirim
                            Card(
                                modifier = Modifier
                                    .weight(1f)
                                    .fillMaxHeight(),
                                shape = RoundedCornerShape(12.dp),
                                colors = CardDefaults.cardColors(containerColor = cardBg),
                                border = androidx.compose.foundation.BorderStroke(1.dp, borderCol)
                            ) {
                                Column(
                                    modifier = Modifier
                                        .fillMaxSize()
                                        .padding(12.dp),
                                    verticalArrangement = Arrangement.SpaceBetween
                                ) {
                                    Row(
                                        modifier = Modifier.fillMaxWidth(),
                                        horizontalArrangement = Arrangement.SpaceBetween,
                                        verticalAlignment = Alignment.CenterVertically
                                    ) {
                                        Text("SIAP KIRIM", fontSize = 9.sp, fontWeight = FontWeight.Bold, color = AccentInfo)
                                        Icon(Icons.Default.LocalShipping, contentDescription = null, tint = AccentInfo, modifier = Modifier.size(14.dp))
                                    }
                                    Column(modifier = Modifier.padding(top = 6.dp)) {
                                        Text(
                                            text = "$siapKirimCount",
                                            fontSize = 17.sp,
                                            fontWeight = FontWeight.Bold,
                                            color = AccentInfo,
                                            maxLines = 1
                                        )
                                        Text("Surat Jalan", fontSize = 10.sp, color = textSecondary, maxLines = 1)
                                    }
                                }
                            }
                        }
                    } else {
                        // Riwayat Banner Card
                        Card(
                            modifier = Modifier.fillMaxWidth(),
                            shape = RoundedCornerShape(12.dp),
                            colors = CardDefaults.cardColors(containerColor = cardBg),
                            border = androidx.compose.foundation.BorderStroke(1.dp, borderCol)
                        ) {
                            Row(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .padding(12.dp),
                                verticalAlignment = Alignment.CenterVertically
                            ) {
                                Box(
                                    modifier = Modifier
                                        .size(40.dp)
                                        .clip(RoundedCornerShape(8.dp))
                                        .background(Color(0xFFD1FAE5)),
                                    contentAlignment = Alignment.Center
                                ) {
                                    Icon(
                                        Icons.Default.CheckCircle,
                                        contentDescription = null,
                                        tint = Color(0xFF059669),
                                        modifier = Modifier.size(24.dp)
                                    )
                                }
                                Spacer(modifier = Modifier.width(12.dp))
                                Column {
                                    Text(
                                        text = "Arsip Invoice Selesai ($totalSelesai)",
                                        fontSize = 14.sp,
                                        fontWeight = FontWeight.Bold,
                                        color = textPrimary
                                    )
                                    Text(
                                        text = "Faktur yang telah lunas dan tuntas terpisah di sini. Anda dapat menghapus data yang sudah selesai.",
                                        fontSize = 11.sp,
                                        color = textSecondary
                                    )
                                }
                            }
                        }
                    }

                    Spacer(modifier = Modifier.height(14.dp))

                    // Search Bar
                    OutlinedTextField(
                        value = searchQuery,
                        onValueChange = { searchQuery = it },
                        placeholder = { Text("Cari no invoice, customer, toko...", fontSize = 12.sp, color = textTertiary) },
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

                    if (activeTab == "BERJALAN") {
                        Spacer(modifier = Modifier.height(10.dp))

                        // 3. FILTER CHIPS (BERJALAN)
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .horizontalScroll(rememberScrollState()),
                            horizontalArrangement = Arrangement.spacedBy(6.dp)
                        ) {
                            listOf(
                                Pair("SEMUA", "Semua ($totalBerjalan)"),
                                Pair("DEADLINE_TODAY", "🚨 Hari Ini ($deadlineHariIniCount)"),
                                Pair("DEADLINE_H3", "⏳ H-3 Mendesak ($deadlineH3Count)"),
                                Pair("BELUM_LUNAS", "Belum Lunas ($belumLunasCount)"),
                                Pair("Draft", "Draft ($draftCount)"),
                                Pair("DP", "DP ($dpCount)"),
                                Pair("Diproses", "Diproses ($diprosesCount)"),
                                Pair("Siap Kirim", "Siap Kirim ($siapKirimCount)"),
                                Pair("Dikirim", "Dikirim ($dikirimCount)")
                            ).forEach { (statusKey, label) ->
                                val isSelected = selectedPhysicalStatus == statusKey
                                val dotColor = when (statusKey) {
                                    "DEADLINE_TODAY" -> ApexRed
                                    "DEADLINE_H3" -> Color(0xFFD97706)
                                    "BELUM_LUNAS" -> Color(0xFFD97706)
                                    "Draft" -> Color(0xFF64748B)
                                    "DP" -> Color(0xFF7C3AED)
                                    "Diproses" -> Color(0xFFF59E0B)
                                    "Siap Kirim" -> Color(0xFF0D9488)
                                    "Dikirim" -> Color(0xFF0284C7)
                                    else -> textSecondary
                                }
                                Surface(
                                    shape = RoundedCornerShape(20.dp),
                                    color = if (isSelected) ApexRed else cardBg,
                                    border = androidx.compose.foundation.BorderStroke(1.dp, if (isSelected) ApexRed else borderCol),
                                    modifier = Modifier.clickable { selectedPhysicalStatus = statusKey }
                                ) {
                                    Row(
                                        modifier = Modifier.padding(horizontal = 12.dp, vertical = 6.dp),
                                        verticalAlignment = Alignment.CenterVertically
                                    ) {
                                        if (statusKey != "SEMUA") {
                                            Box(
                                                modifier = Modifier
                                                    .size(6.dp)
                                                    .clip(CircleShape)
                                                    .background(if (isSelected) Color.White else dotColor)
                                            )
                                            Spacer(modifier = Modifier.width(6.dp))
                                        }
                                        Text(
                                            text = label,
                                            fontSize = 11.sp,
                                            fontWeight = if (isSelected) FontWeight.Bold else FontWeight.Medium,
                                            color = if (isSelected) Color.White else textPrimary
                                        )
                                    }
                                }
                            }
                        }
                    } else {
                        Spacer(modifier = Modifier.height(10.dp))

                        // 3. FILTER CHIPS (RIWAYAT SELESAI & DIBATALKAN)
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .horizontalScroll(rememberScrollState()),
                            horizontalArrangement = Arrangement.spacedBy(6.dp)
                        ) {
                            listOf(
                                Pair("SEMUA", "Semua ($totalSelesai)"),
                                Pair("LUNAS", "Lunas ($lunasCount)"),
                                Pair("DIBATALKAN", "Dibatalkan ($batalCount)")
                            ).forEach { (statusKey, label) ->
                                val isSelected = selectedPhysicalStatus == statusKey
                                val dotColor = when (statusKey) {
                                    "LUNAS" -> Color(0xFF059669)
                                    "DIBATALKAN" -> ApexRed
                                    else -> textSecondary
                                }
                                Surface(
                                    shape = RoundedCornerShape(20.dp),
                                    color = if (isSelected) ApexRed else cardBg,
                                    border = androidx.compose.foundation.BorderStroke(1.dp, if (isSelected) ApexRed else borderCol),
                                    modifier = Modifier.clickable { selectedPhysicalStatus = statusKey }
                                ) {
                                    Row(
                                        modifier = Modifier.padding(horizontal = 12.dp, vertical = 6.dp),
                                        verticalAlignment = Alignment.CenterVertically
                                    ) {
                                        if (statusKey != "SEMUA") {
                                            Box(
                                                modifier = Modifier
                                                    .size(6.dp)
                                                    .clip(CircleShape)
                                                    .background(if (isSelected) Color.White else dotColor)
                                            )
                                            Spacer(modifier = Modifier.width(6.dp))
                                        }
                                        Text(
                                            text = label,
                                            fontSize = 11.sp,
                                            fontWeight = if (isSelected) FontWeight.Bold else FontWeight.Medium,
                                            color = if (isSelected) Color.White else textPrimary
                                        )
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // 4. INVOICE FEED LIST
            if (filteredInvoices.isEmpty()) {
                item {
                    Box(
                        modifier = Modifier
                            .fillMaxWidth()
                            .padding(top = 40.dp),
                        contentAlignment = Alignment.Center
                    ) {
                        Column(horizontalAlignment = Alignment.CenterHorizontally) {
                            Icon(Icons.Default.ReceiptLong, contentDescription = null, tint = textTertiary, modifier = Modifier.size(56.dp))
                            Spacer(modifier = Modifier.height(12.dp))
                            Text(
                                text = if (activeTab == "BERJALAN") "Tidak ada invoice berjalan" else "Tidak ada riwayat invoice selesai",
                                color = textSecondary,
                                fontWeight = FontWeight.Medium,
                                fontSize = 14.sp
                            )
                            Spacer(modifier = Modifier.height(4.dp))
                            Text(
                                text = if (activeTab == "BERJALAN") "Klik '+ Buat Invoice Baru' untuk mencatat pesanan baru" else "Invoice yang berstatus selesai atau dibatalkan akan otomatis terarsip di sini",
                                color = textTertiary,
                                fontSize = 11.sp
                            )
                        }
                    }
                }
            } else {
                items(filteredInvoices, key = { it.id }) { inv ->
                    val customer = custMap[inv.customerId]
                    val isLunas = isInvoiceLunas(inv)
                    val isBatal = isInvoiceBatal(inv)
                    val remaining = getRemainingBalance(inv)
                    val canDelete = isLunas || isBatal

                    StitchInvoiceCard(
                        invoice = inv,
                        customerName = customer?.namaCustomer ?: "Customer Umum",
                        customerBusiness = customer?.namaBisnis ?: "-",
                        isLunas = isLunas,
                        isBatal = isBatal,
                        remainingBalance = remaining,
                        cardBg = cardBg,
                        subCardBg = subCardBg,
                        borderCol = borderCol,
                        textPrimary = textPrimary,
                        textSecondary = textSecondary,
                        textTertiary = textTertiary,
                        onClick = {
                            navController.navigate(Screen.OrderDetail.createRoute(inv.id))
                        },
                        onPrintPdf = {
                            navController.navigate(Screen.OrderDetail.createRoute(inv.id))
                        },
                        onReorder = if (isLunas) {
                            { navController.navigate(Screen.CreateInvoice.createRoute(reorderFrom = inv.id)) }
                        } else null,
                        onPay = if (!isLunas && !isBatal) {
                            { invoiceToPay = inv }
                        } else null,
                        onDelete = if (canDelete) {
                            { invoiceToDelete = inv }
                        } else null
                    )
                }
            }
        }

        // Dialog Konfirmasi Hapus Invoice Selesai / Dibatalkan
        if (invoiceToDelete != null) {
            val inv = invoiceToDelete!!
            val isBatal = isInvoiceBatal(inv)
            AlertDialog(
                onDismissRequest = { invoiceToDelete = null },
                icon = {
                    Icon(
                        Icons.Default.DeleteForever,
                        contentDescription = null,
                        tint = ApexRed,
                        modifier = Modifier.size(32.dp)
                    )
                },
                title = {
                    Text(
                        if (isBatal) "Hapus Invoice Dibatalkan?" else "Hapus Invoice Selesai?",
                        fontWeight = FontWeight.Bold,
                        fontSize = 16.sp
                    )
                },
                text = {
                    Text(
                        if (isBatal)
                            "Apakah Anda yakin ingin menghapus faktur ${inv.nomorInvoice} yang telah dibatalkan ini secara permanen?"
                        else
                            "Apakah Anda yakin ingin menghapus faktur ${inv.nomorInvoice}?\n\nSemua data rincian item barang dan histori pembayaran terkait akan dihapus secara permanen.",
                        fontSize = 13.sp,
                        color = textSecondary
                    )
                },
                confirmButton = {
                    Button(
                        onClick = {
                            val id = inv.id
                            invoiceToDelete = null
                            viewModel.deleteCompletedInvoice(id) {}
                        },
                        colors = ButtonDefaults.buttonColors(containerColor = ApexRed)
                    ) {
                        Text("Hapus Permanen", color = Color.White, fontWeight = FontWeight.Bold)
                    }
                },
                dismissButton = {
                    OutlinedButton(onClick = { invoiceToDelete = null }) {
                        Text("Batal")
                    }
                }
            )
        }

        // Dialog Pelunasan Invoice (Wajib Upload Bukti Transfer)
        if (invoiceToPay != null) {
            val inv = invoiceToPay!!
            val remaining = getRemainingBalance(inv)
            PaymentRecordDialog(
                remainingAmount = remaining,
                cardBg = cardBg,
                textPrimary = textPrimary,
                textSecondary = textSecondary,
                borderCol = borderCol,
                onDismiss = { invoiceToPay = null },
                onSave = { amount, date, method, note, proofPath ->
                    // aturan bukti (transfer wajib, tunai tidak) dicek di dialog & repo
                    viewModel.recordPayment(
                        invoiceId = inv.id,
                        amount = amount,
                        tanggal = date,
                        metode = method,
                        catatan = note ?: "Pelunasan",
                        buktiPath = proofPath,
                        onSuccess = {
                            invoiceToPay = null
                            if (amount >= remaining) {
                                viewModel.updateOrderStatus(inv.id, "Lunas")
                                Toast.makeText(context, "Pelunasan berhasil dicatat. Status invoice diubah ke Lunas.", Toast.LENGTH_SHORT).show()
                            } else {
                                Toast.makeText(context, "Pembayaran berhasil dicatat.", Toast.LENGTH_SHORT).show()
                            }
                        }
                    )
                }
            )
        }
    }
}

@Composable
fun StitchInvoiceCard(
    invoice: InvoiceEntity,
    customerName: String,
    customerBusiness: String,
    isLunas: Boolean = false,
    isBatal: Boolean = false,
    remainingBalance: Double = 0.0,
    cardBg: Color,
    subCardBg: Color,
    borderCol: Color,
    textPrimary: Color,
    textSecondary: Color,
    textTertiary: Color,
    onClick: () -> Unit,
    onPrintPdf: () -> Unit,
    onReorder: (() -> Unit)? = null,
    onPay: (() -> Unit)? = null,
    onDelete: (() -> Unit)? = null
) {
    val isDark = MaterialTheme.colorScheme.background.red < 0.5f

    val stripeColor = when {
        isBatal -> Color(0xFF94A3B8)
        isLunas -> Color(0xFF059669)
        invoice.statusPesanan.equals("draft", ignoreCase = true) -> Color(0xFF64748B)
        invoice.statusPesanan.equals("dp", ignoreCase = true) -> Color(0xFF7C3AED)
        invoice.statusPesanan.equals("diproses", ignoreCase = true) -> Color(0xFFF59E0B) // Amber
        invoice.statusPesanan.equals("siap kirim", ignoreCase = true) -> Color(0xFF0D9488) // Teal
        invoice.statusPesanan.equals("dikirim", ignoreCase = true) -> Color(0xFF0284C7)  // Sky
        else -> ApexRed
    }

    val statusBadgeBg = when {
        isBatal -> Color(0xFFF1F5F9)
        invoice.statusPesanan.equals("draft", ignoreCase = true) -> Color(0xFFE2E8F0)
        invoice.statusPesanan.equals("dp", ignoreCase = true) -> Color(0xFFEDE9FE)
        invoice.statusPesanan.equals("diproses", ignoreCase = true) -> Color(0xFFFEF3C7)
        invoice.statusPesanan.equals("siap kirim", ignoreCase = true) -> Color(0xFFCCFBF1)
        invoice.statusPesanan.equals("dikirim", ignoreCase = true) -> Color(0xFFE0F2FE)
        isLunas -> Color(0xFFDCFCE7)
        else -> Color(0xFFFEE2E2)
    }

    val statusBadgeText = when {
        isBatal -> Color(0xFF64748B)
        invoice.statusPesanan.equals("draft", ignoreCase = true) -> Color(0xFF475569)
        invoice.statusPesanan.equals("dp", ignoreCase = true) -> Color(0xFF6D28D9)
        invoice.statusPesanan.equals("diproses", ignoreCase = true) -> Color(0xFF92400E)
        invoice.statusPesanan.equals("siap kirim", ignoreCase = true) -> Color(0xFF0F766E)
        invoice.statusPesanan.equals("dikirim", ignoreCase = true) -> Color(0xFF075985)
        isLunas -> Color(0xFF15803D)
        else -> Color(0xFFDC2626)
    }

    Card(
        modifier = Modifier
            .fillMaxWidth()
            .padding(horizontal = 16.dp, vertical = 6.dp)
            .clickable { onClick() },
        shape = RoundedCornerShape(StitchRadius.card),
        colors = CardDefaults.cardColors(containerColor = cardBg),
        border = androidx.compose.foundation.BorderStroke(1.dp, borderCol),
        elevation = CardDefaults.cardElevation(defaultElevation = StitchElevation.level0)
    ) {
        Box(modifier = Modifier.fillMaxWidth()) {
            // Left-edge vertical color stripe (4dp width)
            Box(
                modifier = Modifier
                    .width(4.dp)
                    .fillMaxHeight()
                    .align(Alignment.CenterStart)
                    .background(stripeColor)
            )

            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(start = 16.dp, end = 14.dp, top = 14.dp, bottom = 14.dp)
            ) {
                // Baris 1: No Invoice & Tanggal
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.SpaceBetween,
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Text(
                        text = invoice.nomorInvoice,
                        fontFamily = FontFamily.Monospace,
                        fontSize = 12.sp,
                        fontWeight = FontWeight.Bold,
                        color = if (isBatal) textSecondary else ApexRed,
                        maxLines = 1,
                        overflow = androidx.compose.ui.text.style.TextOverflow.Ellipsis,
                        modifier = Modifier.weight(1f, fill = false)
                    )
                    Spacer(modifier = Modifier.width(8.dp))
                    Text(
                        text = Formatters.formatDateShortIndo(invoice.tanggal),
                        fontSize = 11.sp,
                        fontWeight = FontWeight.Medium,
                        color = textTertiary,
                        maxLines = 1,
                        softWrap = false
                    )
                }

                Spacer(modifier = Modifier.height(8.dp))

                // Baris 2: Status Badges (Pembayaran + Alur - Tinggi Seragam 24.dp)
                Row(
                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    if (isBatal) {
                        Surface(
                            shape = RoundedCornerShape(6.dp),
                            color = Color(0xFFF1F5F9),
                            border = androidx.compose.foundation.BorderStroke(1.dp, Color(0xFFCBD5E1)),
                            modifier = Modifier.height(24.dp)
                        ) {
                            Row(
                                modifier = Modifier.padding(horizontal = 8.dp),
                                verticalAlignment = Alignment.CenterVertically
                            ) {
                                Icon(
                                    imageVector = Icons.Default.Cancel,
                                    contentDescription = null,
                                    tint = Color(0xFF64748B),
                                    modifier = Modifier.size(11.dp)
                                )
                                Spacer(modifier = Modifier.width(4.dp))
                                Text(
                                    text = "DIBATALKAN",
                                    fontSize = 9.sp,
                                    fontWeight = FontWeight.Bold,
                                    color = Color(0xFF64748B),
                                    maxLines = 1,
                                    softWrap = false
                                )
                            }
                        }
                    } else {
                        // Badge Pembayaran: LUNAS vs BELUM LUNAS
                        Surface(
                            shape = RoundedCornerShape(6.dp),
                            color = if (isLunas) Color(0xFFDCFCE7) else Color(0xFFFEE2E2),
                            border = androidx.compose.foundation.BorderStroke(1.dp, if (isLunas) Color(0xFFA7F3D0) else Color(0xFFFECACA)),
                            modifier = Modifier.height(24.dp)
                        ) {
                            Row(
                                modifier = Modifier.padding(horizontal = 8.dp),
                                verticalAlignment = Alignment.CenterVertically
                            ) {
                                Icon(
                                    imageVector = if (isLunas) Icons.Default.CheckCircle else Icons.Default.HourglassBottom,
                                    contentDescription = null,
                                    tint = if (isLunas) Color(0xFF15803D) else Color(0xFFDC2626),
                                    modifier = Modifier.size(11.dp)
                                )
                                Spacer(modifier = Modifier.width(4.dp))
                                Text(
                                    text = if (isLunas) "LUNAS" else "BELUM LUNAS",
                                    fontSize = 9.sp,
                                    fontWeight = FontWeight.Bold,
                                    color = if (isLunas) Color(0xFF15803D) else Color(0xFFDC2626),
                                    maxLines = 1,
                                    softWrap = false
                                )
                            }
                        }

                        // Status Badge Pill (Alur Pesanan - Tinggi Seragam 24.dp)
                        Surface(
                            shape = RoundedCornerShape(6.dp),
                            color = statusBadgeBg,
                            border = androidx.compose.foundation.BorderStroke(1.dp, statusBadgeText.copy(alpha = 0.2f)),
                            modifier = Modifier.height(24.dp)
                        ) {
                            val menungguDp = invoice.statusApproval == "Disetujui" && !isLunas && !isBatal &&
                                invoice.statusPesanan.equals("Diproses", ignoreCase = true) &&
                                invoice.totalAkhir > 0 && remainingBalance >= invoice.totalAkhir - 0.5
                            Box(
                                modifier = Modifier.padding(horizontal = 8.dp),
                                contentAlignment = Alignment.Center
                            ) {
                                Text(
                                    text = if (menungguDp) "MENUNGGU DP" else invoice.statusPesanan.uppercase(),
                                    fontSize = 9.sp,
                                    fontWeight = FontWeight.Bold,
                                    color = statusBadgeText,
                                    maxLines = 1,
                                    softWrap = false
                                )
                            }
                        }
                    }
                }

                Spacer(modifier = Modifier.height(10.dp))

                // Customer Name & Business
                Text(
                    text = customerName,
                    fontSize = 14.sp,
                    fontWeight = FontWeight.Bold,
                    color = textPrimary
                )
                if (customerBusiness != "-" && customerBusiness.isNotEmpty()) {
                    Spacer(modifier = Modifier.height(2.dp))
                    Text(
                        text = customerBusiness,
                        fontSize = 11.sp,
                        color = textSecondary
                    )
                }

                Spacer(modifier = Modifier.height(10.dp))

                // Financial Breakdown Bar (Nested Slate 50 surface + crisp 1.dp border)
                Surface(
                    shape = RoundedCornerShape(10.dp),
                    color = subCardBg,
                    border = androidx.compose.foundation.BorderStroke(1.dp, borderCol),
                    modifier = Modifier.fillMaxWidth()
                ) {
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .padding(horizontal = 12.dp, vertical = 10.dp),
                        horizontalArrangement = Arrangement.SpaceBetween,
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Column {
                            Text("TOTAL TAGIHAN", fontSize = 9.sp, fontWeight = FontWeight.Bold, color = textTertiary)
                            Spacer(modifier = Modifier.height(2.dp))
                            Text(
                                text = Formatters.formatRupiah(invoice.totalAkhir),
                                fontFamily = JetBrainsMono,
                                fontSize = 15.sp,
                                fontWeight = FontWeight.Bold,
                                color = if (isBatal) textSecondary else textPrimary
                            )
                        }

                        if (isBatal) {
                            Surface(
                                shape = RoundedCornerShape(6.dp),
                                color = Color(0xFFF1F5F9),
                                border = androidx.compose.foundation.BorderStroke(1.dp, borderCol)
                            ) {
                                Text(
                                    text = "PESANAN BATAL",
                                    fontSize = 10.sp,
                                    fontWeight = FontWeight.Bold,
                                    color = Color(0xFF64748B),
                                    modifier = Modifier.padding(horizontal = 8.dp, vertical = 4.dp)
                                )
                            }
                        } else if (!isLunas && remainingBalance > 0) {
                            Column(horizontalAlignment = Alignment.End) {
                                Text("SISA BELUM DIBAYAR", fontSize = 9.sp, fontWeight = FontWeight.Bold, color = ApexRed)
                                Spacer(modifier = Modifier.height(2.dp))
                                Text(
                                    text = Formatters.formatRupiah(remainingBalance),
                                    fontFamily = JetBrainsMono,
                                    fontSize = 14.sp,
                                    fontWeight = FontWeight.Bold,
                                    color = ApexRed
                                )
                            }
                        } else {
                            Surface(
                                shape = RoundedCornerShape(6.dp),
                                color = Color(0xFFDCFCE7),
                                border = androidx.compose.foundation.BorderStroke(1.dp, Color(0xFFA7F3D0))
                            ) {
                                Text(
                                    text = "LUNAS",
                                    fontSize = 10.sp,
                                    fontWeight = FontWeight.Bold,
                                    color = Color(0xFF15803D),
                                    modifier = Modifier.padding(horizontal = 8.dp, vertical = 4.dp)
                                )
                            }
                        }
                    }
                }

                Spacer(modifier = Modifier.height(10.dp))

                // Action Buttons Row (Simetris, Proporsional & Rapi)
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.SpaceBetween,
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    // Sisi Kiri: Status & Aksi Pembayaran / Hapus
                    Row(
                        horizontalArrangement = Arrangement.spacedBy(8.dp),
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        // Tombol Lunaskan (jika belum lunas dan bukan batal)
                        if (!isLunas && !isBatal && onPay != null) {
                            Surface(
                                shape = RoundedCornerShape(8.dp),
                                color = ApexRed,
                                modifier = Modifier
                                    .height(36.dp)
                                    .clickable { onPay() }
                            ) {
                                Row(
                                    modifier = Modifier.padding(horizontal = 12.dp),
                                    verticalAlignment = Alignment.CenterVertically
                                ) {
                                    Icon(
                                        Icons.Default.UploadFile,
                                        contentDescription = null,
                                        tint = Color.White,
                                        modifier = Modifier.size(15.dp)
                                    )
                                    Spacer(modifier = Modifier.width(5.dp))
                                    Text(
                                        text = "Lunaskan",
                                        fontSize = 11.sp,
                                        fontWeight = FontWeight.Bold,
                                        color = Color.White,
                                        maxLines = 1,
                                        softWrap = false
                                    )
                                }
                            }
                        }

                        // Tombol Hapus (jika dibatalkan atau selesai/lunas)
                        if (onDelete != null) {
                            Surface(
                                shape = RoundedCornerShape(8.dp),
                                color = Color(0xFFFEE2E2),
                                border = androidx.compose.foundation.BorderStroke(1.dp, Color(0xFFFECACA)),
                                modifier = Modifier
                                    .height(36.dp)
                                    .clickable { onDelete() }
                            ) {
                                Row(
                                    modifier = Modifier.padding(horizontal = 10.dp),
                                    verticalAlignment = Alignment.CenterVertically
                                ) {
                                    Icon(
                                        Icons.Default.DeleteOutline,
                                        contentDescription = "Hapus",
                                        tint = ApexRedDark,
                                        modifier = Modifier.size(15.dp)
                                    )
                                    Spacer(modifier = Modifier.width(4.dp))
                                    Text(
                                        text = if (isBatal) "Hapus Batal" else "Hapus",
                                        fontSize = 11.sp,
                                        fontWeight = FontWeight.Bold,
                                        color = ApexRedDark,
                                        maxLines = 1,
                                        softWrap = false
                                    )
                                }
                            }
                        }
                    }

                    // Sisi Kanan: Tombol Pesan Ulang & Detail Faktur (Sejajar Simetris & Proporsional)
                    Row(
                        horizontalArrangement = Arrangement.spacedBy(8.dp),
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        // Tombol Re-Order / Pesan Ulang
                        if (onReorder != null) {
                            Surface(
                                shape = RoundedCornerShape(8.dp),
                                color = if (isDark) CardDarkElevated else Color(0xFFEFF6FF),
                                border = androidx.compose.foundation.BorderStroke(1.dp, if (isDark) borderCol else Color(0xFFBFDBFE)),
                                modifier = Modifier
                                    .height(36.dp)
                                    .clickable { onReorder() }
                            ) {
                                Row(
                                    modifier = Modifier.padding(horizontal = 12.dp),
                                    verticalAlignment = Alignment.CenterVertically
                                ) {
                                    Icon(
                                        Icons.Default.Autorenew,
                                        contentDescription = "Pesan Ulang",
                                        tint = Color(0xFF1D4ED8),
                                        modifier = Modifier.size(15.dp)
                                    )
                                    Spacer(modifier = Modifier.width(5.dp))
                                    Text(
                                        text = "Pesan Ulang",
                                        fontSize = 11.sp,
                                        fontWeight = FontWeight.Bold,
                                        color = Color(0xFF1D4ED8),
                                        maxLines = 1,
                                        softWrap = false
                                    )
                                }
                            }
                        }

                        // Tombol Detail Faktur
                        Surface(
                            shape = RoundedCornerShape(8.dp),
                            color = cardBg,
                            border = androidx.compose.foundation.BorderStroke(1.dp, borderCol),
                            modifier = Modifier
                                .height(36.dp)
                                .clickable { onClick() }
                        ) {
                            Row(
                                modifier = Modifier.padding(horizontal = 12.dp),
                                verticalAlignment = Alignment.CenterVertically
                            ) {
                                Text(
                                    text = "Detail Faktur",
                                    fontSize = 11.sp,
                                    fontWeight = FontWeight.Bold,
                                    color = textPrimary,
                                    maxLines = 1,
                                    softWrap = false
                                )
                                Spacer(modifier = Modifier.width(3.dp))
                                Icon(
                                    Icons.Default.ChevronRight,
                                    contentDescription = null,
                                    tint = textSecondary,
                                    modifier = Modifier.size(15.dp)
                                )
                            }
                        }
                    }
                }
            }
        }
    }
}
