package com.gudangku.admin.ui.screens.cashflow

import android.content.Intent
import android.net.Uri
import android.widget.Toast
import androidx.activity.compose.BackHandler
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
import kotlinx.coroutines.launch
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import androidx.core.content.FileProvider
import androidx.lifecycle.viewmodel.compose.viewModel
import androidx.navigation.NavController
import coil.compose.AsyncImage
import com.gudangku.admin.data.local.entities.CashflowTransactionEntity
import com.gudangku.admin.data.local.entities.HutangPiutangEntity
import com.gudangku.admin.ui.theme.*
import com.gudangku.admin.utils.Formatters
import java.io.File

data class AccountCardInfo(
    val name: String,
    val balance: Double,
    val icon: androidx.compose.ui.graphics.vector.ImageVector,
    val filterKey: String
)

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun CashflowScreen(
    navController: NavController,
    viewModel: CashflowViewModel = viewModel()
) {
    val context = LocalContext.current
    val isDark = MaterialTheme.colorScheme.background.red < 0.5f

    val bgPage = MaterialTheme.colorScheme.background
    val cardBg = if (isDark) CardDark else Color.White
    val subCardBg = if (isDark) CardDarkElevated else SurfaceContainerLow
    val borderCol = if (isDark) BorderDark else BorderLight
    val textPrimary = MaterialTheme.colorScheme.onBackground
    val textSecondary = if (isDark) TextSecondary else TextSecondaryLight

    val allTransactions by viewModel.allTransactions.collectAsState()
    val filteredList by viewModel.filteredTransactions.collectAsState()
    val initialBalance by viewModel.initialBalance.collectAsState()
    val selectedPeriod by viewModel.selectedPeriod.collectAsState()
    val selectedAccount by viewModel.selectedAccount.collectAsState()
    val selectedFlowType by viewModel.selectedFlowType.collectAsState()

    var showFullJournal by remember { mutableStateOf(false) }
    var journalTab by remember { mutableStateOf(0) } // 0: Buku Kas, 1: Grafik & Rekap, 2: Hutang & Piutang
    var showAddCashSheet by remember { mutableStateOf(false) }
    var showTransferDialog by remember { mutableStateOf(false) }
    var addCashInitialTipe by remember { mutableStateOf("MASUK") }
    var previewReceiptPath by remember { mutableStateOf<String?>(null) }
    var showInitialBalanceDialog by remember { mutableStateOf(false) }
    var showExportPeriodDialog by remember { mutableStateOf(false) }
    var bukuKasSearchQuery by remember { mutableStateOf("") }

    BackHandler(enabled = showFullJournal) {
        showFullJournal = false
    }

    val displayedMutasiList = remember(filteredList, bukuKasSearchQuery) {
        if (bukuKasSearchQuery.isBlank()) filteredList
        else filteredList.filter {
            it.keterangan.contains(bukuKasSearchQuery, ignoreCase = true) ||
            it.kategori.contains(bukuKasSearchQuery, ignoreCase = true) ||
            (it.referensiTransaksi?.contains(bukuKasSearchQuery, ignoreCase = true) == true) ||
            (it.metodePembayaran?.contains(bukuKasSearchQuery, ignoreCase = true) == true) ||
            (it.sumberDana?.contains(bukuKasSearchQuery, ignoreCase = true) == true)
        }
    }
    val saldoAwal = initialBalance?.jumlah ?: 0.0
    // Saldo awal kini transaksi kas di cloud (sudah ikut di daftar transaksi); angka lokal hanya sisa data lama.
    val saldoAwalTampil = saldoAwal + allTransactions.filter { it.id == com.gudangku.admin.data.repository.ID_SALDO_AWAL_KAS_TUNAI }.sumOf { it.nominal }

    // Hitung running balance & totals
    var runningTotal = saldoAwal
    var totalKasMasuk = 0.0
    var totalKasKeluar = 0.0
    var inflowCount = 0
    var outflowCount = 0

    for (t in filteredList) {
        if (t.tipe.equals("MASUK", ignoreCase = true)) {
            totalKasMasuk += t.nominal
            runningTotal += t.nominal
            inflowCount++
        } else {
            totalKasKeluar += t.nominal
            runningTotal -= t.nominal
            outflowCount++
        }
    }

    // Saldo per rekening / buku kas
    val kasTunaiBalance = remember(allTransactions, saldoAwal) {
        var total = saldoAwal
        allTransactions.forEach { tx ->
            val acc = tx.sumberDana ?: tx.metodePembayaran ?: ""
            if (acc.contains("Tunai", ignoreCase = true) || acc.contains("Kas", ignoreCase = true)) {
                if (tx.tipe.equals("MASUK", ignoreCase = true)) total += tx.nominal else total -= tx.nominal
            }
        }
        total
    }

    val bcaBalance = remember(allTransactions) {
        var total = 0.0
        allTransactions.forEach { tx ->
            val acc = tx.sumberDana ?: tx.metodePembayaran ?: ""
            if (acc.contains("BCA", ignoreCase = true)) {
                if (tx.tipe.equals("MASUK", ignoreCase = true)) total += tx.nominal else total -= tx.nominal
            }
        }
        total
    }

    val mandiriBalance = remember(allTransactions) {
        var total = 0.0
        allTransactions.forEach { tx ->
            val acc = tx.sumberDana ?: tx.metodePembayaran ?: ""
            if (acc.contains("Mandiri", ignoreCase = true)) {
                if (tx.tipe.equals("MASUK", ignoreCase = true)) total += tx.nominal else total -= tx.nominal
            }
        }
        total
    }

    val currentRole = com.gudangku.admin.auth.FirebaseAuthManager.getCurrentRole(context)
    if (currentRole == com.gudangku.admin.auth.UserRole.OPERATOR) {
        Box(
            modifier = Modifier
                .fillMaxSize()
                .background(if (isDark) BgDark else Color(0xFFF9FAFB))
                .padding(24.dp),
            contentAlignment = Alignment.Center
        ) {
            Column(
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.spacedBy(14.dp)
            ) {
                Surface(
                    shape = CircleShape,
                    color = ApexRed.copy(alpha = 0.1f),
                    modifier = Modifier.size(72.dp)
                ) {
                    Box(contentAlignment = Alignment.Center) {
                        Icon(
                            imageVector = Icons.Default.Lock,
                            contentDescription = null,
                            tint = ApexRed,
                            modifier = Modifier.size(36.dp)
                        )
                    }
                }
                Text(
                    text = "Akses Keuangan Dikunci",
                    fontSize = 18.sp,
                    fontWeight = FontWeight.Bold,
                    color = textPrimary
                )
                Text(
                    text = "Peran Anda adalah Operator. Menu Cashflow dan keuangan hanya dapat diakses oleh Akuntan dan Super Admin.",
                    fontSize = 13.sp,
                    textAlign = androidx.compose.ui.text.style.TextAlign.Center,
                    color = textSecondary
                )
                Button(
                    onClick = { navController.popBackStack() },
                    shape = RoundedCornerShape(8.dp),
                    colors = ButtonDefaults.buttonColors(containerColor = ApexRed)
                ) {
                    Text("Kembali ke Beranda", color = Color.White)
                }
            }
        }
        return
    }

    Scaffold(
        topBar = {
            Surface(color = cardBg, shadowElevation = 0.dp) {
                Column {
                if (!showFullJournal) {
                    // Header Bar IndoPack Lestari (Stitch Style)
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .padding(horizontal = 16.dp, vertical = 12.dp),
                        horizontalArrangement = Arrangement.SpaceBetween,
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            if (navController.previousBackStackEntry != null) {
                                IconButton(
                                    onClick = { navController.popBackStack() },
                                    modifier = Modifier.size(36.dp)
                                ) {
                                    Icon(Icons.Default.ArrowBack, contentDescription = "Kembali", tint = textPrimary)
                                }
                                Spacer(modifier = Modifier.width(4.dp))
                            }
                            Box(
                                modifier = Modifier
                                    .size(36.dp)
                                    .clip(RoundedCornerShape(10.dp))
                                    .background(ApexRed),
                                contentAlignment = Alignment.Center
                            ) {
                                Icon(
                                    Icons.Default.AccountBalanceWallet,
                                    contentDescription = null,
                                    tint = Color.White,
                                    modifier = Modifier.size(20.dp)
                                )
                            }
                            Spacer(modifier = Modifier.width(10.dp))
                            Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
                                Text(
                                    text = "Cashflow & Kas",
                                    fontWeight = FontWeight.Bold,
                                    fontSize = 15.sp,
                                    color = textPrimary
                                )
                                Text("IndoPack Lestari", fontSize = 11.sp, color = textSecondary)
                            }
                        }

                        Row(
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(8.dp)
                        ) {
                            Surface(
                                onClick = { navController.navigate(com.gudangku.admin.ui.navigation.Screen.ActivityLog.route) },
                                shape = RoundedCornerShape(10.dp),
                                color = subCardBg,
                                border = androidx.compose.foundation.BorderStroke(1.dp, borderCol),
                                modifier = Modifier.size(36.dp)
                            ) {
                                Box(contentAlignment = Alignment.Center) {
                                    Icon(
                                        Icons.Default.Notifications,
                                        contentDescription = "Notifikasi Operasional",
                                        tint = textSecondary,
                                        modifier = Modifier.size(18.dp)
                                    )
                                }
                            }
                            Surface(
                                onClick = { navController.navigate(com.gudangku.admin.ui.navigation.Screen.Settings.route) },
                                shape = RoundedCornerShape(10.dp),
                                color = ApexRedContainer,
                                modifier = Modifier.size(36.dp)
                            ) {
                                Box(contentAlignment = Alignment.Center) {
                                    Icon(
                                        Icons.Default.Person,
                                        contentDescription = "Pengaturan",
                                        tint = ApexRedDark,
                                        modifier = Modifier.size(18.dp)
                                    )
                                }
                            }
                        }
                    }
                    HorizontalDivider(color = borderCol, thickness = 1.dp)
                } else {
                    // Header saat mode Buku Kas & Jurnal Lengkap
                    Column {
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .padding(horizontal = 8.dp, vertical = 8.dp),
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            IconButton(onClick = { showFullJournal = false }) {
                                Icon(Icons.Default.ArrowBack, contentDescription = "Kembali ke Dashboard", tint = textPrimary)
                            }
                            Column(modifier = Modifier.weight(1f)) {
                                Text(
                                    text = "Buku Kas & Jurnal Lengkap",
                                    fontWeight = FontWeight.Bold,
                                    fontSize = 16.sp,
                                    color = textPrimary
                                )
                                Text("Catatan Mutasi & Modul Akuntansi", fontSize = 11.sp, color = textSecondary)
                            }
                            IconButton(onClick = {
                                showExportPeriodDialog = true
                            }) {
                                Icon(Icons.Default.FileDownload, contentDescription = "Ekspor Excel", tint = textSecondary)
                            }
                        }

                        // Sub-tabs internal Jurnal
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .horizontalScroll(rememberScrollState())
                                .padding(horizontal = 16.dp, vertical = 6.dp),
                            horizontalArrangement = Arrangement.spacedBy(6.dp)
                        ) {
                            val subTabs = listOf(
                                Triple(0, "Buku Kas", Icons.Default.MenuBook),
                                Triple(1, "Grafik & Rekap", Icons.Default.BarChart),
                                Triple(2, "Hutang & Piutang", Icons.Default.ReceiptLong)
                            )
                            subTabs.forEach { (index, title, icon) ->
                                val isSelected = journalTab == index
                                Surface(
                                    shape = RoundedCornerShape(10.dp),
                                    color = if (isSelected) ApexRed else subCardBg,
                                    modifier = Modifier.clickable { journalTab = index }
                                ) {
                                    Row(
                                        modifier = Modifier.padding(horizontal = 12.dp, vertical = 7.dp),
                                        verticalAlignment = Alignment.CenterVertically
                                    ) {
                                        Icon(
                                            imageVector = icon,
                                            contentDescription = null,
                                            tint = if (isSelected) Color.White else textSecondary,
                                            modifier = Modifier.size(14.dp)
                                        )
                                        Spacer(modifier = Modifier.width(6.dp))
                                        Text(
                                            text = title,
                                            fontSize = 11.sp,
                                            fontWeight = if (isSelected) FontWeight.Bold else FontWeight.Medium,
                                            color = if (isSelected) Color.White else textSecondary
                                        )
                                    }
                                }
                            }
                        }
                        HorizontalDivider(color = borderCol, thickness = 1.dp)
                    }
                }
                }
            }
        },
        floatingActionButton = {
            if (showFullJournal && journalTab == 0) {
                FloatingActionButton(
                    onClick = {
                        addCashInitialTipe = "KELUAR"
                        showAddCashSheet = true
                    },
                    containerColor = ApexRed,
                    contentColor = Color.White,
                    shape = RoundedCornerShape(16.dp)
                ) {
                    Row(modifier = Modifier.padding(horizontal = 16.dp), verticalAlignment = Alignment.CenterVertically) {
                        Icon(Icons.Default.Add, contentDescription = null)
                        Spacer(modifier = Modifier.width(8.dp))
                        Text("Catat Kas Baru", fontWeight = FontWeight.SemiBold, fontSize = 13.sp)
                    }
                }
            }
        }
    ) { padding ->
        if (!showFullJournal) {
            CashflowMainDashboardSection(
                viewModel = viewModel,
                allTransactions = allTransactions,
                runningTotal = runningTotal,
                saldoAwal = saldoAwal,
                totalKasMasuk = totalKasMasuk,
                totalKasKeluar = totalKasKeluar,
                inflowCount = inflowCount,
                outflowCount = outflowCount,
                onOpenAddCash = { tipe ->
                    addCashInitialTipe = tipe
                    showAddCashSheet = true
                },
                onOpenTransfer = {
                    showTransferDialog = true
                },
                onOpenFullJournal = {
                    showFullJournal = true
                    journalTab = 0
                },
                modifier = Modifier
                    .fillMaxSize()
                    .background(bgPage)
                    .padding(padding)
            )
        } else {
            when (journalTab) {
                1 -> {
                    CashflowPeriodicRecapSection(
                        viewModel = viewModel,
                        allTransactions = allTransactions,
                        modifier = Modifier
                            .fillMaxSize()
                            .background(bgPage)
                            .padding(padding)
                    )
                }
                2 -> {
                    HutangPiutangSection(
                        viewModel = viewModel,
                        modifier = Modifier
                            .fillMaxSize()
                            .background(bgPage)
                            .padding(padding)
                    )
                }
                else -> {
                    // ==================== TAB 0: BUKU KAS HARIAN ====================
                LazyColumn(
                    modifier = Modifier
                        .fillMaxSize()
                        .background(bgPage)
                        .padding(padding)
                        .padding(horizontal = 16.dp),
                    verticalArrangement = Arrangement.spacedBy(14.dp),
                    contentPadding = PaddingValues(top = 12.dp, bottom = 85.dp)
                ) {
                    // 1. Hero Running Balance Card (Stitch Edition)
                    item {
                        Card(
                            colors = CardDefaults.cardColors(containerColor = cardBg),
                            shape = RoundedCornerShape(StitchRadius.card),
                            border = CardDefaults.outlinedCardBorder().copy(brush = androidx.compose.ui.graphics.SolidColor(borderCol)),
                            modifier = Modifier.fillMaxWidth()
                        ) {
                            Column(modifier = Modifier.padding(16.dp)) {
                                // Header: Saldo Label + Encrypted Badge + Modal Awal Pill
                                Row(
                                    modifier = Modifier.fillMaxWidth(),
                                    horizontalArrangement = Arrangement.SpaceBetween,
                                    verticalAlignment = Alignment.CenterVertically
                                ) {
                                    Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.weight(1f)) {
                                        Surface(
                                            shape = RoundedCornerShape(8.dp),
                                            color = subCardBg,
                                            modifier = Modifier.size(36.dp)
                                        ) {
                                            Box(contentAlignment = Alignment.Center) {
                                                Icon(
                                                    Icons.Default.AccountBalanceWallet,
                                                    contentDescription = null,
                                                    tint = textSecondary,
                                                    modifier = Modifier.size(18.dp)
                                                )
                                            }
                                        }
                                        Spacer(modifier = Modifier.width(10.dp))
                                        Column {
                                            Text(
                                                text = "SALDO BERJALAN KAS GUDANG",
                                                maxLines = 1,
                                                overflow = TextOverflow.Ellipsis,
                                                fontSize = 11.sp,
                                                fontWeight = FontWeight.Bold,
                                                color = textSecondary,
                                                letterSpacing = 0.5.sp
                                            )
                                            Row(
                                                verticalAlignment = Alignment.CenterVertically,
                                                modifier = Modifier.padding(top = 2.dp)
                                            ) {
                                                Surface(
                                                    shape = RoundedCornerShape(4.dp),
                                                    color = StitchTertiaryContainer
                                                ) {
                                                    Row(
                                                        modifier = Modifier.padding(horizontal = 6.dp, vertical = 2.dp),
                                                        verticalAlignment = Alignment.CenterVertically
                                                    ) {
                                                        Box(modifier = Modifier.size(5.dp).background(StitchTertiaryDark, CircleShape))
                                                        Spacer(modifier = Modifier.width(4.dp))
                                                        Text("Tersimpan Otomatis", fontSize = 9.sp, fontWeight = FontWeight.Bold, color = StitchTertiaryDark)
                                                    }
                                                }
                                            }
                                        }
                                    }

                                    Spacer(modifier = Modifier.width(8.dp))
                                    Surface(
                                        shape = RoundedCornerShape(8.dp),
                                        color = ApexRedContainer.copy(alpha = 0.45f),
                                        border = androidx.compose.foundation.BorderStroke(1.dp, ApexRed.copy(alpha = 0.35f)),
                                        modifier = Modifier
                                            .height(36.dp)
                                            .clip(RoundedCornerShape(8.dp))
                                            .clickable { showInitialBalanceDialog = true }
                                    ) {
                                        Row(
                                            modifier = Modifier.fillMaxHeight().padding(horizontal = 12.dp),
                                            verticalAlignment = Alignment.CenterVertically
                                        ) {
                                            Icon(Icons.Default.Savings, contentDescription = null, tint = ApexRed, modifier = Modifier.size(15.dp))
                                            Spacer(modifier = Modifier.width(6.dp))
                                            Text("Modal Awal", fontSize = 11.sp, fontWeight = FontWeight.Bold, color = ApexRedDark, maxLines = 1, softWrap = false)
                                        }
                                    }
                                }

                                Spacer(modifier = Modifier.height(14.dp))

                                // Big Balance Display
                                Row(verticalAlignment = Alignment.Bottom) {
                                    Text("Rp ", fontSize = 16.sp, fontWeight = FontWeight.SemiBold, color = textSecondary, modifier = Modifier.padding(bottom = 3.dp))
                                    Text(
                                        text = Formatters.formatRupiah(runningTotal).replace("Rp ", "").replace("Rp", ""),
                                        fontSize = 28.sp,
                                        fontWeight = FontWeight.Bold,
                                        fontFamily = JetBrainsMono,
                                        color = textPrimary,
                                        letterSpacing = (-0.5).sp
                                    )
                                }
                                Spacer(modifier = Modifier.height(2.dp))
                                Row(verticalAlignment = Alignment.CenterVertically) {
                                    Icon(Icons.Default.LockClock, contentDescription = null, tint = textSecondary, modifier = Modifier.size(13.dp))
                                    Spacer(modifier = Modifier.width(4.dp))
                                    Text(
                                        text = "Modal Kas Awal: " + Formatters.formatRupiah(saldoAwalTampil) + " (Tutup Buku)",
                                        fontSize = 11.sp,
                                        fontFamily = JetBrainsMono,
                                        color = textSecondary
                                    )
                                }

                                Spacer(modifier = Modifier.height(14.dp))

                                // Inflow / Outflow Stat Split
                                Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                                    // Total Masuk Card
                                    Surface(
                                        modifier = Modifier.weight(1f),
                                        shape = RoundedCornerShape(12.dp),
                                        color = StitchTertiaryContainer
                                    ) {
                                        Column(modifier = Modifier.padding(10.dp)) {
                                            Row(
                                                modifier = Modifier.fillMaxWidth(),
                                                horizontalArrangement = Arrangement.SpaceBetween,
                                                verticalAlignment = Alignment.CenterVertically
                                            ) {
                                                Row(verticalAlignment = Alignment.CenterVertically) {
                                                    Icon(Icons.Default.SouthWest, contentDescription = null, tint = StitchTertiaryDark, modifier = Modifier.size(14.dp))
                                                    Spacer(modifier = Modifier.width(4.dp))
                                                    Text("Total Masuk", fontSize = 11.sp, fontWeight = FontWeight.SemiBold, color = StitchTertiaryDark)
                                                }
                                                Surface(
                                                    shape = RoundedCornerShape(4.dp),
                                                    color = cardBg
                                                ) {
                                                    Text("$inflowCount trx", fontSize = 9.sp, fontWeight = FontWeight.Bold, color = StitchTertiaryDark, modifier = Modifier.padding(horizontal = 4.dp, vertical = 2.dp))
                                                }
                                            }
                                            Spacer(modifier = Modifier.height(4.dp))
                                            Text(
                                                text = "+${Formatters.formatRupiah(totalKasMasuk)}",
                                                fontSize = 13.sp,
                                                fontWeight = FontWeight.Bold,
                                                color = StitchTertiaryDark
                                            )
                                        }
                                    }

                                    // Total Keluar Card
                                    Surface(
                                        modifier = Modifier.weight(1f),
                                        shape = RoundedCornerShape(12.dp),
                                        color = ApexRedContainer
                                    ) {
                                        Column(modifier = Modifier.padding(10.dp)) {
                                            Row(
                                                modifier = Modifier.fillMaxWidth(),
                                                horizontalArrangement = Arrangement.SpaceBetween,
                                                verticalAlignment = Alignment.CenterVertically
                                            ) {
                                                Row(verticalAlignment = Alignment.CenterVertically) {
                                                    Icon(Icons.Default.NorthEast, contentDescription = null, tint = ApexRedDark, modifier = Modifier.size(14.dp))
                                                    Spacer(modifier = Modifier.width(4.dp))
                                                    Text("Total Keluar", fontSize = 11.sp, fontWeight = FontWeight.SemiBold, color = ApexRedDark)
                                                }
                                                Surface(
                                                    shape = RoundedCornerShape(4.dp),
                                                    color = cardBg
                                                ) {
                                                    Text("$outflowCount trx", fontSize = 9.sp, fontWeight = FontWeight.Bold, color = ApexRedDark, modifier = Modifier.padding(horizontal = 4.dp, vertical = 2.dp))
                                                }
                                            }
                                            Spacer(modifier = Modifier.height(4.dp))
                                            Text(
                                                text = "-${Formatters.formatRupiah(totalKasKeluar)}",
                                                fontSize = 13.sp,
                                                fontWeight = FontWeight.Bold,
                                                color = ApexRedDark
                                            )
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // 2. Quick Action Bar (+ Catat Masuk, + Catat Keluar, Ekspor Excel)
                    item {
                        Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                            Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                                Button(
                                    onClick = {
                                        addCashInitialTipe = "MASUK"
                                        showAddCashSheet = true
                                    },
                                    modifier = Modifier.weight(1f).height(44.dp),
                                    colors = ButtonDefaults.buttonColors(containerColor = StitchTertiaryDark),
                                    shape = RoundedCornerShape(10.dp)
                                ) {
                                    Icon(Icons.Default.ArrowDownward, contentDescription = null, modifier = Modifier.size(16.dp))
                                    Spacer(modifier = Modifier.width(6.dp))
                                    Text("+ Catat Masuk", fontSize = 12.sp, fontWeight = FontWeight.Bold)
                                }

                                Button(
                                    onClick = {
                                        addCashInitialTipe = "KELUAR"
                                        showAddCashSheet = true
                                    },
                                    modifier = Modifier.weight(1f).height(44.dp),
                                    colors = ButtonDefaults.buttonColors(containerColor = ApexRed),
                                    shape = RoundedCornerShape(10.dp)
                                ) {
                                    Icon(Icons.Default.ArrowUpward, contentDescription = null, modifier = Modifier.size(16.dp))
                                    Spacer(modifier = Modifier.width(6.dp))
                                    Text("+ Catat Keluar", fontSize = 12.sp, fontWeight = FontWeight.Bold)
                                }
                            }

                            Surface(
                                shape = RoundedCornerShape(10.dp),
                                color = cardBg,
                                border = androidx.compose.foundation.BorderStroke(1.dp, borderCol),
                                modifier = Modifier.fillMaxWidth().clickable {
                                    showExportPeriodDialog = true
                                }
                            ) {
                                Row(
                                    modifier = Modifier.fillMaxWidth().padding(horizontal = 14.dp, vertical = 10.dp),
                                    horizontalArrangement = Arrangement.Center,
                                    verticalAlignment = Alignment.CenterVertically
                                ) {
                                    Icon(Icons.Default.TableView, contentDescription = null, tint = StitchTertiaryDark, modifier = Modifier.size(18.dp))
                                    Spacer(modifier = Modifier.width(8.dp))
                                    Text("Ekspor Rekap Harian (.xlsx Excel)", fontSize = 12.sp, fontWeight = FontWeight.SemiBold, color = textPrimary)
                                }
                            }
                        }
                    }

                    // 3. Periode Pembukuan Filter Chips
                    item {
                        var showRangePicker by remember { mutableStateOf(false) }
                        val periodStart by viewModel.startDate.collectAsState()
                        val periodEnd by viewModel.endDate.collectAsState()
                        if (showRangePicker) {
                            com.gudangku.admin.ui.components.DateRangePickerDialog(
                                initialStartIso = periodStart,
                                initialEndIso = periodEnd,
                                onDismiss = { showRangePicker = false },
                                onConfirm = { s, e ->
                                    viewModel.setCustomDateRange(s, e)
                                    showRangePicker = false
                                }
                            )
                        }
                        Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                            Row(
                                modifier = Modifier.fillMaxWidth(),
                                horizontalArrangement = Arrangement.SpaceBetween,
                                verticalAlignment = Alignment.CenterVertically
                            ) {
                                Text("Periode Pembukuan", fontSize = 12.sp, fontWeight = FontWeight.Bold, color = textSecondary)
                                Text(
                                    if (selectedPeriod == "Kustom") com.gudangku.admin.ui.components.formatIsoRange(periodStart, periodEnd) else selectedPeriod,
                                    fontSize = 11.sp, fontWeight = FontWeight.SemiBold, color = ApexRed
                                )
                            }

                            Row(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .horizontalScroll(rememberScrollState()),
                                horizontalArrangement = Arrangement.spacedBy(6.dp)
                            ) {
                                listOf("Hari Ini", "7 Hari Terakhir", "Bulan Ini", "Bulan Lalu").forEach { preset ->
                                    val isSel = selectedPeriod == preset
                                    Surface(
                                        shape = RoundedCornerShape(20.dp),
                                        color = if (isSel) ApexRed else cardBg,
                                        border = if (isSel) null else androidx.compose.foundation.BorderStroke(1.dp, borderCol),
                                        modifier = Modifier.clickable { viewModel.setPeriodPreset(preset) }
                                    ) {
                                        Text(
                                            text = preset,
                                            fontSize = 11.sp,
                                            fontWeight = if (isSel) FontWeight.Bold else FontWeight.Normal,
                                            color = if (isSel) Color.White else textPrimary,
                                            modifier = Modifier.padding(horizontal = 12.dp, vertical = 6.dp)
                                        )
                                    }
                                }

                                val isCustomSel = selectedPeriod == "Kustom"
                                Surface(
                                    shape = RoundedCornerShape(20.dp),
                                    color = if (isCustomSel) ApexRed else cardBg,
                                    border = if (isCustomSel) null else androidx.compose.foundation.BorderStroke(1.dp, borderCol),
                                    modifier = Modifier.clickable { showRangePicker = true }
                                ) {
                                    Row(
                                        modifier = Modifier.padding(horizontal = 12.dp, vertical = 6.dp),
                                        verticalAlignment = Alignment.CenterVertically
                                    ) {
                                        Icon(Icons.Default.DateRange, contentDescription = null, modifier = Modifier.size(13.dp), tint = if (isCustomSel) Color.White else textPrimary)
                                        Spacer(modifier = Modifier.width(4.dp))
                                        Text(
                                            text = "Pilih Tanggal",
                                            fontSize = 11.sp,
                                            fontWeight = if (isCustomSel) FontWeight.Bold else FontWeight.Normal,
                                            color = if (isCustomSel) Color.White else textPrimary
                                        )
                                    }
                                }
                            }
                        }
                    }

                    // 4. Multi-Account Carousel Filter
                    item {
                        Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                            Text("Buku Rekening / Kas", fontSize = 12.sp, fontWeight = FontWeight.Bold, color = textSecondary)

                            Row(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .horizontalScroll(rememberScrollState()),
                                horizontalArrangement = Arrangement.spacedBy(8.dp)
                            ) {
                                val accounts = listOf(
                                    AccountCardInfo("Semua Akun", runningTotal, Icons.Default.Apps, "Semua"),
                                    AccountCardInfo("Kas Gudang", kasTunaiBalance, Icons.Default.Payments, "Kas Tunai"),
                                    AccountCardInfo("BCA Operasional", bcaBalance, Icons.Default.CreditCard, "Rekening BCA"),
                                    AccountCardInfo("Mandiri Bisnis", mandiriBalance, Icons.Default.CorporateFare, "Rekening Mandiri")
                                )

                                accounts.forEach { acc ->
                                    val isSel = selectedAccount == acc.filterKey || (acc.filterKey == "Semua" && selectedAccount == "Semua Akun")
                                    Surface(
                                        shape = RoundedCornerShape(12.dp),
                                        color = cardBg,
                                        border = if (isSel) androidx.compose.foundation.BorderStroke(1.5.dp, ApexRed) else androidx.compose.foundation.BorderStroke(1.dp, borderCol),
                                        modifier = Modifier
                                            .width(135.dp)
                                            .clickable { viewModel.setSelectedAccount(acc.filterKey) }
                                    ) {
                                        Column(modifier = Modifier.padding(10.dp)) {
                                            Row(
                                                modifier = Modifier.fillMaxWidth(),
                                                horizontalArrangement = Arrangement.SpaceBetween,
                                                verticalAlignment = Alignment.CenterVertically
                                            ) {
                                                Icon(acc.icon, contentDescription = null, tint = if (isSel) ApexRed else textSecondary, modifier = Modifier.size(16.dp))
                                                if (isSel) {
                                                    Box(modifier = Modifier.size(6.dp).background(ApexRed, CircleShape))
                                                }
                                            }
                                            Spacer(modifier = Modifier.height(6.dp))
                                            Text(acc.name, fontSize = 10.sp, color = textSecondary, maxLines = 1)
                                            Spacer(modifier = Modifier.height(2.dp))
                                            Text(
                                                text = Formatters.formatRupiah(acc.balance),
                                                fontSize = 12.sp,
                                                fontWeight = FontWeight.Bold,
                                                color = textPrimary,
                                                maxLines = 1
                                            )
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // 4b. Filter Arus Kas (Semua / Kas Masuk / Kas Keluar)
                    item {
                        val currentFlowType = selectedFlowType
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .horizontalScroll(rememberScrollState()),
                            horizontalArrangement = Arrangement.spacedBy(8.dp)
                        ) {
                            listOf(
                                Triple("SEMUA", "Semua Arus Kas", Icons.Default.SwapVert),
                                Triple("MASUK", "Kas Masuk (+)", Icons.Default.ArrowDownward),
                                Triple("KELUAR", "Kas Keluar (-)", Icons.Default.ArrowUpward)
                            ).forEach { (key, label, icon) ->
                                val isSel = currentFlowType == key
                                val activeBg = when (key) {
                                    "MASUK" -> StitchTertiaryDark
                                    "KELUAR" -> ApexRed
                                    else -> if (isDark) CardDarkElevated else ApexRed
                                }
                                Surface(
                                    shape = RoundedCornerShape(20.dp),
                                    color = if (isSel) activeBg else cardBg,
                                    border = if (isSel) null else androidx.compose.foundation.BorderStroke(1.dp, borderCol),
                                    modifier = Modifier.clickable { viewModel.setSelectedFlowType(key) }
                                ) {
                                    Row(
                                        modifier = Modifier.padding(horizontal = 14.dp, vertical = 7.dp),
                                        verticalAlignment = Alignment.CenterVertically
                                    ) {
                                        Icon(
                                            imageVector = icon,
                                            contentDescription = null,
                                            tint = if (isSel) Color.White else textSecondary,
                                            modifier = Modifier.size(14.dp)
                                        )
                                        Spacer(modifier = Modifier.width(6.dp))
                                        Text(
                                            text = label,
                                            fontSize = 11.sp,
                                            fontWeight = if (isSel) FontWeight.Bold else FontWeight.Medium,
                                            color = if (isSel) Color.White else textPrimary
                                        )
                                    }
                                }
                            }
                        }
                    }

                    // 5. Search Bar Buku Kas (Simetris, Bersih & Elegan)
                    item {
                        OutlinedTextField(
                            value = bukuKasSearchQuery,
                            onValueChange = { bukuKasSearchQuery = it },
                            placeholder = { Text("Cari keterangan, invoice, kategori kas...", fontSize = 12.sp) },
                            leadingIcon = { Icon(Icons.Default.Search, contentDescription = null, tint = textSecondary, modifier = Modifier.size(18.dp)) },
                            trailingIcon = {
                                if (bukuKasSearchQuery.isNotEmpty()) {
                                    IconButton(onClick = { bukuKasSearchQuery = "" }, modifier = Modifier.size(24.dp)) {
                                        Icon(Icons.Default.Clear, contentDescription = "Hapus", tint = textSecondary, modifier = Modifier.size(16.dp))
                                    }
                                }
                            },
                            singleLine = true,
                            shape = RoundedCornerShape(10.dp),
                            colors = OutlinedTextFieldDefaults.colors(
                                focusedBorderColor = ApexRed,
                                unfocusedBorderColor = borderCol,
                                focusedContainerColor = cardBg,
                                unfocusedContainerColor = cardBg
                            ),
                            modifier = Modifier
                                .fillMaxWidth()
                                .height(50.dp)
                        )
                    }

                    // 6. Riwayat Mutasi Ledger Header
                    item {
                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            horizontalArrangement = Arrangement.SpaceBetween,
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Row(verticalAlignment = Alignment.CenterVertically) {
                                Text("Riwayat Mutasi", fontWeight = FontWeight.Bold, fontSize = 14.sp, color = textPrimary)
                                Spacer(modifier = Modifier.width(6.dp))
                                Surface(
                                    shape = RoundedCornerShape(12.dp),
                                    color = subCardBg
                                ) {
                                    Text(
                                        text = "${displayedMutasiList.size} Trx",
                                        fontSize = 10.sp,
                                        fontWeight = FontWeight.Bold,
                                        color = textSecondary,
                                        modifier = Modifier.padding(horizontal = 7.dp, vertical = 2.dp)
                                    )
                                }
                            }
                            Text(if (bukuKasSearchQuery.isNotBlank()) "Hasil Pencarian" else "Terbaru", fontSize = 11.sp, color = textSecondary)
                        }
                    }

                    // 7. Mutasi List Items
                    if (displayedMutasiList.isEmpty()) {
                        item {
                            Card(
                                colors = CardDefaults.cardColors(containerColor = cardBg),
                                shape = RoundedCornerShape(12.dp),
                                modifier = Modifier.fillMaxWidth().padding(vertical = 20.dp)
                            ) {
                                Column(
                                    modifier = Modifier.fillMaxWidth().padding(24.dp),
                                    horizontalAlignment = Alignment.CenterHorizontally
                                ) {
                                    Icon(Icons.Default.ReceiptLong, contentDescription = null, tint = textSecondary, modifier = Modifier.size(40.dp))
                                    Spacer(modifier = Modifier.height(8.dp))
                                    Text(
                                        if (bukuKasSearchQuery.isNotBlank()) "Tidak ada transaksi kas yang cocok dengan '$bukuKasSearchQuery'"
                                        else "Belum ada mutasi kas untuk filter ini",
                                        color = textSecondary,
                                        fontSize = 13.sp,
                                        textAlign = TextAlign.Center
                                    )
                                }
                            }
                        }
                    } else {
                        items(displayedMutasiList, key = { it.id }) { tx ->
                            val isMasuk = tx.tipe.equals("MASUK", ignoreCase = true)
                            val isFromInvoice = tx.invoiceId != null

                            Card(
                                colors = CardDefaults.cardColors(containerColor = cardBg),
                                shape = RoundedCornerShape(12.dp),
                                border = CardDefaults.outlinedCardBorder().copy(brush = androidx.compose.ui.graphics.SolidColor(borderCol)),
                                modifier = Modifier.fillMaxWidth()
                            ) {
                                Column(modifier = Modifier.padding(12.dp)) {
                                    Row(
                                        modifier = Modifier.fillMaxWidth(),
                                        verticalAlignment = Alignment.Top
                                    ) {
                                        // Icon / Bukti Thumbnail
                                        if (!tx.buktiPath.isNullOrBlank()) {
                                            AsyncImage(
                                                model = tx.buktiPath,
                                                contentDescription = "Bukti Transfer",
                                                modifier = Modifier
                                                    .size(40.dp)
                                                    .clip(RoundedCornerShape(8.dp))
                                                    .clickable { previewReceiptPath = tx.buktiPath }
                                            )
                                        } else {
                                            Surface(
                                                color = if (isMasuk) StitchTertiaryContainer else ApexRedContainer,
                                                shape = RoundedCornerShape(8.dp),
                                                modifier = Modifier.size(40.dp)
                                            ) {
                                                Box(contentAlignment = Alignment.Center) {
                                                    Icon(
                                                        if (isMasuk) Icons.Default.SouthWest else Icons.Default.NorthEast,
                                                        contentDescription = null,
                                                        tint = if (isMasuk) StitchTertiaryDark else ApexRedDark,
                                                        modifier = Modifier.size(18.dp)
                                                    )
                                                }
                                            }
                                        }

                                        Spacer(modifier = Modifier.width(10.dp))

                                        // Title & Info
                                        Column(modifier = Modifier.weight(1f)) {
                                            Text(
                                                text = tx.kategori,
                                                fontWeight = FontWeight.Bold,
                                                fontSize = 13.sp,
                                                color = textPrimary,
                                                maxLines = 1,
                                                overflow = TextOverflow.Ellipsis
                                            )
                                            if (tx.keterangan.isNotBlank()) {
                                                Text(
                                                    text = tx.keterangan,
                                                    fontSize = 11.sp,
                                                    color = textSecondary,
                                                    maxLines = 2,
                                                    overflow = TextOverflow.Ellipsis
                                                )
                                            }
                                        }

                                        // Amount & Time
                                        Column(horizontalAlignment = Alignment.End) {
                                            Text(
                                                text = (if (isMasuk) "+" else "-") + Formatters.formatRupiah(tx.nominal),
                                                fontWeight = FontWeight.Bold,
                                                fontSize = 13.sp,
                                                color = if (isMasuk) StitchTertiaryDark else ApexRedDark
                                            )
                                            Text(
                                                text = tx.tanggal,
                                                fontSize = 10.sp,
                                                color = textSecondary
                                            )
                                        }
                                    }

                                    // Bottom row: Badges & Actions
                                    Spacer(modifier = Modifier.height(8.dp))
                                    Row(
                                        modifier = Modifier.fillMaxWidth(),
                                        horizontalArrangement = Arrangement.SpaceBetween,
                                        verticalAlignment = Alignment.CenterVertically
                                    ) {
                                        Row(
                                            horizontalArrangement = Arrangement.spacedBy(6.dp),
                                            verticalAlignment = Alignment.CenterVertically
                                        ) {
                                            // Account pill
                                            val accountLabel = tx.sumberDana ?: tx.metodePembayaran
                                            Surface(
                                                shape = RoundedCornerShape(4.dp),
                                                color = subCardBg
                                            ) {
                                                Row(
                                                    modifier = Modifier.padding(horizontal = 6.dp, vertical = 2.dp),
                                                    verticalAlignment = Alignment.CenterVertically
                                                ) {
                                                    Icon(Icons.Default.AccountBalance, contentDescription = null, tint = textSecondary, modifier = Modifier.size(11.dp))
                                                    Spacer(modifier = Modifier.width(3.dp))
                                                    Text(accountLabel, fontSize = 10.sp, color = textSecondary)
                                                }
                                            }

                                            // Category / Invoice pill
                                            if (isFromInvoice) {
                                                Surface(
                                                    shape = RoundedCornerShape(4.dp),
                                                    color = Color(0xFFEFF6FF)
                                                ) {
                                                    Text("Invoice #${tx.invoiceId}", fontSize = 9.sp, fontWeight = FontWeight.Bold, color = Color(0xFF1D4ED8), modifier = Modifier.padding(horizontal = 5.dp, vertical = 2.dp))
                                                }
                                            } else {
                                                Surface(
                                                    shape = RoundedCornerShape(4.dp),
                                                    color = StitchTertiaryContainer
                                                ) {
                                                    Text("Terverifikasi", fontSize = 9.sp, fontWeight = FontWeight.Bold, color = StitchTertiaryDark, modifier = Modifier.padding(horizontal = 5.dp, vertical = 2.dp))
                                                }
                                            }
                                        }

                                        // Delete action for manual entries
                                        if (!isFromInvoice) {
                                            IconButton(
                                                onClick = {
                                                    viewModel.deleteTransaction(
                                                        tx = tx,
                                                        onSuccess = { Toast.makeText(context, "Transaksi dihapus", Toast.LENGTH_SHORT).show() },
                                                        onError = { Toast.makeText(context, it, Toast.LENGTH_SHORT).show() }
                                                    )
                                                },
                                                modifier = Modifier.size(24.dp)
                                            ) {
                                                Icon(Icons.Default.DeleteOutline, contentDescription = "Hapus", tint = textSecondary, modifier = Modifier.size(15.dp))
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}

    // Modal Add Cash Transaction Sheet
    if (showAddCashSheet) {
        AddCashTransactionSheet(
            viewModel = viewModel,
            initialTipe = addCashInitialTipe,
            onDismiss = { showAddCashSheet = false },
            onSuccess = { showAddCashSheet = false }
        )
    }

    // Modal Bank Transfer Dialog
    if (showTransferDialog) {
        BankTransferDialog(
            viewModel = viewModel,
            onDismiss = { showTransferDialog = false },
            onSuccess = { showTransferDialog = false }
        )
    }

    // Modal Fullscreen Preview Bukti Transfer
    if (previewReceiptPath != null) {
        com.gudangku.admin.ui.components.FullScreenImageViewer(
            model = com.gudangku.admin.ui.components.resolveImageModel(previewReceiptPath),
            title = "Foto Bukti Transaksi",
            onDismiss = { previewReceiptPath = null }
        )
    }

    // Dialog Ubah Saldo Awal (Modal Awal Kas)
    if (showInitialBalanceDialog) {
        var newSaldoStr by remember { mutableStateOf(if (saldoAwalTampil > 0) Formatters.formatInputRibuan(saldoAwalTampil.toLong().toString()) else "") }
        val newSaldo = Formatters.parseInputRibuan(newSaldoStr)
        val selisih = newSaldo - saldoAwalTampil

        Dialog(onDismissRequest = { showInitialBalanceDialog = false }) {
            Surface(
                shape = RoundedCornerShape(16.dp),
                color = cardBg,
                border = androidx.compose.foundation.BorderStroke(1.dp, borderCol),
                modifier = Modifier.fillMaxWidth()
            ) {
                Column(modifier = Modifier.padding(20.dp)) {
                    // Header
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Box(
                            modifier = Modifier
                                .size(40.dp)
                                .clip(RoundedCornerShape(10.dp))
                                .background(ApexRedContainer),
                            contentAlignment = Alignment.Center
                        ) {
                            Icon(Icons.Default.Savings, contentDescription = null, tint = ApexRed, modifier = Modifier.size(22.dp))
                        }
                        Spacer(modifier = Modifier.width(12.dp))
                        Column(modifier = Modifier.weight(1f)) {
                            Text("Modal Awal Kas", fontSize = 16.sp, fontWeight = FontWeight.Bold, color = textPrimary)
                            Text("Saldo pembuka kas operasional gudang", fontSize = 11.sp, color = textSecondary)
                        }
                    }

                    Spacer(modifier = Modifier.height(16.dp))

                    // Modal saat ini
                    Surface(
                        shape = RoundedCornerShape(10.dp),
                        color = subCardBg,
                        border = androidx.compose.foundation.BorderStroke(1.dp, borderCol),
                        modifier = Modifier.fillMaxWidth()
                    ) {
                        Row(
                            modifier = Modifier.padding(horizontal = 12.dp, vertical = 10.dp),
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Icon(Icons.Default.LockClock, contentDescription = null, tint = textSecondary, modifier = Modifier.size(16.dp))
                            Spacer(modifier = Modifier.width(8.dp))
                            Text("Modal saat ini", fontSize = 12.sp, color = textSecondary, modifier = Modifier.weight(1f))
                            Text(Formatters.formatRupiah(saldoAwalTampil), fontSize = 13.sp, fontWeight = FontWeight.Bold, color = textPrimary)
                        }
                    }

                    Spacer(modifier = Modifier.height(14.dp))

                    Text("NOMINAL MODAL BARU", fontSize = 10.sp, fontWeight = FontWeight.Bold, color = textSecondary, letterSpacing = 0.5.sp)
                    Spacer(modifier = Modifier.height(6.dp))
                    OutlinedTextField(
                        value = newSaldoStr,
                        onValueChange = { newSaldoStr = Formatters.formatInputRibuan(it) },
                        placeholder = { Text("0", color = textSecondary) },
                        prefix = { Text("Rp ", fontWeight = FontWeight.Bold, color = textPrimary) },
                        textStyle = androidx.compose.ui.text.TextStyle(fontSize = 16.sp, fontWeight = FontWeight.Bold, color = textPrimary),
                        keyboardOptions = androidx.compose.foundation.text.KeyboardOptions(keyboardType = androidx.compose.ui.text.input.KeyboardType.Number),
                        singleLine = true,
                        shape = RoundedCornerShape(10.dp),
                        colors = OutlinedTextFieldDefaults.colors(
                            focusedBorderColor = ApexRed,
                            unfocusedBorderColor = borderCol,
                            cursorColor = ApexRed
                        ),
                        supportingText = {
                            Text(
                                text = if (newSaldoStr.isBlank()) "Masukkan nominal dalam rupiah"
                                else Formatters.formatRupiah(newSaldo),
                                fontSize = 11.sp,
                                color = textSecondary
                            )
                        },
                        modifier = Modifier.fillMaxWidth()
                    )

                    // Nominal cepat
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.spacedBy(6.dp)
                    ) {
                        listOf(1_000_000L to "1 Jt", 5_000_000L to "5 Jt", 10_000_000L to "10 Jt", 25_000_000L to "25 Jt").forEach { (v, label) ->
                            val isSel = newSaldo == v.toDouble()
                            Surface(
                                shape = RoundedCornerShape(8.dp),
                                color = if (isSel) ApexRed else cardBg,
                                border = androidx.compose.foundation.BorderStroke(1.dp, if (isSel) ApexRed else borderCol),
                                modifier = Modifier
                                    .weight(1f)
                                    .height(34.dp)
                                    .clip(RoundedCornerShape(8.dp))
                                    .clickable { newSaldoStr = Formatters.formatInputRibuan(v.toString()) }
                            ) {
                                Box(contentAlignment = Alignment.Center) {
                                    Text(label, fontSize = 11.sp, fontWeight = FontWeight.SemiBold, color = if (isSel) Color.White else textPrimary)
                                }
                            }
                        }
                    }

                    if (newSaldoStr.isNotBlank() && selisih != 0.0) {
                        Spacer(modifier = Modifier.height(12.dp))
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Icon(
                                if (selisih > 0) Icons.Default.TrendingUp else Icons.Default.TrendingDown,
                                contentDescription = null,
                                tint = if (selisih > 0) StitchTertiaryDark else ApexRed,
                                modifier = Modifier.size(15.dp)
                            )
                            Spacer(modifier = Modifier.width(6.dp))
                            Text(
                                text = "Saldo berjalan akan ${if (selisih > 0) "bertambah" else "berkurang"} ${Formatters.formatRupiah(kotlin.math.abs(selisih))}",
                                fontSize = 11.sp,
                                color = if (selisih > 0) StitchTertiaryDark else ApexRed
                            )
                        }
                    }

                    Spacer(modifier = Modifier.height(20.dp))

                    // Aksi: dua tombol sama lebar & tinggi agar simetris
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.spacedBy(10.dp)
                    ) {
                        OutlinedButton(
                            onClick = { showInitialBalanceDialog = false },
                            modifier = Modifier.weight(1f).height(46.dp),
                            shape = RoundedCornerShape(10.dp),
                            border = androidx.compose.foundation.BorderStroke(1.dp, borderCol),
                            colors = ButtonDefaults.outlinedButtonColors(contentColor = textPrimary)
                        ) {
                            Text("Batal", fontWeight = FontWeight.SemiBold, fontSize = 13.sp)
                        }
                        Button(
                            onClick = {
                                viewModel.setInitialBalance(newSaldo, Formatters.getCurrentDateStr())
                                showInitialBalanceDialog = false
                                Toast.makeText(context, "Modal awal disimpan", Toast.LENGTH_SHORT).show()
                            },
                            enabled = newSaldoStr.isNotBlank(),
                            modifier = Modifier.weight(1f).height(46.dp),
                            shape = RoundedCornerShape(10.dp),
                            colors = ButtonDefaults.buttonColors(containerColor = ApexRed)
                        ) {
                            Icon(Icons.Default.Check, contentDescription = null, modifier = Modifier.size(16.dp))
                            Spacer(modifier = Modifier.width(6.dp))
                            Text("Simpan", fontWeight = FontWeight.Bold, fontSize = 13.sp)
                        }
                    }
                }
            }
        }
    }

    // Modal Pilihan Periode Ekspor Excel
    if (showExportPeriodDialog) {
        com.gudangku.admin.ui.components.ExcelExportPeriodDialog(
            onDismiss = { showExportPeriodDialog = false },
            onExport = { startDate, endDate, labelPeriode ->
                showExportPeriodDialog = false
                try {
                    val file = viewModel.exportCashflowExcelWithRange(
                        context = context,
                        startDate = startDate,
                        endDate = endDate,
                        labelPeriode = labelPeriode
                    )
                    shareExcelFile(context, file)
                } catch (e: Exception) {
                    Toast.makeText(context, "Gagal ekspor: ${e.message}", Toast.LENGTH_SHORT).show()
                }
            }
        )
    }
}

private fun shareExcelFile(context: android.content.Context, file: File) {
    val uri = FileProvider.getUriForFile(context, "${context.packageName}.provider", file)
    val intent = Intent(Intent.ACTION_SEND).apply {
        type = "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet"
        putExtra(Intent.EXTRA_STREAM, uri)
        addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
    }
    context.startActivity(Intent.createChooser(intent, "Bagikan Laporan Kas Excel"))
}

// TAB 2: HUTANG & PIUTANG (STITCH EDITION)
// =========================================================================

@Composable
fun HutangPiutangSection(
    viewModel: CashflowViewModel,
    modifier: Modifier = Modifier
) {
    val context = LocalContext.current
    val items by viewModel.allHutangPiutang.collectAsState()
    val isDark = MaterialTheme.colorScheme.background.red < 0.5f
    val cardBg = if (isDark) CardDark else Color.White
    val subCardBg = if (isDark) CardDarkElevated else SurfaceContainerLow
    val borderCol = if (isDark) BorderDark else BorderLight
    val textPrimary = MaterialTheme.colorScheme.onBackground
    val textSecondary = if (isDark) TextSecondary else TextSecondaryLight

    var isARMode by remember { mutableStateOf(true) } // true: Piutang Pelanggan (AR), false: Hutang Supplier (AP)
    var selectedFilterPill by remember { mutableStateOf("Semua") } // Semua, Overdue, Belum Lunas
    var searchQuery by remember { mutableStateOf("") }
    var showAddDialog by remember { mutableStateOf(false) }
    var showHpGenerator by remember { mutableStateOf(false) }
    val waScope = rememberCoroutineScope()
    var pelunasanItem by remember { mutableStateOf<HutangPiutangEntity?>(null) }
    var lengkapiFakturItem by remember { mutableStateOf<HutangPiutangEntity?>(null) }

    val piutangList = items.filter { it.tipe.equals("PIUTANG", ignoreCase = true) }
    val hutangList = items.filter { it.tipe.equals("HUTANG", ignoreCase = true) }

    val currentModeList = if (isARMode) piutangList else hutangList
    val totalOutstanding = currentModeList.filter { it.status.equals("Belum Lunas", ignoreCase = true) }.sumOf { it.nominal }

    val filteredList = currentModeList.filter { item ->
        val matchQuery = searchQuery.isBlank() ||
                item.pihak.contains(searchQuery, ignoreCase = true) ||
                item.keterangan.contains(searchQuery, ignoreCase = true)

        val matchFilter = when (selectedFilterPill) {
            "Belum Lunas" -> item.status.equals("Belum Lunas", ignoreCase = true)
            "Overdue" -> item.status.equals("Belum Lunas", ignoreCase = true) && !item.jatuhTempo.isNullOrBlank()
            else -> true
        }

        matchQuery && matchFilter
    }

    LazyColumn(
        modifier = modifier.padding(horizontal = 16.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp),
        contentPadding = PaddingValues(top = 12.dp, bottom = 85.dp)
    ) {
        // 0. Tagihan di luar pesanan (generator invoice HP -> PDF + tercatat di buku hutang piutang)
        item {
            OutlinedButton(
                onClick = { showHpGenerator = true },
                modifier = Modifier.fillMaxWidth().height(44.dp),
                shape = RoundedCornerShape(10.dp),
                border = androidx.compose.foundation.BorderStroke(1.dp, ApexRed.copy(alpha = 0.6f)),
                colors = ButtonDefaults.outlinedButtonColors(contentColor = ApexRed)
            ) {
                Icon(Icons.Default.ReceiptLong, contentDescription = null, modifier = Modifier.size(16.dp))
                Spacer(modifier = Modifier.width(6.dp))
                Text("Buat Tagihan / Invoice Manual (PDF)", fontSize = 12.sp, fontWeight = FontWeight.Bold)
            }
        }

        // 1. Dual Sub-Tab Switcher (AR vs AP Ledger)
        item {
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(12.dp))
                    .background(subCardBg)
                    .padding(4.dp),
                horizontalArrangement = Arrangement.spacedBy(4.dp)
            ) {
                // Tab Piutang (AR)
                Surface(
                    shape = RoundedCornerShape(10.dp),
                    color = if (isARMode) cardBg else Color.Transparent,
                    shadowElevation = if (isARMode) 1.dp else 0.dp,
                    modifier = Modifier.weight(1f).clickable { isARMode = true }
                ) {
                    Column(
                        modifier = Modifier.padding(vertical = 8.dp, horizontal = 10.dp),
                        horizontalAlignment = Alignment.CenterHorizontally
                    ) {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Icon(
                                Icons.Default.CallReceived,
                                contentDescription = null,
                                tint = if (isARMode) ApexRed else textSecondary,
                                modifier = Modifier.size(16.dp)
                            )
                            Spacer(modifier = Modifier.width(4.dp))
                            Text(
                                "Piutang Pelanggan",
                                fontSize = 11.sp,
                                fontWeight = if (isARMode) FontWeight.Bold else FontWeight.Medium,
                                color = if (isARMode) ApexRed else textSecondary
                            )
                        }
                        Text(
                            "${piutangList.size} Faktur • ${Formatters.formatRupiah(piutangList.sumOf { it.nominal })}",
                            fontSize = 9.sp,
                            color = textSecondary,
                            maxLines = 1
                        )
                    }
                }

                // Tab Hutang (AP)
                Surface(
                    shape = RoundedCornerShape(10.dp),
                    color = if (!isARMode) cardBg else Color.Transparent,
                    shadowElevation = if (!isARMode) 1.dp else 0.dp,
                    modifier = Modifier.weight(1f).clickable { isARMode = false }
                ) {
                    Column(
                        modifier = Modifier.padding(vertical = 8.dp, horizontal = 10.dp),
                        horizontalAlignment = Alignment.CenterHorizontally
                    ) {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Icon(
                                Icons.Default.CallMade,
                                contentDescription = null,
                                tint = if (!isARMode) ApexRed else textSecondary,
                                modifier = Modifier.size(16.dp)
                            )
                            Spacer(modifier = Modifier.width(4.dp))
                            Text(
                                "Hutang Supplier",
                                fontSize = 11.sp,
                                fontWeight = if (!isARMode) FontWeight.Bold else FontWeight.Medium,
                                color = if (!isARMode) ApexRed else textSecondary
                            )
                        }
                        Text(
                            "${hutangList.size} Tagihan • ${Formatters.formatRupiah(hutangList.sumOf { it.nominal })}",
                            fontSize = 9.sp,
                            color = textSecondary,
                            maxLines = 1
                        )
                    }
                }
            }
        }

        // 2. Primary KPI Highlights Card
        item {
            Card(
                colors = CardDefaults.cardColors(containerColor = cardBg),
                shape = RoundedCornerShape(12.dp),
                border = androidx.compose.foundation.BorderStroke(1.dp, borderCol),
                modifier = Modifier.fillMaxWidth()
            ) {
                Column(modifier = Modifier.padding(12.dp)) {
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.SpaceBetween,
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Surface(
                                shape = RoundedCornerShape(6.dp),
                                color = ApexRedContainer,
                                modifier = Modifier.size(28.dp)
                            ) {
                                Box(contentAlignment = Alignment.Center) {
                                    Icon(
                                        if (isARMode) Icons.Default.AccountBalanceWallet else Icons.Default.PendingActions,
                                        contentDescription = null,
                                        tint = ApexRedDark,
                                        modifier = Modifier.size(15.dp)
                                    )
                                }
                            }
                            Spacer(modifier = Modifier.width(8.dp))
                            Text(
                                if (isARMode) "Total Tagihan Belum Lunas" else "Total Hutang Belum Dibayar",
                                fontSize = 11.sp,
                                fontWeight = FontWeight.Bold,
                                color = textSecondary
                            )
                        }
                        Surface(
                            shape = RoundedCornerShape(10.dp),
                            color = subCardBg
                        ) {
                            Text(
                                "${currentModeList.count { it.status.equals("Belum Lunas", ignoreCase = true) }} Transaksi",
                                fontSize = 10.sp,
                                fontWeight = FontWeight.Bold,
                                color = textSecondary,
                                modifier = Modifier.padding(horizontal = 7.dp, vertical = 2.dp)
                            )
                        }
                    }

                    Spacer(modifier = Modifier.height(6.dp))

                    Text(
                        text = Formatters.formatRupiah(totalOutstanding),
                        fontSize = 18.sp,
                        fontWeight = FontWeight.Bold,
                        color = textPrimary
                    )
                    Text(
                        text = if (isARMode) "Monitoring piutang aktif berjalan" else "Kewajiban tempo supplier bahan baku",
                        fontSize = 10.5.sp,
                        color = textSecondary
                    )
                }
            }
        }

        // 2b. 2 Column Breakdown: Urgent Overdue & Upcoming 7 Days (Simetris & Rapi)
        item {
            val overdueList = currentModeList.filter { it.status.equals("Belum Lunas", ignoreCase = true) && !it.jatuhTempo.isNullOrBlank() }
            val overdueTotal = overdueList.sumOf { it.nominal }
            val upcomingList = currentModeList.filter { it.status.equals("Belum Lunas", ignoreCase = true) }
            val upcomingTotal = upcomingList.sumOf { it.nominal }

            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .height(IntrinsicSize.Max),
                horizontalArrangement = Arrangement.spacedBy(8.dp)
            ) {
                // Urgent Overdue Card (Simetris)
                Card(
                    colors = CardDefaults.cardColors(containerColor = cardBg),
                    shape = RoundedCornerShape(12.dp),
                    border = androidx.compose.foundation.BorderStroke(1.dp, if (overdueList.isNotEmpty()) ApexRed.copy(alpha = 0.5f) else borderCol),
                    modifier = Modifier.weight(1f).fillMaxHeight()
                ) {
                    Column(
                        modifier = Modifier.padding(10.dp),
                        verticalArrangement = Arrangement.SpaceBetween
                    ) {
                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            horizontalArrangement = Arrangement.SpaceBetween,
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Row(verticalAlignment = Alignment.CenterVertically) {
                                Icon(Icons.Default.Warning, contentDescription = null, tint = ApexRed, modifier = Modifier.size(14.dp))
                                Spacer(modifier = Modifier.width(4.dp))
                                Text("Overdue", fontSize = 11.sp, fontWeight = FontWeight.Bold, color = ApexRed)
                            }
                            if (overdueList.isNotEmpty()) {
                                Box(modifier = Modifier.size(6.dp).background(ApexRed, CircleShape))
                            }
                        }
                        Spacer(modifier = Modifier.height(6.dp))
                        Column {
                            Text(
                                text = Formatters.formatRupiah(overdueTotal),
                                fontSize = 14.sp,
                                fontWeight = FontWeight.Bold,
                                color = if (overdueList.isNotEmpty()) ApexRed else textPrimary,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis
                            )
                            Text(
                                text = "${overdueList.size} ${if (isARMode) "Customer Lewat" else "Supplier Lewat"}",
                                fontSize = 10.sp,
                                color = textSecondary
                            )
                        }
                    }
                }

                // Tempo 7 Hari Card (Simetris)
                Card(
                    colors = CardDefaults.cardColors(containerColor = cardBg),
                    shape = RoundedCornerShape(12.dp),
                    border = androidx.compose.foundation.BorderStroke(1.dp, borderCol),
                    modifier = Modifier.weight(1f).fillMaxHeight()
                ) {
                    Column(
                        modifier = Modifier.padding(10.dp),
                        verticalArrangement = Arrangement.SpaceBetween
                    ) {
                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            horizontalArrangement = Arrangement.SpaceBetween,
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Row(verticalAlignment = Alignment.CenterVertically) {
                                Icon(Icons.Default.Schedule, contentDescription = null, tint = StitchTertiaryDark, modifier = Modifier.size(14.dp))
                                Spacer(modifier = Modifier.width(4.dp))
                                Text("Tempo 7 Hari", fontSize = 11.sp, fontWeight = FontWeight.Bold, color = textPrimary)
                            }
                        }
                        Spacer(modifier = Modifier.height(6.dp))
                        Column {
                            Text(
                                text = Formatters.formatRupiah(upcomingTotal),
                                fontSize = 14.sp,
                                fontWeight = FontWeight.Bold,
                                color = textPrimary,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis
                            )
                            Text(
                                text = "${upcomingList.size} ${if (isARMode) "Customer Dekat" else "Supplier Dekat"}",
                                fontSize = 10.sp,
                                color = textSecondary
                            )
                        }
                    }
                }
            }
        }

        // 3. Search and Action Strip (Simetris & Rapi)
        item {
            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.spacedBy(8.dp),
                verticalAlignment = Alignment.CenterVertically
            ) {
                OutlinedTextField(
                    value = searchQuery,
                    onValueChange = { searchQuery = it },
                    placeholder = { Text("Cari pihak, invoice...", fontSize = 12.sp) },
                    leadingIcon = { Icon(Icons.Default.Search, contentDescription = null, tint = textSecondary, modifier = Modifier.size(18.dp)) },
                    trailingIcon = {
                        if (searchQuery.isNotBlank()) {
                            IconButton(onClick = { searchQuery = "" }, modifier = Modifier.size(24.dp)) {
                                Icon(Icons.Default.Close, contentDescription = "Hapus", tint = textSecondary, modifier = Modifier.size(16.dp))
                            }
                        }
                    },
                    singleLine = true,
                    shape = RoundedCornerShape(10.dp),
                    colors = OutlinedTextFieldDefaults.colors(
                        focusedBorderColor = ApexRed,
                        unfocusedBorderColor = borderCol,
                        focusedContainerColor = cardBg,
                        unfocusedContainerColor = cardBg
                    ),
                    modifier = Modifier
                        .weight(1f)
                        .height(48.dp)
                )

                Button(
                    onClick = { showAddDialog = true },
                    shape = RoundedCornerShape(10.dp),
                    colors = ButtonDefaults.buttonColors(containerColor = ApexRed),
                    contentPadding = PaddingValues(horizontal = 14.dp),
                    modifier = Modifier.height(48.dp)
                ) {
                    Icon(Icons.Default.Add, contentDescription = null, tint = Color.White, modifier = Modifier.size(16.dp))
                    Spacer(modifier = Modifier.width(4.dp))
                    Text("Catat Baru", fontSize = 12.sp, fontWeight = FontWeight.Bold, color = Color.White)
                }
            }
        }

        // 4. Filter Pills
        item {
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .horizontalScroll(rememberScrollState()),
                horizontalArrangement = Arrangement.spacedBy(6.dp)
            ) {
                listOf("Semua", "Belum Lunas", "Overdue").forEach { pill ->
                    val isSel = selectedFilterPill == pill
                    Surface(
                        shape = RoundedCornerShape(20.dp),
                        color = if (isSel) ApexRed else cardBg,
                        border = if (isSel) null else androidx.compose.foundation.BorderStroke(1.dp, borderCol),
                        modifier = Modifier.clickable { selectedFilterPill = pill }
                    ) {
                        Text(
                            text = pill,
                            fontSize = 11.sp,
                            fontWeight = if (isSel) FontWeight.Bold else FontWeight.Normal,
                            color = if (isSel) Color.White else textPrimary,
                            modifier = Modifier.padding(horizontal = 12.dp, vertical = 6.dp)
                        )
                    }
                }
            }
        }

        // 5. Interactive Ledger List Items
        if (filteredList.isEmpty()) {
            item {
                Card(
                    colors = CardDefaults.cardColors(containerColor = cardBg),
                    shape = RoundedCornerShape(12.dp),
                    modifier = Modifier.fillMaxWidth().padding(vertical = 20.dp)
                ) {
                    Column(
                        modifier = Modifier.fillMaxWidth().padding(24.dp),
                        horizontalAlignment = Alignment.CenterHorizontally
                    ) {
                        Icon(Icons.Default.Assignment, contentDescription = null, tint = textSecondary, modifier = Modifier.size(40.dp))
                        Spacer(modifier = Modifier.height(8.dp))
                        Text(
                            if (isARMode) "Belum ada catatan Piutang Pelanggan" else "Belum ada catatan Hutang Supplier",
                            color = textSecondary,
                            fontSize = 13.sp
                        )
                    }
                }
            }
        } else {
            items(filteredList, key = { it.id }) { item ->
                val isLunas = item.status.equals("Lunas", ignoreCase = true)

                Card(
                    colors = CardDefaults.cardColors(containerColor = cardBg),
                    shape = RoundedCornerShape(12.dp),
                    border = androidx.compose.foundation.BorderStroke(1.dp, borderCol),
                    modifier = Modifier.fillMaxWidth()
                ) {
                    Column(modifier = Modifier.padding(14.dp)) {
                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            horizontalArrangement = Arrangement.SpaceBetween,
                            verticalAlignment = Alignment.Top
                        ) {
                            Column(modifier = Modifier.weight(1f)) {
                                Row(verticalAlignment = Alignment.CenterVertically) {
                                    Text(
                                        text = item.pihak,
                                        fontWeight = FontWeight.Bold,
                                        fontSize = 14.sp,
                                        color = textPrimary
                                    )
                                    Spacer(modifier = Modifier.width(6.dp))
                                    Surface(
                                        shape = RoundedCornerShape(4.dp),
                                        color = if (isARMode) Color(0xFFEFF6FF) else Color(0xFFFEF3C7)
                                    ) {
                                        Text(
                                            text = if (isARMode) "B2B" else "VENDOR",
                                            fontSize = 9.sp,
                                            fontWeight = FontWeight.Bold,
                                            color = if (isARMode) Color(0xFF1D4ED8) else Color(0xFFB45309),
                                            modifier = Modifier.padding(horizontal = 5.dp, vertical = 2.dp)
                                        )
                                    }
                                }
                                if (item.keterangan.isNotBlank()) {
                                    Text(
                                        text = item.keterangan,
                                        fontSize = 11.sp,
                                        color = textSecondary,
                                        maxLines = 2,
                                        overflow = TextOverflow.Ellipsis
                                    )
                                }
                            }

                            Surface(
                                shape = RoundedCornerShape(12.dp),
                                color = if (isLunas) StitchTertiaryContainer else ApexRedContainer
                            ) {
                                Text(
                                    text = if (isLunas) "LUNAS" else "BELUM LUNAS",
                                    fontSize = 9.sp,
                                    fontWeight = FontWeight.Bold,
                                    color = if (isLunas) StitchTertiaryDark else ApexRedDark,
                                    modifier = Modifier.padding(horizontal = 8.dp, vertical = 3.dp)
                                )
                            }
                        }

                        Spacer(modifier = Modifier.height(10.dp))

                        // Financial Detail & Due Date Row
                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            horizontalArrangement = Arrangement.SpaceBetween,
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Column {
                                Text("Nominal", fontSize = 10.sp, color = textSecondary)
                                Text(
                                    text = Formatters.formatRupiah(item.nominal),
                                    fontSize = 14.sp,
                                    fontWeight = FontWeight.Bold,
                                    color = if (isLunas) StitchTertiaryDark else ApexRedDark
                                )
                            }

                            Column(horizontalAlignment = Alignment.End) {
                                Text("Jatuh Tempo", fontSize = 10.sp, color = textSecondary)
                                Text(
                                    text = item.jatuhTempo ?: item.tanggal,
                                    fontSize = 11.sp,
                                    fontWeight = FontWeight.SemiBold,
                                    color = textPrimary
                                )
                            }
                        }

                        Spacer(modifier = Modifier.height(10.dp))

                        if (item.statusFaktur == "MENUNGGU") {
                            MenungguFakturBanner { lengkapiFakturItem = item }
                            Spacer(modifier = Modifier.height(8.dp))
                        }

                        // Action Buttons: Pelunasan & WA
                        Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                            Button(
                                onClick = { if (isLunas) viewModel.toggleHutangPiutangStatus(item.id, false) else pelunasanItem = item },
                                modifier = Modifier.weight(1f).height(36.dp),
                                colors = ButtonDefaults.buttonColors(
                                    containerColor = if (isLunas) subCardBg else ApexRed,
                                    contentColor = if (isLunas) textPrimary else Color.White
                                ),
                                shape = RoundedCornerShape(8.dp)
                            ) {
                                Icon(
                                    if (isLunas) Icons.Default.Close else Icons.Default.Check,
                                    contentDescription = null,
                                    modifier = Modifier.size(14.dp)
                                )
                                Spacer(modifier = Modifier.width(4.dp))
                                Text(if (isLunas) "Tandai Belum" else "Catat Pelunasan", fontSize = 11.sp, fontWeight = FontWeight.Bold)
                            }

                            OutlinedButton(
                                onClick = {
                                    waScope.launch {
                                        val nomor = viewModel.nomorWa(item)
                                        // Piutang: pengingat bayar + rekening Utama; hutang: cukup buka chat vendor
                                        val pesan = if (isARMode) com.gudangku.admin.utils.PengingatTagihan.pesanPengingat(
                                            pihak = item.pihak,
                                            keterangan = item.keterangan,
                                            sisa = item.nominal,
                                            jatuhTempo = item.jatuhTempo,
                                            hariIni = Formatters.getCurrentDateStr(),
                                            rekening = com.gudangku.admin.utils.PengingatTagihan.rekeningUtama(context)
                                        ) else ""
                                        runCatching {
                                            context.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse("https://wa.me/$nomor?text=" + Uri.encode(pesan))))
                                        }
                                    }
                                },
                                modifier = Modifier.weight(0.8f).height(36.dp),
                                shape = RoundedCornerShape(8.dp)
                            ) {
                                Icon(Icons.Default.Chat, contentDescription = null, tint = StitchTertiaryDark, modifier = Modifier.size(14.dp))
                                Spacer(modifier = Modifier.width(4.dp))
                                Text(if (isARMode) "Ingatkan WA" else "Chat WA", fontSize = 11.sp, color = textPrimary)
                            }

                            IconButton(
                                onClick = { viewModel.deleteHutangPiutang(item.id) },
                                modifier = Modifier.size(36.dp)
                            ) {
                                Icon(Icons.Default.DeleteOutline, contentDescription = "Hapus", tint = ApexRed, modifier = Modifier.size(16.dp))
                            }
                        }
                    }
                }
            }
        }
    }

    lengkapiFakturItem?.let { target ->
        LengkapiFakturDialog(
            item = target,
            onDismiss = { lengkapiFakturItem = null },
            onSave = { nomor, tanggal, biaya, potongan ->
                viewModel.completeSupplierInvoice(target, nomor, tanggal, biaya, potongan) { lengkapiFakturItem = null }
            }
        )
    }

    if (showHpGenerator) {
        HpInvoiceGeneratorDialog(
            initialItem = null,
            onDismiss = { showHpGenerator = false },
            onSaveToLedger = { tipe, pihak, nominal, tanggal, jatuhTempo, keterangan, _ ->
                viewModel.saveHutangPiutang(
                    tipe = tipe,
                    pihak = pihak,
                    keterangan = keterangan,
                    nominal = nominal,
                    tanggal = tanggal,
                    jatuhTempo = jatuhTempo,
                    onSuccess = {
                        Toast.makeText(context, "Tagihan tersimpan ke buku Hutang Piutang!", Toast.LENGTH_SHORT).show()
                    }
                )
            }
        )
    }

    pelunasanItem?.let { target ->
        PelunasanDialog(
            item = target,
            onDismiss = { pelunasanItem = null },
            onSave = { jumlah, rekening, bukti ->
                viewModel.recordPelunasan(target, jumlah, rekening, bukti) { pelunasanItem = null }
            }
        )
    }

    if (showAddDialog) {
        AddHutangPiutangDialog(
            initialIsAR = isARMode,
            onDismiss = { showAddDialog = false },
            onSave = { pihak, nominal, tgl, jt, ket, dpNominal, sumberRekening, noFaktur, lampiranUri ->
                val fullKeterangan = buildString {
                    append(ket)
                    if (noFaktur.isNotBlank()) append(" (Faktur: $noFaktur)")
                    if (dpNominal > 0) append(" [DP: ${Formatters.formatCurrency(dpNominal)} via $sumberRekening]")
                }
                viewModel.saveHutangPiutang(
                    tipe = if (isARMode) "PIUTANG" else "HUTANG",
                    pihak = pihak,
                    keterangan = fullKeterangan,
                    nominal = nominal,
                    tanggal = tgl,
                    jatuhTempo = jt,
                    dpNominal = dpNominal,
                    dpRekening = sumberRekening ?: "BCA",
                    onSuccess = {
                        Toast.makeText(context, "Berhasil mencatat tagihan!", Toast.LENGTH_SHORT).show()
                    }
                )
                showAddDialog = false
            }
        )
    }
}
