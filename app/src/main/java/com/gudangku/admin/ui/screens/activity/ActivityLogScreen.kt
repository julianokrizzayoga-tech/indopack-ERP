package com.gudangku.admin.ui.screens.activity

import androidx.compose.foundation.background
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
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.navigation.NavController
import com.gudangku.admin.GudangKuApp
import com.gudangku.admin.data.local.entities.ActivityLogEntity
import com.gudangku.admin.ui.components.IndopackTopBar
import com.gudangku.admin.ui.theme.*
import java.util.Calendar

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun ActivityLogScreen(navController: NavController) {
    val context = LocalContext.current
    val repository = (context.applicationContext as GudangKuApp).repository
    val logs by repository.getActivityLogsFlow().collectAsState(initial = emptyList())

    val isDark = MaterialTheme.colorScheme.background.red < 0.5f
    val bgCol = if (isDark) BgDark else StitchNeutralBg
    val cardBg = if (isDark) CardDark else Color.White
    val borderCol = if (isDark) BorderDark else BorderLight
    val textPriCol = if (isDark) TextPrimary else TextPrimaryLight
    val textSecCol = if (isDark) TextSecondary else TextSecondaryLight
    val textTerCol = if (isDark) TextTertiary else TextSecondaryLight

    var searchQuery by remember { mutableStateOf("") }
    var selectedPeriod by remember { mutableStateOf("Semua") }
    var selectedModule by remember { mutableStateOf("Semua") }

    val startOfDay = remember {
        val cal = Calendar.getInstance()
        cal.set(Calendar.HOUR_OF_DAY, 0)
        cal.set(Calendar.MINUTE, 0)
        cal.set(Calendar.SECOND, 0)
        cal.set(Calendar.MILLISECOND, 0)
        cal.timeInMillis
    }
    val sevenDaysAgo = remember { System.currentTimeMillis() - (7L * 24 * 60 * 60 * 1000) }
    val startOfMonth = remember {
        val cal = Calendar.getInstance()
        cal.set(Calendar.DAY_OF_MONTH, 1)
        cal.set(Calendar.HOUR_OF_DAY, 0)
        cal.set(Calendar.MINUTE, 0)
        cal.set(Calendar.SECOND, 0)
        cal.set(Calendar.MILLISECOND, 0)
        cal.timeInMillis
    }

    val filteredLogs = remember(logs, selectedPeriod, selectedModule, searchQuery) {
        logs.filter { log ->
            val matchPeriod = when (selectedPeriod) {
                "Hari Ini" -> log.timestamp >= startOfDay
                "7 Hari" -> log.timestamp >= sevenDaysAgo
                "Bulan Ini" -> log.timestamp >= startOfMonth
                else -> true
            }

            val matchModule = when (selectedModule) {
                "Invoice" -> log.tipe.equals("INVOICE", ignoreCase = true) || log.tipe.equals("APPROVAL", ignoreCase = true)
                "Produksi" -> log.tipe.equals("PRODUCTION", ignoreCase = true)
                "Stok" -> log.tipe.equals("RESTOCK", ignoreCase = true) || log.tipe.equals("STOCK", ignoreCase = true) || log.tipe.equals("OPNAME", ignoreCase = true) || log.tipe.equals("PRODUCT", ignoreCase = true)
                "Keuangan" -> log.tipe.equals("PAYMENT", ignoreCase = true) || log.tipe.equals("EXPENSE", ignoreCase = true) || log.tipe.equals("CASHFLOW", ignoreCase = true) || log.tipe.equals("REKONSILIASI", ignoreCase = true)
                "Surat Jalan" -> log.tipe.equals("DELIVERY", ignoreCase = true) || log.tipe.equals("SURAT_JALAN", ignoreCase = true)
                else -> true
            }

            val matchSearch = if (searchQuery.isBlank()) true else {
                log.judul.contains(searchQuery, ignoreCase = true) ||
                log.deskripsi.contains(searchQuery, ignoreCase = true) ||
                (log.referensiId?.contains(searchQuery, ignoreCase = true) == true)
            }

            matchPeriod && matchModule && matchSearch
        }
    }

    Scaffold(
        topBar = {
            IndopackTopBar(
                title = "Riwayat Aktivitas Gudang",
                subtitle = "Audit Trail Kronologis Sistem",
                onBackClick = { navController.popBackStack() }
            )
        },
        containerColor = bgCol
    ) { padding ->
        Column(
            modifier = Modifier
                .fillMaxSize()
                .padding(padding)
        ) {
            // Filter & Search Controls
            Surface(
                color = cardBg,
                border = androidx.compose.foundation.BorderStroke(1.dp, borderCol),
                modifier = Modifier.fillMaxWidth()
            ) {
                Column(
                    modifier = Modifier.padding(horizontal = 16.dp, vertical = 12.dp),
                    verticalArrangement = Arrangement.spacedBy(10.dp)
                ) {
                    // Search Bar
                    OutlinedTextField(
                        value = searchQuery,
                        onValueChange = { searchQuery = it },
                        modifier = Modifier.fillMaxWidth(),
                        placeholder = { Text("Cari aktivitas, no referensi, transaksi...", fontSize = 12.sp, color = textTerCol) },
                        leadingIcon = { Icon(Icons.Default.Search, contentDescription = null, tint = textSecCol, modifier = Modifier.size(18.dp)) },
                        trailingIcon = {
                            if (searchQuery.isNotEmpty()) {
                                IconButton(onClick = { searchQuery = "" }) {
                                    Icon(Icons.Default.Close, contentDescription = "Clear", tint = textSecCol, modifier = Modifier.size(16.dp))
                                }
                            }
                        },
                        shape = RoundedCornerShape(10.dp),
                        colors = OutlinedTextFieldDefaults.colors(
                            focusedBorderColor = ApexRed,
                            unfocusedBorderColor = borderCol,
                            focusedContainerColor = if (isDark) CardDarkElevated else SurfaceContainerLow,
                            unfocusedContainerColor = if (isDark) CardDarkElevated else SurfaceContainerLow
                        ),
                        singleLine = true
                    )

                    // Periode Chips
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .horizontalScroll(rememberScrollState()),
                        horizontalArrangement = Arrangement.spacedBy(6.dp),
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Text(
                            text = "Periode:",
                            fontSize = 11.sp,
                            fontWeight = FontWeight.Bold,
                            color = textSecCol,
                            modifier = Modifier.padding(end = 4.dp)
                        )
                        listOf("Semua", "Hari Ini", "7 Hari", "Bulan Ini").forEach { p ->
                            val isSel = selectedPeriod == p
                            Surface(
                                shape = RoundedCornerShape(16.dp),
                                color = if (isSel) ApexRed else if (isDark) CardDarkElevated else SurfaceContainerLow,
                                border = androidx.compose.foundation.BorderStroke(1.dp, if (isSel) ApexRed else borderCol),
                                modifier = Modifier.clickable { selectedPeriod = p }
                            ) {
                                Text(
                                    text = p,
                                    fontSize = 11.sp,
                                    fontWeight = if (isSel) FontWeight.Bold else FontWeight.Normal,
                                    color = if (isSel) Color.White else textPriCol,
                                    modifier = Modifier.padding(horizontal = 10.dp, vertical = 4.dp)
                                )
                            }
                        }
                    }

                    // Modul Chips
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .horizontalScroll(rememberScrollState()),
                        horizontalArrangement = Arrangement.spacedBy(6.dp),
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Text(
                            text = "Kategori:",
                            fontSize = 11.sp,
                            fontWeight = FontWeight.Bold,
                            color = textSecCol,
                            modifier = Modifier.padding(end = 4.dp)
                        )
                        listOf("Semua", "Invoice", "Produksi", "Stok", "Keuangan", "Surat Jalan").forEach { m ->
                            val isSel = selectedModule == m
                            Surface(
                                shape = RoundedCornerShape(16.dp),
                                color = if (isSel) StitchTertiary else if (isDark) CardDarkElevated else SurfaceContainerLow,
                                border = androidx.compose.foundation.BorderStroke(1.dp, if (isSel) StitchTertiary else borderCol),
                                modifier = Modifier.clickable { selectedModule = m }
                            ) {
                                Text(
                                    text = m,
                                    fontSize = 11.sp,
                                    fontWeight = if (isSel) FontWeight.Bold else FontWeight.Normal,
                                    color = if (isSel) Color.White else textPriCol,
                                    modifier = Modifier.padding(horizontal = 10.dp, vertical = 4.dp)
                                )
                            }
                        }
                    }

                    // Total Count & Reset
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.SpaceBetween,
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Text(
                            text = "Menampilkan ${filteredLogs.size} dari ${logs.size} aktivitas",
                            fontSize = 11.sp,
                            color = textSecCol
                        )
                        if (selectedPeriod != "Semua" || selectedModule != "Semua" || searchQuery.isNotEmpty()) {
                            Text(
                                text = "Reset Filter",
                                fontSize = 11.sp,
                                fontWeight = FontWeight.Bold,
                                color = ApexRed,
                                modifier = Modifier
                                    .clickable {
                                        selectedPeriod = "Semua"
                                        selectedModule = "Semua"
                                        searchQuery = ""
                                    }
                                    .padding(vertical = 2.dp)
                            )
                        }
                    }
                }
            }

            // List of Logs
            if (filteredLogs.isEmpty()) {
                Box(
                    modifier = Modifier
                        .fillMaxSize()
                        .padding(24.dp),
                    contentAlignment = Alignment.Center
                ) {
                    Column(
                        horizontalAlignment = Alignment.CenterHorizontally,
                        verticalArrangement = Arrangement.spacedBy(8.dp)
                    ) {
                        Icon(Icons.Default.FilterListOff, contentDescription = null, tint = textTerCol, modifier = Modifier.size(42.dp))
                        Text(
                            text = if (logs.isEmpty()) "Belum ada log aktivitas tercatat." else "Tidak ada aktivitas sesuai filter.",
                            color = textSecCol,
                            style = MaterialTheme.typography.bodyMedium
                        )
                    }
                }
            } else {
                LazyColumn(
                    modifier = Modifier
                        .fillMaxSize()
                        .padding(horizontal = 16.dp),
                    verticalArrangement = Arrangement.spacedBy(10.dp),
                    contentPadding = PaddingValues(vertical = 12.dp)
                ) {
                    items(filteredLogs, key = { it.id }) { log ->
                        ActivityLogItemCard(log = log, isDark = isDark)
                    }
                }
            }
        }
    }
}

