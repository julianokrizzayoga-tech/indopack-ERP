package com.gudangku.admin.ui.components

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Schedule
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.gudangku.admin.ui.theme.ApexRed
import java.util.Locale
import kotlin.math.roundToInt

/**
 * Komponen Pengaturan Jam Target Digital yang dapat Digeser-geser (Slider).
 * Menggantikan input teks biasa dengan pemilih jam digital interaktif (Jam 00-23 & Menit 00-55).
 */
@Composable
fun DigitalTimePickerSlider(
    timeString: String,
    onTimeChange: (String) -> Unit,
    modifier: Modifier = Modifier,
    label: String = "Jam Target Deadline (WIB)"
) {
    val parts = remember(timeString) { timeString.split(":") }
    var hour by remember(timeString) {
        mutableIntStateOf(parts.getOrNull(0)?.toIntOrNull()?.coerceIn(0, 23) ?: 17)
    }
    var minute by remember(timeString) {
        mutableIntStateOf(parts.getOrNull(1)?.toIntOrNull()?.coerceIn(0, 59) ?: 0)
    }

    fun updateFormatted(h: Int, m: Int) {
        hour = h
        minute = m
        val formatted = String.format(Locale.US, "%02d:%02d", h, m)
        onTimeChange(formatted)
    }

    Surface(
        shape = RoundedCornerShape(12.dp),
        color = MaterialTheme.colorScheme.surfaceVariant.copy(alpha = 0.5f),
        border = androidx.compose.foundation.BorderStroke(1.dp, MaterialTheme.colorScheme.outlineVariant.copy(alpha = 0.5f)),
        modifier = modifier.fillMaxWidth()
    ) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .padding(12.dp),
            verticalArrangement = Arrangement.spacedBy(8.dp)
        ) {
            // Header: Label & Live Digital Display
            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.SpaceBetween,
                verticalAlignment = Alignment.CenterVertically
            ) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Icon(
                        imageVector = Icons.Default.Schedule,
                        contentDescription = null,
                        tint = ApexRed,
                        modifier = Modifier.size(16.dp)
                    )
                    Spacer(modifier = Modifier.width(6.dp))
                    Text(
                        text = label,
                        fontSize = 11.sp,
                        fontWeight = FontWeight.SemiBold,
                        color = MaterialTheme.colorScheme.onSurface
                    )
                }

                // Digital Time Badge
                Surface(
                    shape = RoundedCornerShape(8.dp),
                    color = ApexRed.copy(alpha = 0.12f),
                    border = androidx.compose.foundation.BorderStroke(1.dp, ApexRed.copy(alpha = 0.4f))
                ) {
                    Text(
                        text = "${String.format(Locale.US, "%02d:%02d", hour, minute)} WIB",
                        fontSize = 13.sp,
                        fontWeight = FontWeight.ExtraBold,
                        fontFamily = FontFamily.Monospace,
                        color = ApexRed,
                        modifier = Modifier.padding(horizontal = 8.dp, vertical = 3.dp)
                    )
                }
            }

            // Slider 1: Jam (00 - 23)
            Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.SpaceBetween,
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Text("Geser Jam:", fontSize = 10.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                    Text("${String.format(Locale.US, "%02d", hour)}:00", fontSize = 10.sp, fontWeight = FontWeight.Bold, color = ApexRed)
                }
                Slider(
                    value = hour.toFloat(),
                    onValueChange = { updateFormatted(it.roundToInt(), minute) },
                    valueRange = 0f..23f,
                    steps = 22,
                    colors = SliderDefaults.colors(
                        thumbColor = ApexRed,
                        activeTrackColor = ApexRed,
                        inactiveTrackColor = MaterialTheme.colorScheme.surfaceVariant
                    ),
                    modifier = Modifier.height(28.dp)
                )
            }

            // Slider 2: Menit (00 - 55 dalam kelipatan 5)
            Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.SpaceBetween,
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Text("Geser Menit:", fontSize = 10.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                    Text("${String.format(Locale.US, "%02d", minute)} Menit", fontSize = 10.sp, fontWeight = FontWeight.Bold, color = ApexRed)
                }
                Slider(
                    value = minute.toFloat(),
                    onValueChange = {
                        val roundedMin = (it / 5).roundToInt() * 5
                        updateFormatted(hour, roundedMin.coerceIn(0, 55))
                    },
                    valueRange = 0f..55f,
                    steps = 10,
                    colors = SliderDefaults.colors(
                        thumbColor = ApexRed,
                        activeTrackColor = ApexRed,
                        inactiveTrackColor = MaterialTheme.colorScheme.surfaceVariant
                    ),
                    modifier = Modifier.height(28.dp)
                )
            }

            // Preset Jam Cepat (Quick Chips)
            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.spacedBy(6.dp),
                verticalAlignment = Alignment.CenterVertically
            ) {
                Text("Preset:", fontSize = 9.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                listOf("08:00", "12:00", "16:00", "19:00", "22:00").forEach { preset ->
                    val isSel = String.format(Locale.US, "%02d:%02d", hour, minute) == preset
                    Surface(
                        shape = RoundedCornerShape(6.dp),
                        color = if (isSel) ApexRed else MaterialTheme.colorScheme.surface,
                        border = androidx.compose.foundation.BorderStroke(0.8.dp, if (isSel) ApexRed else MaterialTheme.colorScheme.outlineVariant),
                        modifier = Modifier.clickable {
                            val p = preset.split(":")
                            val ph = p[0].toIntOrNull() ?: 12
                            val pm = p[1].toIntOrNull() ?: 0
                            updateFormatted(ph, pm)
                        }
                    ) {
                        Text(
                            text = preset,
                            fontSize = 9.sp,
                            fontWeight = if (isSel) FontWeight.Bold else FontWeight.Normal,
                            color = if (isSel) Color.White else MaterialTheme.colorScheme.onSurface,
                            modifier = Modifier.padding(horizontal = 6.dp, vertical = 2.dp)
                        )
                    }
                }
            }
        }
    }
}
