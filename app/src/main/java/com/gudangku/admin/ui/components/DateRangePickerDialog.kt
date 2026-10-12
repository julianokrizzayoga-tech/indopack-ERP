package com.gudangku.admin.ui.components

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.CalendarMonth
import androidx.compose.material.icons.filled.Check
import androidx.compose.material.icons.filled.Close
import androidx.compose.material3.*
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import com.gudangku.admin.ui.theme.*
import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Locale
import java.util.TimeZone

private fun isoToUtcMillis(iso: String?): Long? = try {
    if (iso.isNullOrBlank()) null else SimpleDateFormat("yyyy-MM-dd", Locale.US)
        .apply { timeZone = TimeZone.getTimeZone("UTC") }.parse(iso)?.time
} catch (e: Exception) { null }

private fun utcMillisToIso(ms: Long): String =
    SimpleDateFormat("yyyy-MM-dd", Locale.US).apply { timeZone = TimeZone.getTimeZone("UTC") }.format(ms)

/** Format "yyyy-MM-dd" -> "dd MMM yyyy" (Indonesia). */
fun formatIsoShort(iso: String): String = try {
    val d = SimpleDateFormat("yyyy-MM-dd", Locale.US).parse(iso)
    SimpleDateFormat("dd MMM yyyy", Locale("id", "ID")).format(d!!)
} catch (e: Exception) { iso }

/** Label rentang, mis. "01 Okt 2026 - 15 Okt 2026". */
fun formatIsoRange(startIso: String, endIso: String): String =
    if (startIso == endIso) formatIsoShort(startIso) else "${formatIsoShort(startIso)} - ${formatIsoShort(endIso)}"