@Composable
fun ActivityLogItemCard(
    log: ActivityLogEntity,
    isDark: Boolean = MaterialTheme.colorScheme.background.red < 0.5f
) {
    val (icon, color) = when (log.tipe) {
        "INVOICE" -> Pair(Icons.Default.Receipt, PrimaryBlue)
        "RESTOCK" -> Pair(Icons.Default.AddBox, AccentEmerald)
        "PAYMENT" -> Pair(Icons.Default.Payments, AccentAmber)
        "EXPENSE" -> Pair(Icons.Default.MoneyOff, AccentRed)
        "CASHFLOW" -> Pair(Icons.Default.AccountBalanceWallet, Color(0xFF059669))
        "APPROVAL" -> Pair(Icons.Default.VerifiedUser, Color(0xFF7C3AED))
        "REKONSILIASI" -> Pair(Icons.Default.CompareArrows, Color(0xFF0891B2))
        "STOCK" -> Pair(Icons.Default.MoveToInbox, Color(0xFF2563EB))
        "OPNAME" -> Pair(Icons.Default.FactCheck, Color(0xFFCA8A04))
        "PRODUCTION" -> Pair(Icons.Default.PrecisionManufacturing, Color(0xFFE11D48))
        "DELIVERY", "SURAT_JALAN" -> Pair(Icons.Default.LocalShipping, AccentPurple)
        "STATUS" -> Pair(Icons.Default.Sync, PrimaryBlue)
        "PRODUCT" -> Pair(Icons.Default.Inventory, Color(0xFF0EA5E9))
        else -> Pair(Icons.Default.Info, TextSecondary)
    }

    val cardBg = if (isDark) CardDark else Color.White
    val borderCol = if (isDark) BorderDark else BorderLight
    val textPriCol = if (isDark) TextPrimary else TextPrimaryLight
    val textSecCol = if (isDark) TextSecondary else TextSecondaryLight
    val textTerCol = if (isDark) TextTertiary else TextSecondaryLight

    Card(
        modifier = Modifier.fillMaxWidth(),
        shape = RoundedCornerShape(10.dp),
        colors = CardDefaults.cardColors(containerColor = cardBg),
        border = CardDefaults.outlinedCardBorder().copy(brush = androidx.compose.ui.graphics.SolidColor(borderCol))
    ) {
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(14.dp),
            verticalAlignment = Alignment.CenterVertically
        ) {
            Box(
                modifier = Modifier
                    .size(40.dp)
                    .clip(RoundedCornerShape(10.dp))
                    .background(color.copy(alpha = 0.15f)),
                contentAlignment = Alignment.Center
            ) {
                Icon(imageVector = icon, contentDescription = null, tint = color, modifier = Modifier.size(20.dp))
            }
            Spacer(modifier = Modifier.width(14.dp))
            Column(modifier = Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Text(
                    text = log.judul,
                    style = MaterialTheme.typography.bodyMedium.copy(
                        fontWeight = FontWeight.Bold,
                        color = textPriCol
                    )
                )
                Text(
                    text = log.deskripsi,
                    style = MaterialTheme.typography.bodySmall.copy(color = textSecCol)
                )
                Text(
                    text = log.tanggal,
                    style = MaterialTheme.typography.bodySmall.copy(color = textTerCol, fontSize = 11.sp)
                )
            }
        }
    }
}
