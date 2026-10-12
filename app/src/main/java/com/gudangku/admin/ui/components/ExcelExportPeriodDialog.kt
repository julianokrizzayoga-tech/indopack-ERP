package com.gudangku.admin.ui.components

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.itemsIndexed
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.CalendarMonth
import androidx.compose.material.icons.filled.Check
import androidx.compose.material.icons.filled.FileDownload
import androidx.compose.material.icons.filled.TableChart
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import com.gudangku.admin.ui.theme.*
import java.util.Calendar

enum class ExportPeriodMode {
    BULAN_INI,
    PILIH_BULAN_TAHUN,
    SEMUA_DATA_TAHUN
}

private val NAMA_BULAN = listOf(
    "Januari", "Februari", "Maret", "April",
    "Mei", "Juni", "Juli", "Agustus",
    "September", "Oktober", "November", "Desember"
)

private val NAMA_BULAN_SINGKAT = listOf(
    "Jan", "Feb", "Mar", "Apr",
    "Mei", "Jun", "Jul", "Agu",
    "Sep", "Okt", "Nov", "Des"
)

@Composable
fun ExcelExportPeriodDialog(
    onDismiss: () -> Unit,
    onConfirm: ((startDate: String, endDate: String, labelPeriode: String) -> Unit)? = null,
    onExport: ((startDate: String, endDate: String, labelPeriode: String) -> Unit)? = null
) {
    val handleExport: (String, String, String) -> Unit = { s, e, l ->
        onExport?.invoke(s, e, l) ?: onConfirm?.invoke(s, e, l)
    }
    val cal = remember { Calendar.getInstance() }
    val currentYear = remember { cal.get(Calendar.YEAR) }
    val currentMonth = remember { cal.get(Calendar.MONTH) } // 0..11

    var selectedMode by remember { mutableStateOf(ExportPeriodMode.BULAN_INI) }
    var selectedYear by remember { mutableStateOf(currentYear) }
    var selectedMonth by remember { mutableStateOf(currentMonth) }

    val isDark = MaterialTheme.colorScheme.background.red < 0.5f
    val cardBg = if (isDark) CardDark else Color.White
    val subCardBg = if (isDark) CardDarkElevated else SurfaceContainerLow
    val borderCol = if (isDark) BorderDark else BorderLight
    val textPrimary = MaterialTheme.colorScheme.onBackground
    val textSecondary = if (isDark) TextSecondary else TextSecondaryLight

    val excelGreen = Color(0xFF107C41)

    val availableYears = listOf(currentYear - 2, currentYear - 1, currentYear, currentYear + 1)

    Dialog(onDismissRequest = onDismiss) {
        Surface(
            shape = RoundedCornerShape(20.dp),
            color = cardBg,
            border = androidx.compose.foundation.BorderStroke(1.dp, borderCol),
            modifier = Modifier
                .fillMaxWidth()
                .wrapContentHeight()
        ) {
            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(20.dp)
            ) {
                // Header
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    modifier = Modifier.fillMaxWidth()
                ) {
                    Box(
                        modifier = Modifier
                            .size(40.dp)
                            .clip(RoundedCornerShape(10.dp))
                            .background(excelGreen.copy(alpha = 0.12f)),
                        contentAlignment = Alignment.Center
                    ) {
                        Icon(
                            imageVector = Icons.Default.TableChart,
                            contentDescription = null,
                            tint = excelGreen,
                            modifier = Modifier.size(22.dp)
                        )
                    }
                    Spacer(modifier = Modifier.width(12.dp))
                    Column {
                        Text(
                            text = "Filter Periode Ekspor",
                            fontSize = 16.sp,
                            fontWeight = FontWeight.Bold,
                            color = textPrimary
                        )
                        Text(
                            text = "Pilih jangkauan data untuk file Excel (.xlsx)",
                            fontSize = 11.sp,
                            color = textSecondary
                        )
                    }
                }

                Spacer(modifier = Modifier.height(18.dp))

                // OPSI 1: Bulan Ini
                PeriodOptionCard(
                    title = "Bulan Ini",
                    subtitle = "${NAMA_BULAN[currentMonth]} $currentYear (Bulan Berjalan)",
                    isSelected = selectedMode == ExportPeriodMode.BULAN_INI,
                    activeColor = excelGreen,
                    cardBg = subCardBg,
                    borderCol = borderCol,
                    textPrimary = textPrimary,
                    textSecondary = textSecondary,
                    onClick = { selectedMode = ExportPeriodMode.BULAN_INI }
                )

                Spacer(modifier = Modifier.height(8.dp))

                // OPSI 2: Pilih Bulan & Tahun
                PeriodOptionCard(
                    title = "Pilih Bulan & Tahun",
                    subtitle = "${NAMA_BULAN[selectedMonth]} $selectedYear",
                    isSelected = selectedMode == ExportPeriodMode.PILIH_BULAN_TAHUN,
                    activeColor = excelGreen,
                    cardBg = subCardBg,
                    borderCol = borderCol,
                    textPrimary = textPrimary,
                    textSecondary = textSecondary,
                    onClick = { selectedMode = ExportPeriodMode.PILIH_BULAN_TAHUN }
                )

                // Sub-selector jika Opsi 2 aktif
                AnimatedVisibility(visible = selectedMode == ExportPeriodMode.PILIH_BULAN_TAHUN) {
                    Column(
                        modifier = Modifier
                            .fillMaxWidth()
                            .padding(top = 10.dp, bottom = 4.dp)
                            .clip(RoundedCornerShape(12.dp))
                            .background(subCardBg)
                            .padding(12.dp)
                    ) {
                        // Pemilih Tahun
                        Text(
                            text = "Pilih Tahun:",
                            fontSize = 11.sp,
                            fontWeight = FontWeight.SemiBold,
                            color = textSecondary
                        )
                        Spacer(modifier = Modifier.height(6.dp))
                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            horizontalArrangement = Arrangement.spacedBy(6.dp)
                        ) {
                            availableYears.forEach { yr ->
                                val isYrSelected = selectedYear == yr
                                Box(
                                    modifier = Modifier
                                        .weight(1f)
                                        .clip(RoundedCornerShape(6.dp))
                                        .background(if (isYrSelected) excelGreen else cardBg)
                                        .border(0.5.dp, if (isYrSelected) excelGreen else borderCol, RoundedCornerShape(6.dp))
                                        .clickable { selectedYear = yr }
                                        .padding(vertical = 6.dp),
                                    contentAlignment = Alignment.Center
                                ) {
                                    Text(
                                        text = yr.toString(),
                                        fontSize = 11.sp,
                                        fontWeight = if (isYrSelected) FontWeight.Bold else FontWeight.Medium,
                                        color = if (isYrSelected) Color.White else textPrimary
                                    )
                                }
                            }
                        }

                        Spacer(modifier = Modifier.height(10.dp))

                        // Pemilih 12 Bulan (Grid 4x3)
                        Text(
                            text = "Pilih Bulan:",
                            fontSize = 11.sp,
                            fontWeight = FontWeight.SemiBold,
                            color = textSecondary
                        )
                        Spacer(modifier = Modifier.height(6.dp))
                        Column(verticalArrangement = Arrangement.spacedBy(5.dp)) {
                            for (row in 0 until 3) {
                                Row(
                                    modifier = Modifier.fillMaxWidth(),
                                    horizontalArrangement = Arrangement.spacedBy(5.dp)
                                ) {
                                    for (col in 0 until 4) {
                                        val mIdx = row * 4 + col
                                        val isMoSelected = selectedMonth == mIdx
                                        Box(
                                            modifier = Modifier
                                                .weight(1f)
                                                .clip(RoundedCornerShape(6.dp))
                                                .background(if (isMoSelected) excelGreen else cardBg)
                                                .border(0.5.dp, if (isMoSelected) excelGreen else borderCol, RoundedCornerShape(6.dp))
                                                .clickable { selectedMonth = mIdx }
                                                .padding(vertical = 6.dp),
                                            contentAlignment = Alignment.Center
                                        ) {
                                            Text(
                                                text = NAMA_BULAN_SINGKAT[mIdx],
                                                fontSize = 11.sp,
                                                fontWeight = if (isMoSelected) FontWeight.Bold else FontWeight.Medium,
                                                color = if (isMoSelected) Color.White else textPrimary
                                            )
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                Spacer(modifier = Modifier.height(8.dp))

                // OPSI 3: Semua Data (1 Tahun Penuh)
                PeriodOptionCard(
                    title = "Semua Data (1 Tahun)",
                    subtitle = "12 Bulan Lengkap (Tahun $selectedYear)",
                    isSelected = selectedMode == ExportPeriodMode.SEMUA_DATA_TAHUN,
                    activeColor = excelGreen,
                    cardBg = subCardBg,
                    borderCol = borderCol,
                    textPrimary = textPrimary,
                    textSecondary = textSecondary,
                    onClick = { selectedMode = ExportPeriodMode.SEMUA_DATA_TAHUN }
                )

                // Sub-selector jika Opsi 3 aktif (Pilih Tahun saja)
                AnimatedVisibility(visible = selectedMode == ExportPeriodMode.SEMUA_DATA_TAHUN) {
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .padding(top = 10.dp, bottom = 4.dp),
                        horizontalArrangement = Arrangement.spacedBy(6.dp)
                    ) {
                        availableYears.forEach { yr ->
                            val isYrSelected = selectedYear == yr
                            Box(
                                modifier = Modifier
                                    .weight(1f)
                                    .clip(RoundedCornerShape(8.dp))
                                    .background(if (isYrSelected) excelGreen else subCardBg)
                                    .border(0.5.dp, if (isYrSelected) excelGreen else borderCol, RoundedCornerShape(8.dp))
                                    .clickable { selectedYear = yr }
                                    .padding(vertical = 8.dp),
                                contentAlignment = Alignment.Center
                            ) {
                                Text(
                                    text = yr.toString(),
                                    fontSize = 12.sp,
                                    fontWeight = if (isYrSelected) FontWeight.Bold else FontWeight.Medium,
                                    color = if (isYrSelected) Color.White else textPrimary
                                )
                            }
                        }
                    }
                }

                Spacer(modifier = Modifier.height(22.dp))

                // Action Buttons
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.spacedBy(8.dp)
                ) {
                    OutlinedButton(
                        onClick = onDismiss,
                        modifier = Modifier.weight(1f),
                        shape = RoundedCornerShape(10.dp),
                        contentPadding = PaddingValues(vertical = 10.dp)
                    ) {
                        Text("Batal", fontSize = 12.sp, color = textSecondary)
                    }

                    Button(
                        onClick = {
                            val (sDate, eDate, label) = when (selectedMode) {
                                ExportPeriodMode.BULAN_INI -> {
                                    val start = String.format("%04d-%02d-01", currentYear, currentMonth + 1)
                                    val maxDay = cal.getActualMaximum(Calendar.DAY_OF_MONTH)
                                    val end = String.format("%04d-%02d-%02d", currentYear, currentMonth + 1, maxDay)
                                    Triple(start, end, "${NAMA_BULAN[currentMonth]} $currentYear")
                                }
                                ExportPeriodMode.PILIH_BULAN_TAHUN -> {
                                    val tempCal = Calendar.getInstance().apply {
                                        set(Calendar.YEAR, selectedYear)
                                        set(Calendar.MONTH, selectedMonth)
                                        set(Calendar.DAY_OF_MONTH, 1)
                                    }
                                    val start = String.format("%04d-%02d-01", selectedYear, selectedMonth + 1)
                                    val maxDay = tempCal.getActualMaximum(Calendar.DAY_OF_MONTH)
                                    val end = String.format("%04d-%02d-%02d", selectedYear, selectedMonth + 1, maxDay)
                                    Triple(start, end, "${NAMA_BULAN[selectedMonth]} $selectedYear")
                                }
                                ExportPeriodMode.SEMUA_DATA_TAHUN -> {
                                    val start = "$selectedYear-01-01"
                                    val end = "$selectedYear-12-31"
                                    Triple(start, end, "Tahun $selectedYear")
                                }
                            }
                            handleExport(sDate, eDate, label)
                        },
                        modifier = Modifier.weight(1.8f),
                        shape = RoundedCornerShape(10.dp),
                        colors = ButtonDefaults.buttonColors(containerColor = excelGreen),
                        contentPadding = PaddingValues(vertical = 10.dp)
                    ) {
                        Icon(Icons.Default.FileDownload, contentDescription = null, modifier = Modifier.size(16.dp))
                        Spacer(modifier = Modifier.width(6.dp))
                        Text("Download Excel", fontSize = 12.sp, fontWeight = FontWeight.Bold, color = Color.White)
                    }
                }
            }
        }
    }
}

@Composable
private fun PeriodOptionCard(
    title: String,
    subtitle: String,
    isSelected: Boolean,
    activeColor: Color,
    cardBg: Color,
    borderCol: Color,
    textPrimary: Color,
    textSecondary: Color,
    onClick: () -> Unit
) {
    Surface(
        shape = RoundedCornerShape(12.dp),
        color = cardBg,
        border = androidx.compose.foundation.BorderStroke(
            width = if (isSelected) 1.5.dp else 1.dp,
            color = if (isSelected) activeColor else borderCol
        ),
        modifier = Modifier
            .fillMaxWidth()
            .clickable { onClick() }
    ) {
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = 14.dp, vertical = 10.dp),
            verticalAlignment = Alignment.CenterVertically
        ) {
            Box(
                modifier = Modifier
                    .size(18.dp)
                    .clip(CircleShape)
                    .background(if (isSelected) activeColor else Color.Transparent)
                    .border(1.5.dp, if (isSelected) activeColor else textSecondary.copy(alpha = 0.5f), CircleShape),
                contentAlignment = Alignment.Center
            ) {
                if (isSelected) {
                    Icon(
                        imageVector = Icons.Default.Check,
                        contentDescription = null,
                        tint = Color.White,
                        modifier = Modifier.size(11.dp)
                    )
                }
            }

            Spacer(modifier = Modifier.width(12.dp))

            Column {
                Text(
                    text = title,
                    fontSize = 13.sp,
                    fontWeight = if (isSelected) FontWeight.Bold else FontWeight.SemiBold,
                    color = textPrimary
                )
                Text(
                    text = subtitle,
                    fontSize = 11.sp,
                    color = textSecondary
                )
            }
        }
    }
}