/**
 * Dialog pemilih rentang tanggal yang proporsional, kompak, dan modern.
 * Dirancang agar tidak memenuhi seluruh layar ponsel dan memiliki quick preset.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun DateRangePickerDialog(
    initialStartIso: String? = null,
    initialEndIso: String? = null,
    onDismiss: () -> Unit,
    onConfirm: (startIso: String, endIso: String) -> Unit
) {
    val state = rememberDateRangePickerState(
        initialSelectedStartDateMillis = remember { isoToUtcMillis(initialStartIso) },
        initialSelectedEndDateMillis = remember { isoToUtcMillis(initialEndIso) }
    )
    val start = state.selectedStartDateMillis
    val end = state.selectedEndDateMillis

    val isDark = MaterialTheme.colorScheme.background.red < 0.5f
    val cardBg = if (isDark) CardDark else Color.White
    val subCardBg = if (isDark) CardDarkElevated else SurfaceContainerLow
    val borderCol = if (isDark) BorderDark else BorderLight
    val textPrimary = MaterialTheme.colorScheme.onBackground
    val textSecondary = if (isDark) TextSecondary else TextSecondaryLight

    val startFormatted = start?.let { utcMillisToIso(it) }?.let { formatIsoShort(it) } ?: "Pilih awal"
    val endFormatted = end?.let { utcMillisToIso(it) }?.let { formatIsoShort(it) } ?: startFormatted

    fun applyPreset(daysBack: Int) {
        val cal = Calendar.getInstance(TimeZone.getTimeZone("UTC"))
        val endMs = cal.timeInMillis
        cal.add(Calendar.DAY_OF_YEAR, -daysBack)
        val startMs = cal.timeInMillis
        state.setSelection(startMs, endMs)
    }

    fun applyMonthPreset() {
        val cal = Calendar.getInstance(TimeZone.getTimeZone("UTC"))
        val endMs = cal.timeInMillis
        cal.set(Calendar.DAY_OF_MONTH, 1)
        val startMs = cal.timeInMillis
        state.setSelection(startMs, endMs)
    }

    Dialog(
        onDismissRequest = onDismiss,
        properties = DialogProperties(usePlatformDefaultWidth = false)
    ) {
        Surface(
            modifier = Modifier
                .fillMaxWidth(0.94f)
                .widthIn(max = 380.dp)
                .wrapContentHeight()
                .padding(vertical = 16.dp),
            shape = RoundedCornerShape(20.dp),
            color = cardBg,
            border = androidx.compose.foundation.BorderStroke(1.dp, borderCol),
            shadowElevation = 10.dp
        ) {
            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(14.dp),
                verticalArrangement = Arrangement.spacedBy(10.dp)
            ) {
                // 1. Header Kompak & Modern
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.SpaceBetween,
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Surface(
                            shape = CircleShape,
                            color = ApexRedContainer,
                            modifier = Modifier.size(32.dp)
                        ) {
                            Box(contentAlignment = Alignment.Center) {
                                Icon(Icons.Default.CalendarMonth, contentDescription = null, tint = ApexRedDark, modifier = Modifier.size(18.dp))
                            }
                        }
                        Spacer(modifier = Modifier.width(8.dp))
                        Column {
                            Text(
                                text = "Pilih Periode",
                                fontSize = 15.sp,
                                fontWeight = FontWeight.Bold,
                                color = textPrimary
                            )
                            Text(
                                text = "$startFormatted  →  $endFormatted",
                                fontSize = 11.sp,
                                fontWeight = FontWeight.SemiBold,
                                color = if (start != null) ApexRed else textSecondary
                            )
                        }
                    }

                    IconButton(
                        onClick = onDismiss,
                        modifier = Modifier.size(32.dp)
                    ) {
                        Icon(Icons.Default.Close, contentDescription = "Tutup", tint = textSecondary, modifier = Modifier.size(18.dp))
                    }
                }

                // 2. Quick Preset Chips (Hemat Waktu)
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .horizontalScroll(rememberScrollState()),
                    horizontalArrangement = Arrangement.spacedBy(6.dp)
                ) {
                    Surface(
                        shape = RoundedCornerShape(16.dp),
                        color = subCardBg,
                        border = androidx.compose.foundation.BorderStroke(1.dp, borderCol),
                        modifier = Modifier.clickable { applyPreset(0) }
                    ) {
                        Text("Hari Ini", fontSize = 11.sp, fontWeight = FontWeight.SemiBold, color = textPrimary, modifier = Modifier.padding(horizontal = 10.dp, vertical = 5.dp))
                    }
                    Surface(
                        shape = RoundedCornerShape(16.dp),
                        color = subCardBg,
                        border = androidx.compose.foundation.BorderStroke(1.dp, borderCol),
                        modifier = Modifier.clickable { applyPreset(6) }
                    ) {
                        Text("7 Hari", fontSize = 11.sp, fontWeight = FontWeight.SemiBold, color = textPrimary, modifier = Modifier.padding(horizontal = 10.dp, vertical = 5.dp))
                    }
                    Surface(
                        shape = RoundedCornerShape(16.dp),
                        color = subCardBg,
                        border = androidx.compose.foundation.BorderStroke(1.dp, borderCol),
                        modifier = Modifier.clickable { applyPreset(29) }
                    ) {
                        Text("30 Hari", fontSize = 11.sp, fontWeight = FontWeight.SemiBold, color = textPrimary, modifier = Modifier.padding(horizontal = 10.dp, vertical = 5.dp))
                    }
                    Surface(
                        shape = RoundedCornerShape(16.dp),
                        color = subCardBg,
                        border = androidx.compose.foundation.BorderStroke(1.dp, borderCol),
                        modifier = Modifier.clickable { applyMonthPreset() }
                    ) {
                        Text("Bulan Ini", fontSize = 11.sp, fontWeight = FontWeight.SemiBold, color = textPrimary, modifier = Modifier.padding(horizontal = 10.dp, vertical = 5.dp))
                    }
                }

                // 3. Kalender DateRangePicker (Headline & Title di-null agar ringkas dan pas dimensinya)
                Box(
                    modifier = Modifier
                        .fillMaxWidth()
                        .height(340.dp)
                ) {
                    DateRangePicker(
                        state = state,
                        modifier = Modifier.fillMaxSize(),
                        showModeToggle = false,
                        title = null,
                        headline = null,
                        colors = DatePickerDefaults.colors(
                            selectedDayContainerColor = ApexRed,
                            todayDateBorderColor = ApexRed,
                            dayInSelectionRangeContainerColor = ApexRed.copy(alpha = 0.18f),
                            selectedDayContentColor = Color.White
                        )
                    )
                }

                // 4. Action Buttons (Batal & Terapkan)
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    OutlinedButton(
                        onClick = onDismiss,
                        shape = RoundedCornerShape(10.dp),
                        border = androidx.compose.foundation.BorderStroke(1.dp, borderCol),
                        modifier = Modifier.weight(1f).height(42.dp)
                    ) {
                        Text("Batal", fontSize = 12.sp, fontWeight = FontWeight.SemiBold, color = textSecondary)
                    }

                    Button(
                        onClick = {
                            val s = utcMillisToIso(start!!)
                            val e = utcMillisToIso(end ?: start)
                            onConfirm(s, e)
                        },
                        enabled = start != null,
                        colors = ButtonDefaults.buttonColors(containerColor = ApexRed),
                        shape = RoundedCornerShape(10.dp),
                        modifier = Modifier.weight(1.5f).height(42.dp)
                    ) {
                        Icon(Icons.Default.Check, contentDescription = null, modifier = Modifier.size(16.dp))
                        Spacer(modifier = Modifier.width(4.dp))
                        Text("Terapkan Periode", fontWeight = FontWeight.Bold, fontSize = 12.sp)
                    }
                }
            }
        }
    }
}
