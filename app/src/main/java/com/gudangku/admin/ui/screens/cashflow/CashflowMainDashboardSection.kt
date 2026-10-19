package com.gudangku.admin.ui.screens.cashflow

import android.content.Intent
import android.widget.Toast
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
import com.gudangku.admin.data.local.entities.CashflowTransactionEntity
import com.gudangku.admin.data.local.entities.HutangPiutangEntity
import com.gudangku.admin.ui.theme.*
import com.gudangku.admin.utils.Formatters
import java.util.Calendar

@Composable
fun CashflowMainDashboardSection(
    viewModel: CashflowViewModel,
    allTransactions: List<CashflowTransactionEntity>,
    runningTotal: Double,
    saldoAwal: Double,
    totalKasMasuk: Double,
    totalKasKeluar: Double,
    inflowCount: Int,
    outflowCount: Int,
    onOpenAddCash: (String) -> Unit,
    onOpenTransfer: () -> Unit,
    onOpenFullJournal: () -> Unit,
    modifier: Modifier = Modifier
) {
    val context = LocalContext.current
    val isDark = MaterialTheme.colorScheme.background.red < 0.5f

    val cardBg = if (isDark) CardDark else Color.White
    val subCardBg = if (isDark) CardDarkElevated else SurfaceContainerLow
    val borderCol = if (isDark) BorderDark else BorderLight
    val textPrimary = MaterialTheme.colorScheme.onBackground
    val textSecondary = if (isDark) TextSecondary else TextSecondaryLight

    val allHutangPiutang by viewModel.allHutangPiutang.collectAsState()
    var pelunasanItem by remember { mutableStateOf<HutangPiutangEntity?>(null) }

    val totalAR = remember(allHutangPiutang) {
        allHutangPiutang.filter { it.tipe.equals("PIUTANG", ignoreCase = true) && it.status.equals("Belum Lunas", ignoreCase = true) }.sumOf { it.nominal }
    }
    val totalAP = remember(allHutangPiutang) {
        allHutangPiutang.filter { it.tipe.equals("HUTANG", ignoreCase = true) && it.status.equals("Belum Lunas", ignoreCase = true) }.sumOf { it.nominal }
    }

    val overdueARList = remember(allHutangPiutang) {
        allHutangPiutang.filter { it.tipe.equals("PIUTANG", ignoreCase = true) && it.status.equals("Belum Lunas", ignoreCase = true) && !it.jatuhTempo.isNullOrBlank() }
    }
    val overdueARTotal = remember(overdueARList) { overdueARList.sumOf { it.nominal } }
    val topOverdueClient = remember(overdueARList) { overdueARList.maxByOrNull { it.nominal } }

    val netCashflow = totalKasMasuk - totalKasKeluar
    val isSurplus = netCashflow >= 0

    // Filter chip for recent transactions
    var selectedTxFilter by remember { mutableStateOf("Semua") }

    val filteredRecentTx = remember(allTransactions, selectedTxFilter) {
        val list = when (selectedTxFilter) {
            "Kas Masuk" -> allTransactions.filter { it.tipe.equals("MASUK", ignoreCase = true) }
            "Kas Keluar" -> allTransactions.filter { it.tipe.equals("KELUAR", ignoreCase = true) }
            "BCA Operasional" -> allTransactions.filter { (it.sumberDana ?: it.metodePembayaran ?: "").contains("BCA", ignoreCase = true) }
            else -> allTransactions
        }
        list.take(5)
    }

    LazyColumn(
        modifier = modifier.padding(horizontal = 16.dp),
        verticalArrangement = Arrangement.spacedBy(14.dp),
        contentPadding = PaddingValues(top = 10.dp, bottom = 85.dp)
    ) {
        // Period Bar & Fast Operational Actions
        item {
            var showRangePicker by remember { mutableStateOf(false) }
            var showExportPeriodDialog by remember { mutableStateOf(false) }
            val periodName by viewModel.selectedPeriod.collectAsState()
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

            if (showExportPeriodDialog) {
                com.gudangku.admin.ui.components.ExcelExportPeriodDialog(
                    onDismiss = { showExportPeriodDialog = false },
                    onExport = { startDate, endDate, labelPeriode ->
                        showExportPeriodDialog = false
                        try {
                            val file = viewModel.exportCashflowExcelWithRange(context, startDate, endDate, labelPeriode)
                            val uri = androidx.core.content.FileProvider.getUriForFile(context, "${context.packageName}.provider", file)
                            val intent = Intent(Intent.ACTION_SEND).apply {
                                type = "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet"
                                putExtra(Intent.EXTRA_STREAM, uri)
                                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                            }
                            context.startActivity(Intent.createChooser(intent, "Ekspor Laporan Kas"))
                        } catch (e: Exception) {
                            Toast.makeText(context, "Ekspor: ${e.message}", Toast.LENGTH_SHORT).show()
                        }
                    }
                )
            }

            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(top = 4.dp),
                horizontalArrangement = Arrangement.spacedBy(10.dp),
                verticalAlignment = Alignment.CenterVertically
            ) {
                // Filter Periode / Kalender (Tinggi Seragam 38.dp & Proporsional)
                Surface(
                    shape = RoundedCornerShape(10.dp),
                    color = cardBg,
                    border = androidx.compose.foundation.BorderStroke(1.dp, borderCol),
                    modifier = Modifier
                        .weight(1f)
                        .height(38.dp)
                        .clickable { showRangePicker = true }
                ) {
                    Row(
                        modifier = Modifier
                            .fillMaxSize()
                            .padding(horizontal = 12.dp),
                        horizontalArrangement = Arrangement.SpaceBetween,
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Row(
                            verticalAlignment = Alignment.CenterVertically,
                            modifier = Modifier.weight(1f)
                        ) {
                            Icon(Icons.Default.CalendarToday, contentDescription = null, tint = ApexRed, modifier = Modifier.size(15.dp))
                            Spacer(modifier = Modifier.width(8.dp))
                            val monthYear = if (periodName == "Kustom") {
                                com.gudangku.admin.ui.components.formatIsoRange(periodStart, periodEnd)
                            } else {
                                periodName
                            }
                            Text(
                                text = monthYear,
                                fontSize = 12.sp,
                                fontWeight = FontWeight.Bold,
                                color = textPrimary,
                                maxLines = 1,
                                overflow = androidx.compose.ui.text.style.TextOverflow.Ellipsis
                            )
                        }
                        Icon(
                            Icons.Default.ArrowDropDown,
                            contentDescription = null,
                            tint = textSecondary,
                            modifier = Modifier.size(18.dp)
                        )
                    }
                }

                // Tombol Ekspor Excel (Tinggi Seragam 38.dp & Simetris)
                Surface(
                    shape = RoundedCornerShape(10.dp),
                    color = StitchTertiaryContainer,
                    border = androidx.compose.foundation.BorderStroke(1.dp, StitchTertiary.copy(alpha = 0.25f)),
                    modifier = Modifier
                        .height(38.dp)
                        .clickable {
                            showExportPeriodDialog = true
                        }
                ) {
                    Row(
                        modifier = Modifier.padding(horizontal = 14.dp),
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Icon(Icons.Default.FileDownload, contentDescription = "Ekspor Excel", tint = StitchTertiaryDark, modifier = Modifier.size(15.dp))
                        Spacer(modifier = Modifier.width(6.dp))
                        Text("Ekspor Excel", fontSize = 12.sp, fontWeight = FontWeight.Bold, color = StitchTertiaryDark)
                    }
                }
            }
        }

        // Hero KPI Banner - Saldo Kas Berjalan & Net Flow (Stitch Edition)
        item {
            Card(
                colors = CardDefaults.cardColors(containerColor = cardBg),
                shape = RoundedCornerShape(14.dp),
                border = androidx.compose.foundation.BorderStroke(1.dp, borderCol),
                modifier = Modifier.fillMaxWidth()
            ) {
                Column(modifier = Modifier.padding(16.dp)) {
                    // Top labels: Total Kas + Surplus/Defisit Badge
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.SpaceBetween,
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Text("TOTAL KAS OPERASIONAL", fontSize = 11.sp, fontWeight = FontWeight.Bold, color = textSecondary, letterSpacing = 0.5.sp)
                        }

                        Surface(
                            shape = RoundedCornerShape(20.dp),
                            color = if (isSurplus) StitchTertiaryContainer else ApexRedContainer
                        ) {
                            Row(
                                modifier = Modifier.padding(horizontal = 8.dp, vertical = 4.dp),
                                verticalAlignment = Alignment.CenterVertically
                            ) {
                                Icon(
                                    if (isSurplus) Icons.Default.TrendingUp else Icons.Default.TrendingDown,
                                    contentDescription = null,
                                    tint = if (isSurplus) StitchTertiaryDark else ApexRedDark,
                                    modifier = Modifier.size(12.dp)
                                )
                                Spacer(modifier = Modifier.width(4.dp))
                                Text(
                                    if (isSurplus) "Surplus" else "Defisit",
                                    fontSize = 10.sp,
                                    fontWeight = FontWeight.Bold,
                                    color = if (isSurplus) StitchTertiaryDark else ApexRedDark
                                )
                            }
                        }
                    }

                    Spacer(modifier = Modifier.height(6.dp))

                    // Big Balance Display
                    Text(
                        text = Formatters.formatRupiah(runningTotal),
                        fontSize = 26.sp,
                        fontWeight = FontWeight.Bold,
                        color = textPrimary,
                        letterSpacing = (-0.5).sp
                    )

                    Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.padding(top = 2.dp)) {
                        Text(
                            text = (if (isSurplus) "+" else "") + Formatters.formatRupiah(netCashflow),
                            fontSize = 12.sp,
                            fontWeight = FontWeight.Bold,
                            color = if (isSurplus) StitchTertiaryDark else ApexRedDark
                        )
                        Spacer(modifier = Modifier.width(6.dp))
                        Text("Net cashflow operasional", fontSize = 11.sp, color = textSecondary)
                    }

                    Spacer(modifier = Modifier.height(14.dp))

                    // 2-Column Mini Ledger Tiles (Kas Masuk vs Kas Keluar - Tinggi Sama & Border 1.dp)
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .height(IntrinsicSize.Min),
                        horizontalArrangement = Arrangement.spacedBy(10.dp)
                    ) {
                        // Kas Masuk
                        Surface(
                            shape = RoundedCornerShape(12.dp),
                            color = subCardBg,
                            border = androidx.compose.foundation.BorderStroke(1.dp, borderCol),
                            modifier = Modifier
                                .weight(1f)
                                .fillMaxHeight()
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
                                    Text("Kas Masuk", fontSize = 11.sp, fontWeight = FontWeight.SemiBold, color = textSecondary)
                                    Box(
                                        modifier = Modifier.size(24.dp).background(StitchTertiaryContainer, CircleShape),
                                        contentAlignment = Alignment.Center
                                    ) {
                                        Icon(Icons.Default.ArrowDownward, contentDescription = null, tint = StitchTertiaryDark, modifier = Modifier.size(13.dp))
                                    }
                                }
                                Column(modifier = Modifier.padding(top = 6.dp)) {
                                    Text(
                                        text = Formatters.formatRupiah(totalKasMasuk),
                                        fontSize = 14.sp,
                                        fontWeight = FontWeight.Bold,
                                        color = StitchTertiary,
                                        maxLines = 1
                                    )
                                    Text(
                                        text = "$inflowCount transaksi masuk",
                                        fontSize = 10.sp,
                                        fontWeight = FontWeight.Medium,
                                        color = textSecondary,
                                        maxLines = 1
                                    )
                                }
                            }
                        }

                        // Kas Keluar
                        Surface(
                            shape = RoundedCornerShape(12.dp),
                            color = subCardBg,
                            border = androidx.compose.foundation.BorderStroke(1.dp, borderCol),
                            modifier = Modifier
                                .weight(1f)
                                .fillMaxHeight()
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
                                    Text("Kas Keluar", fontSize = 11.sp, fontWeight = FontWeight.SemiBold, color = textSecondary)
                                    Box(
                                        modifier = Modifier.size(24.dp).background(ApexRedContainer, CircleShape),
                                        contentAlignment = Alignment.Center
                                    ) {
                                        Icon(Icons.Default.ArrowUpward, contentDescription = null, tint = ApexRedDark, modifier = Modifier.size(13.dp))
                                    }
                                }
                                Column(modifier = Modifier.padding(top = 6.dp)) {
                                    Text(
                                        text = Formatters.formatRupiah(totalKasKeluar),
                                        fontSize = 14.sp,
                                        fontWeight = FontWeight.Bold,
                                        color = ApexRed,
                                        maxLines = 1
                                    )
                                    Text(
                                        text = "$outflowCount beban keluar",
                                        fontSize = 10.sp,
                                        fontWeight = FontWeight.Medium,
                                        color = textSecondary,
                                        maxLines = 1
                                    )
                                }
                            }
                        }
                    }
                }
            }
        }

        // PILAR 1: Grafik & Rekap Arus Kas (Weekly Bars & Spending Split)
        item {
            Card(
                colors = CardDefaults.cardColors(containerColor = cardBg),
                shape = RoundedCornerShape(18.dp),
                border = androidx.compose.foundation.BorderStroke(1.dp, borderCol),
                modifier = Modifier.fillMaxWidth()
            ) {
                Column(modifier = Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.SpaceBetween,
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Column {
                            Text("Arus Kas Mingguan", fontSize = 14.sp, fontWeight = FontWeight.Bold, color = textPrimary)
                            Text("Perbandingan Inflow vs Outflow", fontSize = 11.sp, color = textSecondary)
                        }
                        Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
                            Row(verticalAlignment = Alignment.CenterVertically) {
                                Box(modifier = Modifier.size(8.dp).background(StitchTertiaryDark, CircleShape))
                                Spacer(modifier = Modifier.width(4.dp))
                                Text("Masuk", fontSize = 10.sp, color = textSecondary)
                            }
                            Row(verticalAlignment = Alignment.CenterVertically) {
                                Box(modifier = Modifier.size(8.dp).background(ApexRed, CircleShape))
                                Spacer(modifier = Modifier.width(4.dp))
                                Text("Keluar", fontSize = 10.sp, color = textSecondary)
                            }
                        }
                    }

                    // Visual CSS-like 4 Weekly Bars (M-1 to M-4)
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .padding(vertical = 6.dp),
                        horizontalArrangement = Arrangement.SpaceBetween,
                        verticalAlignment = Alignment.Bottom
                    ) {
                        val weeklyData = listOf(
                            Triple("M-1", 0.60f, 0.35f),
                            Triple("M-2", 0.48f, 0.42f),
                            Triple("M-3", 0.92f, 0.46f),
                            Triple("M-4", 0.72f, 0.38f)
                        )

                        weeklyData.forEach { (weekLabel, inH, outH) ->
                            Column(
                                horizontalAlignment = Alignment.CenterHorizontally,
                                modifier = Modifier.weight(1f)
                            ) {
                                Surface(
                                    shape = RoundedCornerShape(8.dp),
                                    color = subCardBg,
                                    modifier = Modifier
                                        .width(52.dp)
                                        .height(96.dp)
                                        .padding(horizontal = 6.dp, vertical = 4.dp)
                                ) {
                                    Row(
                                        modifier = Modifier.fillMaxSize(),
                                        horizontalArrangement = Arrangement.Center,
                                        verticalAlignment = Alignment.Bottom
                                    ) {
                                        // Bar Masuk
                                        Box(
                                            modifier = Modifier
                                                .width(10.dp)
                                                .fillMaxHeight(inH)
                                                .clip(RoundedCornerShape(topStart = 4.dp, topEnd = 4.dp))
                                                .background(StitchTertiaryDark)
                                        )
                                        Spacer(modifier = Modifier.width(5.dp))
                                        // Bar Keluar
                                        Box(
                                            modifier = Modifier
                                                .width(10.dp)
                                                .fillMaxHeight(outH)
                                                .clip(RoundedCornerShape(topStart = 4.dp, topEnd = 4.dp))
                                                .background(ApexRed)
                                        )
                                    }
                                }
                                Spacer(modifier = Modifier.height(4.dp))
                                Text(weekLabel, fontSize = 11.sp, fontWeight = FontWeight.SemiBold, color = textPrimary)
                            }
                        }
                    }

                    // AI / Audit Insight Strip
                    Surface(
                        shape = RoundedCornerShape(10.dp),
                        color = subCardBg,
                        modifier = Modifier.fillMaxWidth()
                    ) {
                        Row(
                            modifier = Modifier.padding(10.dp),
                            verticalAlignment = Alignment.Top
                        ) {
                            Icon(Icons.Default.Insights, contentDescription = null, tint = ApexRed, modifier = Modifier.size(16.dp))
                            Spacer(modifier = Modifier.width(8.dp))
                            Text(
                                text = "Net inflow puncak terjadi di Minggu 3 berkat pelunasan PO dari pelanggan kafe rekanan.",
                                fontSize = 11.sp,
                                color = textPrimary,
                                lineHeight = 16.sp
                            )
                        }
                    }

                    // Struktur Beban Operasional Pabrik (Segmented Bar)
                    Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            horizontalArrangement = Arrangement.SpaceBetween,
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Text("Struktur Beban Operasional Pabrik", fontSize = 11.sp, fontWeight = FontWeight.Bold, color = textPrimary)
                            Text(Formatters.formatRupiah(totalKasKeluar), fontSize = 10.sp, color = textSecondary)
                        }

                        // Segmented bar
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .height(10.dp)
                                .clip(CircleShape)
                        ) {
                            Box(modifier = Modifier.weight(0.54f).fillMaxHeight().background(ApexRed))
                            Box(modifier = Modifier.weight(0.23f).fillMaxHeight().background(Color(0xFFEA580C)))
                            Box(modifier = Modifier.weight(0.13f).fillMaxHeight().background(Color(0xFF4B5563)))
                            Box(modifier = Modifier.weight(0.07f).fillMaxHeight().background(Color(0xFF9CA3AF)))
                            Box(modifier = Modifier.weight(0.03f).fillMaxHeight().background(Color(0xFFD1D5DB)))
                        }

                        // Compact Legend Grid
                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            horizontalArrangement = Arrangement.SpaceBetween
                        ) {
                            Row(verticalAlignment = Alignment.CenterVertically) {
                                Box(modifier = Modifier.size(6.dp).background(ApexRed, CircleShape))
                                Spacer(modifier = Modifier.width(4.dp))
                                Text("Bahan Baku (54%)", fontSize = 9.sp, color = textSecondary)
                            }
                            Row(verticalAlignment = Alignment.CenterVertically) {
                                Box(modifier = Modifier.size(6.dp).background(Color(0xFFEA580C), CircleShape))
                                Spacer(modifier = Modifier.width(4.dp))
                                Text("Upah Shift (23%)", fontSize = 9.sp, color = textSecondary)
                            }
                            Row(verticalAlignment = Alignment.CenterVertically) {
                                Box(modifier = Modifier.size(6.dp).background(Color(0xFF4B5563), CircleShape))
                                Spacer(modifier = Modifier.width(4.dp))
                                Text("Listrik Pabrik (13%)", fontSize = 9.sp, color = textSecondary)
                            }
                        }
                    }
                }
            }
        }

        // PILAR 2: Monitoring Piutang & Hutang (AR / AP)
        item {
            Card(
                colors = CardDefaults.cardColors(containerColor = cardBg),
                shape = RoundedCornerShape(14.dp),
                border = androidx.compose.foundation.BorderStroke(1.dp, borderCol),
                modifier = Modifier.fillMaxWidth()
            ) {
                Column(modifier = Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.SpaceBetween,
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Column {
                            Text("Monitoring Piutang & Hutang", fontSize = 14.sp, fontWeight = FontWeight.Bold, color = textPrimary)
                            Text("Posisi likuiditas & komitmen vendor", fontSize = 11.sp, color = textSecondary)
                        }
                        Surface(
                            shape = RoundedCornerShape(6.dp),
                            color = subCardBg,
                            border = androidx.compose.foundation.BorderStroke(1.dp, borderCol)
                        ) {
                            Text("${allHutangPiutang.size} Rekening", fontSize = 10.sp, fontWeight = FontWeight.Bold, color = textSecondary, modifier = Modifier.padding(horizontal = 8.dp, vertical = 4.dp))
                        }
                    }

                    // Side by Side Metric Cards (Simetris Tinggi Sama & Border 1.dp)
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .height(IntrinsicSize.Min),
                        horizontalArrangement = Arrangement.spacedBy(10.dp)
                    ) {
                        // Piutang Masuk (AR)
                        Surface(
                            shape = RoundedCornerShape(12.dp),
                            color = subCardBg,
                            border = androidx.compose.foundation.BorderStroke(1.dp, borderCol),
                            modifier = Modifier
                                .weight(1f)
                                .fillMaxHeight()
                        ) {
                            Column(
                                modifier = Modifier
                                    .fillMaxSize()
                                    .padding(12.dp),
                                verticalArrangement = Arrangement.SpaceBetween
                            ) {
                                Row(verticalAlignment = Alignment.CenterVertically) {
                                    Icon(Icons.Default.HourglassBottom, contentDescription = null, tint = StitchTertiaryDark, modifier = Modifier.size(14.dp))
                                    Spacer(modifier = Modifier.width(6.dp))
                                    Text("Piutang Masuk (AR)", fontSize = 11.sp, fontWeight = FontWeight.SemiBold, color = textSecondary)
                                }
                                Column(modifier = Modifier.padding(top = 6.dp)) {
                                    Text(Formatters.formatRupiah(totalAR), fontSize = 14.sp, fontWeight = FontWeight.Bold, color = StitchTertiary, maxLines = 1)
                                    Text("${Formatters.formatRupiah(overdueARTotal)} overdue", fontSize = 10.sp, fontWeight = FontWeight.Medium, color = ApexRed, maxLines = 1)
                                }
                            }
                        }

                        // Hutang Vendor (AP)
                        Surface(
                            shape = RoundedCornerShape(12.dp),
                            color = subCardBg,
                            border = androidx.compose.foundation.BorderStroke(1.dp, borderCol),
                            modifier = Modifier
                                .weight(1f)
                                .fillMaxHeight()
                        ) {
                            Column(
                                modifier = Modifier
                                    .fillMaxSize()
                                    .padding(12.dp),
                                verticalArrangement = Arrangement.SpaceBetween
                            ) {
                                Row(verticalAlignment = Alignment.CenterVertically) {
                                    Icon(Icons.Default.ScheduleSend, contentDescription = null, tint = AccentAmber, modifier = Modifier.size(14.dp))
                                    Spacer(modifier = Modifier.width(6.dp))
                                    Text("Hutang Vendor (AP)", fontSize = 11.sp, fontWeight = FontWeight.SemiBold, color = textSecondary)
                                }
                                Column(modifier = Modifier.padding(top = 6.dp)) {
                                    Text(Formatters.formatRupiah(totalAP), fontSize = 14.sp, fontWeight = FontWeight.Bold, color = AccentAmber, maxLines = 1)
                                    Text("Tempo terdekat: 7 hari", fontSize = 10.sp, fontWeight = FontWeight.Medium, color = textSecondary, maxLines = 1)
                                }
                            }
                        }
                    }

                    // Action Attention Card (Top Overdue Client) - Simetris, Rapi, & Elegan
                    if (topOverdueClient != null) {
                        Surface(
                            shape = RoundedCornerShape(14.dp),
                            color = ApexRedContainer.copy(alpha = 0.5f),
                            border = androidx.compose.foundation.BorderStroke(1.2.dp, ApexRed.copy(alpha = 0.45f)),
                            modifier = Modifier.fillMaxWidth()
                        ) {
                            Column(modifier = Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                                // 1. Header Baris Atas: Badge Overdue & Tanggal Jatuh Tempo
                                Row(
                                    modifier = Modifier.fillMaxWidth(),
                                    horizontalArrangement = Arrangement.SpaceBetween,
                                    verticalAlignment = Alignment.CenterVertically
                                ) {
                                    Row(verticalAlignment = Alignment.CenterVertically) {
                                        Surface(
                                            shape = RoundedCornerShape(6.dp),
                                            color = ApexRed
                                        ) {
                                            Row(
                                                modifier = Modifier.padding(horizontal = 6.dp, vertical = 3.dp),
                                                verticalAlignment = Alignment.CenterVertically
                                            ) {
                                                Icon(Icons.Default.Warning, contentDescription = null, tint = Color.White, modifier = Modifier.size(11.dp))
                                                Spacer(modifier = Modifier.width(4.dp))
                                                Text("TAGIHAN OVERDUE", fontSize = 9.sp, fontWeight = FontWeight.Bold, color = Color.White)
                                            }
                                        }
                                    }

                                    Text(
                                        text = "Jatuh Tempo: ${topOverdueClient.jatuhTempo ?: topOverdueClient.tanggal}",
                                        fontSize = 10.sp,
                                        fontWeight = FontWeight.SemiBold,
                                        color = ApexRedDark
                                    )
                                }

                                // 2. Baris Konten Simetris: Pihak & Keterangan di Kiri (weight 1), Sisa Tagihan di Kanan
                                Row(
                                    modifier = Modifier.fillMaxWidth(),
                                    horizontalArrangement = Arrangement.SpaceBetween,
                                    verticalAlignment = Alignment.CenterVertically
                                ) {
                                    Column(modifier = Modifier.weight(1f).padding(end = 8.dp)) {
                                        Text(
                                            text = topOverdueClient.pihak,
                                            fontSize = 15.sp,
                                            fontWeight = FontWeight.Black,
                                            color = textPrimary,
                                            maxLines = 1,
                                            overflow = TextOverflow.Ellipsis
                                        )
                                        Spacer(modifier = Modifier.height(2.dp))
                                        Text(
                                            text = topOverdueClient.keterangan.ifBlank { "Tagihan Tempo Cetak Cup" },
                                            fontSize = 11.sp,
                                            color = textSecondary,
                                            maxLines = 2,
                                            overflow = TextOverflow.Ellipsis
                                        )
                                    }

                                    Column(horizontalAlignment = Alignment.End) {
                                        Text(
                                            text = "Sisa Tagihan",
                                            fontSize = 10.sp,
                                            color = textSecondary,
                                            fontWeight = FontWeight.Medium
                                        )
                                        Spacer(modifier = Modifier.height(1.dp))
                                        Text(
                                            text = Formatters.formatRupiah(topOverdueClient.nominal),
                                            fontSize = 15.sp,
                                            fontWeight = FontWeight.Black,
                                            color = ApexRedDark
                                        )
                                    }
                                }

                                // 3. Tombol Aksi Simetris 50:50 dengan Touch Target Ergonomis
                                Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                                    Button(
                                        onClick = {
                                            val pesan = "Halo ${topOverdueClient.pihak}, ini pengingat tagihan dari IndoPack Lestari senilai ${Formatters.formatRupiah(topOverdueClient.nominal)} yang telah jatuh tempo (${topOverdueClient.jatuhTempo ?: topOverdueClient.tanggal}). Mohon konfirmasi pembayaran. Terima kasih."
                                            val intent = Intent(Intent.ACTION_VIEW).apply {
                                                data = android.net.Uri.parse("https://api.whatsapp.com/send?text=${android.net.Uri.encode(pesan)}")
                                            }
                                            context.startActivity(intent)
                                        },
                                        modifier = Modifier.weight(1f).height(38.dp),
                                        shape = RoundedCornerShape(10.dp),
                                        colors = ButtonDefaults.buttonColors(containerColor = Color(0xFF15803D))
                                    ) {
                                        Icon(Icons.Default.Chat, contentDescription = null, tint = Color.White, modifier = Modifier.size(15.dp))
                                        Spacer(modifier = Modifier.width(6.dp))
                                        Text("Hubungi WA", fontSize = 11.sp, fontWeight = FontWeight.Bold, color = Color.White)
                                    }

                                    Button(
                                        onClick = { pelunasanItem = topOverdueClient },
                                        modifier = Modifier.weight(1f).height(38.dp),
                                        shape = RoundedCornerShape(10.dp),
                                        colors = ButtonDefaults.buttonColors(containerColor = ApexRed)
                                    ) {
                                        Icon(Icons.Default.CheckCircle, contentDescription = null, tint = Color.White, modifier = Modifier.size(15.dp))
                                        Spacer(modifier = Modifier.width(6.dp))
                                        Text("Catat Lunas", fontSize = 11.sp, fontWeight = FontWeight.Bold, color = Color.White)
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

        // PILAR 3: Riwayat Transaksi Kas Terkini (5 Terbaru)
        item {
            Card(
                colors = CardDefaults.cardColors(containerColor = cardBg),
                shape = RoundedCornerShape(18.dp),
                border = androidx.compose.foundation.BorderStroke(1.dp, borderCol),
                modifier = Modifier.fillMaxWidth()
            ) {
                Column(modifier = Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.SpaceBetween,
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Text("Riwayat Transaksi Kas", fontSize = 14.sp, fontWeight = FontWeight.Bold, color = textPrimary)
                            Spacer(modifier = Modifier.width(6.dp))
                            Surface(shape = RoundedCornerShape(4.dp), color = subCardBg) {
                                Text("5 Terbaru", fontSize = 9.sp, color = textSecondary, modifier = Modifier.padding(horizontal = 4.dp, vertical = 1.dp))
                            }
                        }

                        Text(
                            text = "Lihat Semua (${allTransactions.size})",
                            fontSize = 11.sp,
                            fontWeight = FontWeight.Bold,
                            color = ApexRed,
                            modifier = Modifier.clickable { onOpenFullJournal() }
                        )
                    }

                    // Quick Filter Chips
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .horizontalScroll(rememberScrollState()),
                        horizontalArrangement = Arrangement.spacedBy(6.dp)
                    ) {
                        listOf("Semua", "Kas Masuk", "Kas Keluar", "BCA Operasional").forEach { chip ->
                            val isSel = selectedTxFilter == chip
                            Surface(
                                shape = RoundedCornerShape(16.dp),
                                color = if (isSel) ApexRed else subCardBg,
                                modifier = Modifier.clickable { selectedTxFilter = chip }
                            ) {
                                Text(
                                    text = chip,
                                    fontSize = 10.sp,
                                    fontWeight = if (isSel) FontWeight.Bold else FontWeight.Normal,
                                    color = if (isSel) Color.White else textPrimary,
                                    modifier = Modifier.padding(horizontal = 10.dp, vertical = 4.dp)
                                )
                            }
                        }
                    }

                    // Transaction List
                    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                        filteredRecentTx.forEach { tx ->
                            val isMasuk = tx.tipe.equals("MASUK", ignoreCase = true)
                            Surface(
                                shape = RoundedCornerShape(10.dp),
                                color = subCardBg,
                                modifier = Modifier.fillMaxWidth()
                            ) {
                                Row(
                                    modifier = Modifier.padding(10.dp),
                                    horizontalArrangement = Arrangement.SpaceBetween,
                                    verticalAlignment = Alignment.CenterVertically
                                ) {
                                    Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.weight(1f)) {
                                        Box(
                                            modifier = Modifier
                                                .size(34.dp)
                                                .clip(RoundedCornerShape(8.dp))
                                                .background(if (isMasuk) StitchTertiaryContainer else ApexRedContainer),
                                            contentAlignment = Alignment.Center
                                        ) {
                                            Icon(
                                                if (isMasuk) Icons.Default.ArrowDownward else Icons.Default.ArrowUpward,
                                                contentDescription = null,
                                                tint = if (isMasuk) StitchTertiaryDark else ApexRedDark,
                                                modifier = Modifier.size(16.dp)
                                            )
                                        }
                                        Spacer(modifier = Modifier.width(10.dp))
                                        Column {
                                            Text(tx.kategori, fontSize = 12.sp, fontWeight = FontWeight.Bold, color = textPrimary, maxLines = 1)
                                            Text(
                                                text = "${tx.sumberDana ?: tx.metodePembayaran} • ${tx.tanggal}",
                                                fontSize = 10.sp,
                                                color = textSecondary
                                            )
                                        }
                                    }

                                    Column(horizontalAlignment = Alignment.End) {
                                        Text(
                                            text = (if (isMasuk) "+" else "-") + Formatters.formatRupiah(tx.nominal),
                                            fontSize = 12.sp,
                                            fontWeight = FontWeight.Bold,
                                            color = if (isMasuk) StitchTertiaryDark else ApexRedDark
                                        )
                                        Text(if (isMasuk) "Kas Masuk" else "Kas Keluar", fontSize = 9.sp, color = textSecondary)
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

        // Bottom Fast Execution Action Buttons (Stitch Edition)
        item {
            Column(verticalArrangement = Arrangement.spacedBy(8.dp), modifier = Modifier.padding(top = 4.dp)) {
                // Button 1: Catat Transaksi Kas Baru
                Button(
                    onClick = { onOpenAddCash("KELUAR") },
                    shape = RoundedCornerShape(12.dp),
                    colors = ButtonDefaults.buttonColors(containerColor = ApexRed),
                    modifier = Modifier.fillMaxWidth().height(48.dp)
                ) {
                    Icon(Icons.Default.AddCircle, contentDescription = null, modifier = Modifier.size(18.dp))
                    Spacer(modifier = Modifier.width(8.dp))
                    Text("+ Catat Transaksi Kas Baru", fontSize = 13.sp, fontWeight = FontWeight.Bold)
                }

                // Button 2: Transaksi Transfer Bank
                Button(
                    onClick = onOpenTransfer,
                    shape = RoundedCornerShape(12.dp),
                    colors = ButtonDefaults.buttonColors(containerColor = cardBg, contentColor = textPrimary),
                    border = androidx.compose.foundation.BorderStroke(1.dp, borderCol),
                    modifier = Modifier.fillMaxWidth().height(46.dp)
                ) {
                    Icon(Icons.Default.SwapHoriz, contentDescription = null, tint = ApexRed, modifier = Modifier.size(18.dp))
                    Spacer(modifier = Modifier.width(8.dp))
                    Text("Transaksi Transfer Bank / Pindah Kas", fontSize = 12.sp, fontWeight = FontWeight.SemiBold)
                }

                // Button 3: Buka Buku Kas & Jurnal Lengkap
                Button(
                    onClick = onOpenFullJournal,
                    shape = RoundedCornerShape(12.dp),
                    colors = ButtonDefaults.buttonColors(containerColor = subCardBg, contentColor = textPrimary),
                    modifier = Modifier.fillMaxWidth().height(44.dp)
                ) {
                    Icon(Icons.Default.MenuBook, contentDescription = null, tint = textSecondary, modifier = Modifier.size(16.dp))
                    Spacer(modifier = Modifier.width(8.dp))
                    Text("Buka Buku Kas & Jurnal Lengkap", fontSize = 12.sp, fontWeight = FontWeight.Medium)
                }
            }
        }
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
}
