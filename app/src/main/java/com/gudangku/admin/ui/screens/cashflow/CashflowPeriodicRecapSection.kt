package com.gudangku.admin.ui.screens.cashflow

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectTapGestures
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
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.drawText
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.gudangku.admin.data.local.entities.CashflowTransactionEntity
import com.gudangku.admin.ui.theme.*
import com.gudangku.admin.utils.Formatters

private val GreenKasMasuk = Color(0xFF166534)
private val GreenKasMasukBg = Color(0xFFDCFCE7)
private val RedKasKeluar = ApexRed
private val RedKasKeluarBg = Color(0xFFFEE2E2)

data class ExpenseCategoryStat(
    val category: String,
    val nominal: Double,
    val percentage: Float,
    val color: Color
)

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun CashflowPeriodicRecapSection(
    viewModel: CashflowViewModel,
    allTransactions: List<CashflowTransactionEntity>,
    modifier: Modifier = Modifier
) {
    val isDark = MaterialTheme.colorScheme.background.red < 0.5f
    val cardBg = if (isDark) CardDark else Color.White
    val subCardBg = if (isDark) CardDarkElevated else SurfaceContainerLow
    val borderCol = if (isDark) BorderDark else BorderLight
    val textPrimary = MaterialTheme.colorScheme.onBackground
    val textSecondary = if (isDark) TextSecondary else TextSecondaryLight

    val selectedGranularity by viewModel.chartGranularity.collectAsState()
    val customRange by viewModel.chartCustomRange.collectAsState()
    var showRangePicker by remember { mutableStateOf(false) }
    val buckets = remember(allTransactions, selectedGranularity, customRange) {
        viewModel.getPeriodicBuckets(selectedGranularity, allTransactions)
    }

    var selectedBucketIndex by remember(selectedGranularity) {
        mutableStateOf<Int?>(if (buckets.isNotEmpty()) buckets.size - 1 else null)
    }

    // Totals across all buckets in selected view
    val totalMasuk = remember(buckets) { buckets.sumOf { it.masuk } }
    val totalKeluar = remember(buckets) { buckets.sumOf { it.keluar } }
    val netTotal = totalMasuk - totalKeluar
    val isSurplus = netTotal >= 0

    // Operating margin & expense efficiency calculations
    val operatingMargin = if (totalMasuk > 0) ((netTotal / totalMasuk) * 100).coerceIn(0.0, 100.0) else 0.0
    val opexEfficiency = if (totalMasuk > 0) ((totalKeluar / totalMasuk) * 100).coerceIn(0.0, 100.0) else 0.0

    // Expense categories breakdown calculation
    val expenseCategories = remember(allTransactions) {
        val expenses = allTransactions.filter { !it.tipe.equals("MASUK", ignoreCase = true) }
        val totalExp = expenses.sumOf { it.nominal }
        val categoryColors = listOf(
            ApexRed,
            ApexRedDark,
            Color(0xFFEA580C),
            Color(0xFFD97706),
            Color(0xFF4B5563),
            Color(0xFF6B7280)
        )

        if (totalExp > 0) {
            expenses.groupBy { it.kategori.ifBlank { "Lain-lain" } }
                .map { (cat, list) ->
                    val sum = list.sumOf { it.nominal }
                    val pct = ((sum / totalExp) * 100).toFloat()
                    cat to Pair(sum, pct)
                }
                .sortedByDescending { it.second.first }
                .take(5)
                .mapIndexed { idx, (cat, pair) ->
                    ExpenseCategoryStat(
                        category = cat,
                        nominal = pair.first,
                        percentage = pair.second,
                        color = categoryColors.getOrElse(idx) { Color.Gray }
                    )
                }
        } else {
            emptyList()
        }
    }

    LazyColumn(
        modifier = modifier
            .fillMaxSize()
            .padding(horizontal = 16.dp),
        verticalArrangement = Arrangement.spacedBy(14.dp),
        contentPadding = PaddingValues(top = 12.dp, bottom = 85.dp)
    ) {
        // 1. Period Granularity Filter Chips (Stitch Style)
        item {
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .horizontalScroll(rememberScrollState()),
                horizontalArrangement = Arrangement.spacedBy(6.dp)
            ) {
                CashflowGranularity.values().forEach { g ->
                    val isSel = selectedGranularity == g
                    Surface(
                        shape = RoundedCornerShape(20.dp),
                        color = if (isSel) ApexRed else cardBg,
                        border = if (isSel) null else androidx.compose.foundation.BorderStroke(1.dp, borderCol),
                        modifier = Modifier.clickable {
                            if (g == CashflowGranularity.CUSTOM) {
                                showRangePicker = true
                            } else {
                                viewModel.setChartGranularity(g)
                                selectedBucketIndex = null
                            }
                        }
                    ) {
                        Text(
                            text = if (g == CashflowGranularity.CUSTOM && isSel && customRange != null)
                                com.gudangku.admin.ui.components.formatIsoRange(customRange!!.first, customRange!!.second)
                            else g.title,
                            fontSize = 11.sp,
                            fontWeight = if (isSel) FontWeight.Bold else FontWeight.Normal,
                            color = if (isSel) Color.White else textPrimary,
                            modifier = Modifier.padding(horizontal = 12.dp, vertical = 6.dp)
                        )
                    }
                }
            }
        }

        // 2. Net Cashflow Indicator Card (Surplus / Defisit) - Stitch Hero
        item {
            if (showRangePicker) {
                com.gudangku.admin.ui.components.DateRangePickerDialog(
                    initialStartIso = customRange?.first,
                    initialEndIso = customRange?.second,
                    onDismiss = { showRangePicker = false },
                    onConfirm = { s, e ->
                        viewModel.setChartCustomRange(s, e)
                        selectedBucketIndex = null
                        showRangePicker = false
                    }
                )
            }
            Card(
                colors = CardDefaults.cardColors(containerColor = cardBg),
                shape = RoundedCornerShape(16.dp),
                border = androidx.compose.foundation.BorderStroke(1.dp, borderCol),
                modifier = Modifier.fillMaxWidth()
            ) {
                Column(modifier = Modifier.padding(16.dp)) {
                    // Header Status
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.SpaceBetween,
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Box(modifier = Modifier.size(7.dp).background(if (isSurplus) StitchTertiaryDark else ApexRed, CircleShape))
                            Spacer(modifier = Modifier.width(6.dp))
                            Text(
                                text = "NET CASHFLOW PERIODE INI",
                                fontSize = 11.sp,
                                fontWeight = FontWeight.Bold,
                                color = textSecondary,
                                letterSpacing = 0.5.sp
                            )
                        }

                        Surface(
                            shape = RoundedCornerShape(20.dp),
                            color = if (isSurplus) StitchTertiaryContainer else ApexRedContainer
                        ) {
                            Row(
                                modifier = Modifier.padding(horizontal = 8.dp, vertical = 3.dp),
                                verticalAlignment = Alignment.CenterVertically
                            ) {
                                Icon(
                                    if (isSurplus) Icons.Default.CheckCircle else Icons.Default.Warning,
                                    contentDescription = null,
                                    tint = if (isSurplus) StitchTertiaryDark else ApexRedDark,
                                    modifier = Modifier.size(13.dp)
                                )
                                Spacer(modifier = Modifier.width(4.dp))
                                Text(
                                    text = if (isSurplus) "SURPLUS KAS" else "DEFISIT KAS",
                                    fontSize = 10.sp,
                                    fontWeight = FontWeight.Bold,
                                    color = if (isSurplus) StitchTertiaryDark else ApexRedDark
                                )
                            }
                        }
                    }

                    Spacer(modifier = Modifier.height(10.dp))

                    // Big Net Amount
                    Text(
                        text = (if (isSurplus) "+ " else "- ") + Formatters.formatRupiah(Math.abs(netTotal)),
                        fontSize = 26.sp,
                        fontWeight = FontWeight.Bold,
                        color = if (isSurplus) StitchTertiaryDark else ApexRedDark,
                        letterSpacing = (-0.5).sp
                    )

                    Spacer(modifier = Modifier.height(12.dp))

                    // Margin Highlights (2-col)
                    Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        Surface(
                            modifier = Modifier.weight(1f),
                            shape = RoundedCornerShape(10.dp),
                            color = subCardBg
                        ) {
                            Column(modifier = Modifier.padding(10.dp)) {
                                Text("Operating Margin Kas", fontSize = 10.sp, color = textSecondary)
                                Spacer(modifier = Modifier.height(2.dp))
                                Row(verticalAlignment = Alignment.CenterVertically) {
                                    Text(
                                        text = "${String.format("%.1f", operatingMargin)}%",
                                        fontSize = 14.sp,
                                        fontWeight = FontWeight.Bold,
                                        color = textPrimary
                                    )
                                    Spacer(modifier = Modifier.width(4.dp))
                                    Text(
                                        text = if (operatingMargin >= 25.0) "Sehat" else "Waspada",
                                        fontSize = 10.sp,
                                        fontWeight = FontWeight.SemiBold,
                                        color = if (operatingMargin >= 25.0) StitchTertiaryDark else ApexRed
                                    )
                                }
                                Text("dari total kas masuk", fontSize = 9.sp, color = textSecondary)
                            }
                        }

                        Surface(
                            modifier = Modifier.weight(1f),
                            shape = RoundedCornerShape(10.dp),
                            color = subCardBg
                        ) {
                            Column(modifier = Modifier.padding(10.dp)) {
                                Text("Efisiensi Biaya (Opex)", fontSize = 10.sp, color = textSecondary)
                                Spacer(modifier = Modifier.height(2.dp))
                                Row(verticalAlignment = Alignment.CenterVertically) {
                                    Text(
                                        text = "${String.format("%.1f", opexEfficiency)}%",
                                        fontSize = 14.sp,
                                        fontWeight = FontWeight.Bold,
                                        color = textPrimary
                                    )
                                    Spacer(modifier = Modifier.width(4.dp))
                                    Text(
                                        text = if (opexEfficiency <= 65.0) "Optimal" else "Tinggi",
                                        fontSize = 10.sp,
                                        fontWeight = FontWeight.SemiBold,
                                        color = if (opexEfficiency <= 65.0) StitchTertiaryDark else ApexRed
                                    )
                                }
                                Text("target operasional < 65%", fontSize = 9.sp, color = textSecondary)
                            }
                        }
                    }

                    Spacer(modifier = Modifier.height(10.dp))

                    // Inflow vs Outflow Mini Pillars
                    Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        Surface(
                            modifier = Modifier.weight(1f),
                            shape = RoundedCornerShape(10.dp),
                            color = StitchTertiaryContainer
                        ) {
                            Row(
                                modifier = Modifier.padding(10.dp),
                                verticalAlignment = Alignment.CenterVertically
                            ) {
                                Box(
                                    modifier = Modifier
                                        .size(30.dp)
                                        .clip(CircleShape)
                                        .background(StitchTertiaryDark),
                                    contentAlignment = Alignment.Center
                                ) {
                                    Icon(Icons.Default.SouthWest, contentDescription = null, tint = Color.White, modifier = Modifier.size(16.dp))
                                }
                                Spacer(modifier = Modifier.width(8.dp))
                                Column {
                                    Text("Total Kas Masuk", fontSize = 10.sp, color = textSecondary)
                                    Text(Formatters.formatRupiah(totalMasuk), fontSize = 12.sp, fontWeight = FontWeight.Bold, color = StitchTertiaryDark)
                                }
                            }
                        }

                        Surface(
                            modifier = Modifier.weight(1f),
                            shape = RoundedCornerShape(10.dp),
                            color = ApexRedContainer
                        ) {
                            Row(
                                modifier = Modifier.padding(10.dp),
                                verticalAlignment = Alignment.CenterVertically
                            ) {
                                Box(
                                    modifier = Modifier
                                        .size(30.dp)
                                        .clip(CircleShape)
                                        .background(ApexRed),
                                    contentAlignment = Alignment.Center
                                ) {
                                    Icon(Icons.Default.NorthEast, contentDescription = null, tint = Color.White, modifier = Modifier.size(16.dp))
                                }
                                Spacer(modifier = Modifier.width(8.dp))
                                Column {
                                    Text("Total Kas Keluar", fontSize = 10.sp, color = textSecondary)
                                    Text(Formatters.formatRupiah(totalKeluar), fontSize = 12.sp, fontWeight = FontWeight.Bold, color = ApexRedDark)
                                }
                            }
                        }
                    }
                }
            }
        }

        // 3. Visual Dual-Series Bar Chart Card
        item {
            Card(
                colors = CardDefaults.cardColors(containerColor = cardBg),
                shape = RoundedCornerShape(16.dp),
                border = androidx.compose.foundation.BorderStroke(1.dp, borderCol),
                modifier = Modifier.fillMaxWidth()
            ) {
                Column(modifier = Modifier.padding(14.dp)) {
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.SpaceBetween,
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Column {
                            Text("Arus Kas Dual-Series", fontWeight = FontWeight.Bold, fontSize = 14.sp, color = textPrimary)
                            Text("Komparasi Realisasi Masuk vs Keluar", fontSize = 11.sp, color = textSecondary)
                        }

                        // Legend Chips
                        Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
                            Row(verticalAlignment = Alignment.CenterVertically) {
                                Box(modifier = Modifier.size(8.dp).background(GreenKasMasuk, CircleShape))
                                Spacer(modifier = Modifier.width(4.dp))
                                Text("Masuk", fontSize = 10.sp, fontWeight = FontWeight.SemiBold, color = textSecondary)
                            }
                            Row(verticalAlignment = Alignment.CenterVertically) {
                                Box(modifier = Modifier.size(8.dp).background(RedKasKeluar, CircleShape))
                                Spacer(modifier = Modifier.width(4.dp))
                                Text("Keluar", fontSize = 10.sp, fontWeight = FontWeight.SemiBold, color = textSecondary)
                            }
                        }
                    }

                    Spacer(modifier = Modifier.height(10.dp))

                    // Selected Bucket Highlight Banner (if tapped)
                    val currentSelected = selectedBucketIndex?.let { idx ->
                        if (idx in buckets.indices) buckets[idx] else null
                    }
                    if (currentSelected != null) {
                        Surface(
                            shape = RoundedCornerShape(10.dp),
                            color = subCardBg,
                            border = androidx.compose.foundation.BorderStroke(1.dp, borderCol),
                            modifier = Modifier.fillMaxWidth()
                        ) {
                            Row(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .padding(horizontal = 12.dp, vertical = 8.dp),
                                horizontalArrangement = Arrangement.SpaceBetween,
                                verticalAlignment = Alignment.CenterVertically
                            ) {
                                Column {
                                    Text(
                                        text = currentSelected.fullDateRange,
                                        fontSize = 11.sp,
                                        fontWeight = FontWeight.Bold,
                                        color = textPrimary
                                    )
                                    Text(
                                        text = "Periode: ${currentSelected.label}",
                                        fontSize = 10.sp,
                                        color = textSecondary
                                    )
                                }

                                Row(horizontalArrangement = Arrangement.spacedBy(10.dp), verticalAlignment = Alignment.CenterVertically) {
                                    Column(horizontalAlignment = Alignment.End) {
                                        Text(
                                            text = "+${Formatters.formatRupiah(currentSelected.masuk)}",
                                            fontSize = 10.sp,
                                            fontWeight = FontWeight.Bold,
                                            color = GreenKasMasuk
                                        )
                                        Text(
                                            text = "-${Formatters.formatRupiah(currentSelected.keluar)}",
                                            fontSize = 10.sp,
                                            fontWeight = FontWeight.Bold,
                                            color = RedKasKeluar
                                        )
                                    }

                                    Surface(
                                        shape = RoundedCornerShape(6.dp),
                                        color = if (currentSelected.net >= 0) GreenKasMasukBg else RedKasKeluarBg
                                    ) {
                                        Text(
                                            text = (if (currentSelected.net >= 0) "+" else "") + Formatters.formatRupiah(currentSelected.net),
                                            fontSize = 10.sp,
                                            fontWeight = FontWeight.Bold,
                                            color = if (currentSelected.net >= 0) GreenKasMasuk else RedKasKeluar,
                                            modifier = Modifier.padding(horizontal = 6.dp, vertical = 3.dp)
                                        )
                                    }
                                }
                            }
                        }
                        Spacer(modifier = Modifier.height(10.dp))
                    }

                    // Dual-Series Canvas Bar Chart
                    CashflowDualBarChart(
                        buckets = buckets,
                        selectedIndex = selectedBucketIndex,
                        onSelectBucket = { idx -> selectedBucketIndex = idx },
                        textColor = textSecondary,
                        gridColor = borderCol
                    )
                }
            }
        }

        // 4. Proporsi Pengeluaran Pabrik (Category Expense Breakdown)
        if (expenseCategories.isNotEmpty()) {
            item {
                Card(
                    colors = CardDefaults.cardColors(containerColor = cardBg),
                    shape = RoundedCornerShape(16.dp),
                    border = androidx.compose.foundation.BorderStroke(1.dp, borderCol),
                    modifier = Modifier.fillMaxWidth()
                ) {
                    Column(modifier = Modifier.padding(14.dp)) {
                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            horizontalArrangement = Arrangement.SpaceBetween,
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Column {
                                Text("Proporsi Pengeluaran Pabrik", fontWeight = FontWeight.Bold, fontSize = 14.sp, color = textPrimary)
                                Text("Total Beban: ${Formatters.formatRupiah(totalKeluar)} (100%)", fontSize = 11.sp, color = textSecondary)
                            }
                            Surface(
                                shape = RoundedCornerShape(6.dp),
                                color = subCardBg
                            ) {
                                Text("${expenseCategories.size} Kategori", fontSize = 10.sp, fontWeight = FontWeight.Bold, color = textSecondary, modifier = Modifier.padding(horizontal = 6.dp, vertical = 2.dp))
                            }
                        }

                        Spacer(modifier = Modifier.height(12.dp))

                        // Segmented Progress Bar
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .height(8.dp)
                                .clip(CircleShape)
                                .background(subCardBg)
                        ) {
                            expenseCategories.forEach { cat ->
                                Box(
                                    modifier = Modifier
                                        .fillMaxHeight()
                                        .weight(cat.percentage.coerceAtLeast(1f))
                                        .background(cat.color)
                                )
                            }
                        }

                        Spacer(modifier = Modifier.height(14.dp))

                        // Category List Items
                        Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                            expenseCategories.forEach { cat ->
                                Surface(
                                    shape = RoundedCornerShape(10.dp),
                                    color = subCardBg,
                                    modifier = Modifier.fillMaxWidth()
                                ) {
                                    Column(modifier = Modifier.padding(10.dp)) {
                                        Row(
                                            modifier = Modifier.fillMaxWidth(),
                                            horizontalArrangement = Arrangement.SpaceBetween,
                                            verticalAlignment = Alignment.CenterVertically
                                        ) {
                                            Row(verticalAlignment = Alignment.CenterVertically) {
                                                Box(modifier = Modifier.size(8.dp).background(cat.color, CircleShape))
                                                Spacer(modifier = Modifier.width(8.dp))
                                                Text(cat.category, fontSize = 12.sp, fontWeight = FontWeight.SemiBold, color = textPrimary)
                                            }
                                            Row(verticalAlignment = Alignment.CenterVertically) {
                                                Text(Formatters.formatRupiah(cat.nominal), fontSize = 12.sp, fontWeight = FontWeight.Bold, color = textPrimary)
                                                Spacer(modifier = Modifier.width(6.dp))
                                                Text("${String.format("%.1f", cat.percentage)}%", fontSize = 11.sp, fontWeight = FontWeight.Bold, color = cat.color)
                                            }
                                        }
                                        Spacer(modifier = Modifier.height(6.dp))
                                        Row(
                                            modifier = Modifier
                                                .fillMaxWidth()
                                                .height(4.dp)
                                                .clip(CircleShape)
                                                .background(cardBg)
                                        ) {
                                            Box(
                                                modifier = Modifier
                                                    .fillMaxHeight()
                                                    .weight((cat.percentage / 100f).coerceIn(0.01f, 1f))
                                                    .background(cat.color)
                                            )
                                            if (cat.percentage < 100f) {
                                                Box(
                                                    modifier = Modifier
                                                        .fillMaxHeight()
                                                        .weight((1f - (cat.percentage / 100f)).coerceAtLeast(0.01f))
                                                        .background(Color.Transparent)
                                                )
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

        // 5. Rincian Periode
        item {
            Text(
                text = "RINCIAN PERIODE (${buckets.size} DATA)",
                fontSize = 11.sp,
                fontWeight = FontWeight.Bold,
                color = textSecondary,
                letterSpacing = 0.5.sp
            )
        }

        if (buckets.isEmpty()) {
            item {
                Box(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(24.dp),
                    contentAlignment = Alignment.Center
                ) {
                    Text("Belum ada data transaksi kas", color = textSecondary, fontSize = 12.sp)
                }
            }
        } else {
            val reversedBuckets = buckets.reversed()
            items(reversedBuckets) { item ->
                Card(
                    colors = CardDefaults.cardColors(containerColor = cardBg),
                    shape = RoundedCornerShape(12.dp),
                    border = androidx.compose.foundation.BorderStroke(1.dp, borderCol),
                    modifier = Modifier.fillMaxWidth()
                ) {
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .padding(12.dp),
                        horizontalArrangement = Arrangement.SpaceBetween,
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Column {
                            Row(verticalAlignment = Alignment.CenterVertically) {
                                Text(
                                    text = item.label,
                                    fontSize = 13.sp,
                                    fontWeight = FontWeight.Bold,
                                    color = textPrimary
                                )
                                Spacer(modifier = Modifier.width(6.dp))
                                Surface(
                                    shape = RoundedCornerShape(4.dp),
                                    color = if (item.net >= 0) GreenKasMasukBg else RedKasKeluarBg
                                ) {
                                    Text(
                                        text = if (item.net >= 0) "Surplus" else "Defisit",
                                        fontSize = 9.sp,
                                        fontWeight = FontWeight.Bold,
                                        color = if (item.net >= 0) GreenKasMasuk else RedKasKeluar,
                                        modifier = Modifier.padding(horizontal = 4.dp, vertical = 2.dp)
                                    )
                                }
                            }
                            Spacer(modifier = Modifier.height(2.dp))
                            Text(
                                text = item.fullDateRange,
                                fontSize = 10.sp,
                                color = textSecondary
                            )
                        }

                        Column(horizontalAlignment = Alignment.End) {
                            Row(verticalAlignment = Alignment.CenterVertically) {
                                Text("M: ", fontSize = 10.sp, color = textSecondary)
                                Text(
                                    text = Formatters.formatRupiah(item.masuk),
                                    fontSize = 11.sp,
                                    fontWeight = FontWeight.SemiBold,
                                    color = GreenKasMasuk
                                )
                                Spacer(modifier = Modifier.width(8.dp))
                                Text("K: ", fontSize = 10.sp, color = textSecondary)
                                Text(
                                    text = Formatters.formatRupiah(item.keluar),
                                    fontSize = 11.sp,
                                    fontWeight = FontWeight.SemiBold,
                                    color = RedKasKeluar
                                )
                            }
                            Spacer(modifier = Modifier.height(2.dp))
                            Text(
                                text = "Net: " + (if (item.net >= 0) "+" else "") + Formatters.formatRupiah(item.net),
                                fontSize = 11.sp,
                                fontWeight = FontWeight.Bold,
                                color = if (item.net >= 0) GreenKasMasuk else RedKasKeluar,
                                fontFamily = FontFamily.Monospace
                            )
                        }
                    }
                }
            }
        }
    }
}

@Composable
fun CashflowDualBarChart(
    buckets: List<CashflowPeriodBucket>,
    selectedIndex: Int?,
    onSelectBucket: (Int) -> Unit,
    textColor: Color,
    gridColor: Color,
    modifier: Modifier = Modifier
) {
    if (buckets.isEmpty()) {
        Box(
            modifier = modifier
                .fillMaxWidth()
                .height(180.dp),
            contentAlignment = Alignment.Center
        ) {
            Text("Tidak ada data untuk grafik", color = textColor, fontSize = 12.sp)
        }
        return
    }

    val textMeasurer = rememberTextMeasurer()
    val rawMax = buckets.maxOfOrNull { maxOf(it.masuk, it.keluar) } ?: 0.0
    val maxVal = if (rawMax <= 0.0) 100_000.0 else rawMax

    val maxLabel = Formatters.formatRupiah(maxVal)
    val midLabel = Formatters.formatRupiah(maxVal / 2)

    val labelStyle = TextStyle(
        fontSize = 9.sp,
        color = textColor
    )

    val scrollState = rememberScrollState()
    val minItemWidth = 44.dp
    val totalWidth = (minItemWidth * buckets.size).coerceAtLeast(300.dp)

    Box(
        modifier = modifier
            .fillMaxWidth()
            .horizontalScroll(scrollState)
    ) {
        Canvas(
            modifier = Modifier
                .width(totalWidth)
                .height(190.dp)
                .pointerInput(buckets) {
                    detectTapGestures { offset ->
                        val itemWidth = size.width / buckets.size
                        val clickedIndex = (offset.x / itemWidth).toInt().coerceIn(0, buckets.size - 1)
                        onSelectBucket(clickedIndex)
                    }
                }
        ) {
            val bottomMargin = 28.dp.toPx()
            val topMargin = 20.dp.toPx()
            val plotHeight = size.height - bottomMargin - topMargin
            val itemWidth = size.width / buckets.size
            val barPairWidth = (itemWidth * 0.55f).coerceAtMost(32.dp.toPx())
            val singleBarWidth = barPairWidth / 2

            // Grid lines
            drawLine(
                color = gridColor.copy(alpha = 0.5f),
                start = Offset(0f, topMargin),
                end = Offset(size.width, topMargin),
                strokeWidth = 1.dp.toPx()
            )
            drawLine(
                color = gridColor.copy(alpha = 0.3f),
                start = Offset(0f, topMargin + plotHeight / 2),
                end = Offset(size.width, topMargin + plotHeight / 2),
                strokeWidth = 1.dp.toPx()
            )
            drawLine(
                color = gridColor,
                start = Offset(0f, topMargin + plotHeight),
                end = Offset(size.width, topMargin + plotHeight),
                strokeWidth = 1.5.dp.toPx()
            )

            // Scale labels
            drawText(
                textMeasurer = textMeasurer,
                text = maxLabel,
                topLeft = Offset(4.dp.toPx(), topMargin - 14.dp.toPx()),
                style = labelStyle
            )
            drawText(
                textMeasurer = textMeasurer,
                text = midLabel,
                topLeft = Offset(4.dp.toPx(), topMargin + (plotHeight / 2) - 14.dp.toPx()),
                style = labelStyle
            )

            // Render bars
            buckets.forEachIndexed { i, b ->
                val centerX = i * itemWidth + itemWidth / 2
                val isSelected = i == selectedIndex

                if (isSelected) {
                    drawRoundRect(
                        color = Color(0x1F690008),
                        topLeft = Offset(i * itemWidth + 2.dp.toPx(), topMargin),
                        size = Size(itemWidth - 4.dp.toPx(), plotHeight + bottomMargin),
                        cornerRadius = CornerRadius(6.dp.toPx(), 6.dp.toPx())
                    )
                }

                // Inflow Bar
                val masukHeight = ((b.masuk / maxVal) * plotHeight).toFloat().coerceIn(0f, plotHeight)
                val masukTop = topMargin + plotHeight - masukHeight
                val masukX = centerX - singleBarWidth - 1.dp.toPx()

                drawRoundRect(
                    color = GreenKasMasuk,
                    topLeft = Offset(masukX, masukTop),
                    size = Size(singleBarWidth - 1.dp.toPx(), masukHeight.coerceAtLeast(2.dp.toPx())),
                    cornerRadius = CornerRadius(3.dp.toPx(), 3.dp.toPx())
                )

                // Outflow Bar
                val keluarHeight = ((b.keluar / maxVal) * plotHeight).toFloat().coerceIn(0f, plotHeight)
                val keluarTop = topMargin + plotHeight - keluarHeight
                val keluarX = centerX + 1.dp.toPx()

                drawRoundRect(
                    color = RedKasKeluar,
                    topLeft = Offset(keluarX, keluarTop),
                    size = Size(singleBarWidth - 1.dp.toPx(), keluarHeight.coerceAtLeast(2.dp.toPx())),
                    cornerRadius = CornerRadius(3.dp.toPx(), 3.dp.toPx())
                )

                // X-Axis Label
                val labelLayout = textMeasurer.measure(
                    text = b.label,
                    style = TextStyle(
                        fontSize = 9.sp,
                        fontWeight = if (isSelected) FontWeight.Bold else FontWeight.Normal,
                        color = if (isSelected) RedKasKeluar else textColor
                    )
                )
                drawText(
                    textLayoutResult = labelLayout,
                    topLeft = Offset(
                        centerX - labelLayout.size.width / 2,
                        topMargin + plotHeight + 6.dp.toPx()
                    )
                )
            }
        }
    }
}
