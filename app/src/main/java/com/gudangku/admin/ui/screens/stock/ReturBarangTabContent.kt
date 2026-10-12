package com.gudangku.admin.ui.screens.stock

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
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.gudangku.admin.data.local.entities.ProductEntity
import com.gudangku.admin.data.local.entities.ReturBarangEntity
import com.gudangku.admin.ui.theme.*
import com.gudangku.admin.utils.Formatters

@Composable
fun ReturBarangTabContent(
    returList: List<ReturBarangEntity>,
    products: List<ProductEntity>,
    onUpdateStatus: (returId: String, newStatus: String) -> Unit,
    onDeleteRetur: (ReturBarangEntity) -> Unit,
    onOpenAddDialog: () -> Unit,
    modifier: Modifier = Modifier
) {
    val context = LocalContext.current
    val isDark = MaterialTheme.colorScheme.background.red < 0.5f

    val cardBg = if (isDark) CardDark else Color.White
    val subCardBg = if (isDark) CardDarkElevated else SurfaceContainerLow
    val borderCol = if (isDark) BorderDark else BorderLight
    val textPrimary = MaterialTheme.colorScheme.onBackground
    val textSecondary = if (isDark) TextSecondary else TextSecondaryLight
    val textTertiary = if (isDark) TextTertiary else TextTertiaryLight

    val prodMap = remember(products) { products.associateBy { it.kodeBarang } }

    var selectedStatusFilter by remember { mutableStateOf("SEMUA") } // SEMUA, Diproses, Selesai
    var searchQuery by remember { mutableStateOf("") }

    val filteredList = remember(returList, selectedStatusFilter, searchQuery) {
        returList.filter { item ->
            val matchStatus = when (selectedStatusFilter) {
                "SEMUA" -> true
                else -> item.status.equals(selectedStatusFilter, ignoreCase = true)
            }
            val prodName = prodMap[item.kodeBarang]?.namaBarang ?: ""
            val matchSearch = searchQuery.isBlank() ||
                    item.kodeBarang.contains(searchQuery, ignoreCase = true) ||
                    prodName.contains(searchQuery, ignoreCase = true) ||
                    item.alasan.contains(searchQuery, ignoreCase = true) ||
                    (item.invoiceIdAsal?.contains(searchQuery, ignoreCase = true) == true)
            matchStatus && matchSearch
        }
    }

    val totalRetur = returList.size
    val diprosesCount = returList.count { it.status.equals("Diproses", ignoreCase = true) }
    val selesaiCount = returList.count { it.status.equals("Selesai", ignoreCase = true) }
    val totalQtyDiretur = returList.sumOf { it.qty }

    Column(modifier = modifier.fillMaxWidth()) {
        // KPI OVERVIEW FOR RETUR
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = 16.dp, vertical = 6.dp),
            horizontalArrangement = Arrangement.spacedBy(8.dp)
        ) {
            // Total Retur
            Card(
                modifier = Modifier.weight(1f),
                shape = RoundedCornerShape(12.dp),
                colors = CardDefaults.cardColors(containerColor = cardBg),
                border = androidx.compose.foundation.BorderStroke(1.dp, borderCol)
            ) {
                Column(modifier = Modifier.padding(10.dp)) {
                    Text("TOTAL RETUR", fontSize = 9.sp, fontWeight = FontWeight.Bold, color = textTertiary)
                    Spacer(modifier = Modifier.height(4.dp))
                    Text("$totalRetur", fontSize = 17.sp, fontWeight = FontWeight.Bold, color = textPrimary)
                    Text("$totalQtyDiretur pcs", fontSize = 10.sp, color = textSecondary)
                }
            }

            // Diproses (Pending)
            Card(
                modifier = Modifier.weight(1f),
                shape = RoundedCornerShape(12.dp),
                colors = CardDefaults.cardColors(
                    containerColor = if (diprosesCount > 0) Color(0xFFFEF3C7) else cardBg
                ),
                border = androidx.compose.foundation.BorderStroke(1.dp, if (diprosesCount > 0) Color(0xFFF59E0B) else borderCol)
            ) {
                Column(modifier = Modifier.padding(10.dp)) {
                    Text("DIPROSES", fontSize = 9.sp, fontWeight = FontWeight.Bold, color = Color(0xFF92400E))
                    Spacer(modifier = Modifier.height(4.dp))
                    Text("$diprosesCount", fontSize = 17.sp, fontWeight = FontWeight.Bold, color = Color(0xFF92400E))
                    Text("Perlu Verifikasi", fontSize = 10.sp, color = Color(0xFFB45309))
                }
            }

            // Selesai (Restocked)
            Card(
                modifier = Modifier.weight(1f),
                shape = RoundedCornerShape(12.dp),
                colors = CardDefaults.cardColors(containerColor = cardBg),
                border = androidx.compose.foundation.BorderStroke(1.dp, borderCol)
            ) {
                Column(modifier = Modifier.padding(10.dp)) {
                    Text("SELESAI", fontSize = 9.sp, fontWeight = FontWeight.Bold, color = StitchTertiary)
                    Spacer(modifier = Modifier.height(4.dp))
                    Text("$selesaiCount", fontSize = 17.sp, fontWeight = FontWeight.Bold, color = StitchTertiary)
                    Text("Masuk Stok", fontSize = 10.sp, color = textSecondary)
                }
            }
        }

        Spacer(modifier = Modifier.height(10.dp))

        // FILTER & ACTION BAR
        Column(modifier = Modifier.padding(horizontal = 16.dp)) {
            // Search field
            OutlinedTextField(
                value = searchQuery,
                onValueChange = { searchQuery = it },
                placeholder = { Text("Cari kode SKU, alasan, atau invoice...", fontSize = 12.sp, color = textTertiary) },
                leadingIcon = { Icon(Icons.Default.Search, contentDescription = null, tint = textSecondary, modifier = Modifier.size(18.dp)) },
                trailingIcon = {
                    if (searchQuery.isNotEmpty()) {
                        IconButton(onClick = { searchQuery = "" }) {
                            Icon(Icons.Default.Clear, contentDescription = "Clear", tint = textSecondary, modifier = Modifier.size(16.dp))
                        }
                    }
                },
                modifier = Modifier.fillMaxWidth(),
                singleLine = true,
                shape = RoundedCornerShape(10.dp),
                colors = OutlinedTextFieldDefaults.colors(
                    focusedBorderColor = ApexRed,
                    unfocusedBorderColor = borderCol,
                    focusedTextColor = textPrimary,
                    unfocusedTextColor = textPrimary
                )
            )

            Spacer(modifier = Modifier.height(8.dp))

            // Status Filter Chips & Add Retur Button
            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.SpaceBetween,
                verticalAlignment = Alignment.CenterVertically
            ) {
                Row(
                    modifier = Modifier.horizontalScroll(rememberScrollState()),
                    horizontalArrangement = Arrangement.spacedBy(6.dp)
                ) {
                    listOf("SEMUA", "Diproses", "Selesai").forEach { status ->
                        val isSelected = selectedStatusFilter.equals(status, ignoreCase = true)
                        FilterChip(
                            selected = isSelected,
                            onClick = { selectedStatusFilter = status },
                            label = { Text(status, fontSize = 11.sp, fontWeight = if (isSelected) FontWeight.Bold else FontWeight.Normal) },
                            shape = RoundedCornerShape(8.dp),
                            colors = FilterChipDefaults.filterChipColors(
                                selectedContainerColor = ApexRed,
                                selectedLabelColor = Color.White
                            )
                        )
                    }
                }

                FilledTonalButton(
                    onClick = onOpenAddDialog,
                    shape = RoundedCornerShape(8.dp),
                    colors = ButtonDefaults.filledTonalButtonColors(
                        containerColor = ApexRedContainer,
                        contentColor = ApexRedDark
                    ),
                    contentPadding = PaddingValues(horizontal = 10.dp, vertical = 4.dp)
                ) {
                    Icon(Icons.Default.Add, contentDescription = null, modifier = Modifier.size(14.dp))
                    Spacer(modifier = Modifier.width(4.dp))
                    Text("Retur Baru", fontSize = 11.sp, fontWeight = FontWeight.Bold)
                }
            }
        }

        Spacer(modifier = Modifier.height(10.dp))

        // LIST OF RETUR CARDS
        if (filteredList.isEmpty()) {
            Box(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(32.dp),
                contentAlignment = Alignment.Center
            ) {
                Column(horizontalAlignment = Alignment.CenterHorizontally) {
                    Icon(Icons.Default.AssignmentReturn, contentDescription = null, tint = textTertiary, modifier = Modifier.size(48.dp))
                    Spacer(modifier = Modifier.height(8.dp))
                    Text("Belum ada data retur barang", fontWeight = FontWeight.Bold, fontSize = 14.sp, color = textPrimary)
                    Text("Klik '+ Retur Baru' untuk mencatat barang retur dari pelanggan", fontSize = 11.sp, color = textSecondary)
                }
            }
        } else {
            LazyColumn(
                modifier = Modifier.fillMaxWidth(),
                contentPadding = PaddingValues(horizontal = 16.dp, vertical = 6.dp),
                verticalArrangement = Arrangement.spacedBy(10.dp)
            ) {
                items(filteredList, key = { it.id }) { item ->
                    val prod = prodMap[item.kodeBarang]
                    val isSelesai = item.status.equals("Selesai", ignoreCase = true)

                    Card(
                        modifier = Modifier.fillMaxWidth(),
                        shape = RoundedCornerShape(12.dp),
                        colors = CardDefaults.cardColors(containerColor = cardBg),
                        border = androidx.compose.foundation.BorderStroke(1.dp, borderCol)
                    ) {
                        Column(modifier = Modifier.padding(14.dp)) {
                            // Top Row: Date, ID, Status Badge
                            Row(
                                modifier = Modifier.fillMaxWidth(),
                                horizontalArrangement = Arrangement.SpaceBetween,
                                verticalAlignment = Alignment.CenterVertically
                            ) {
                                Row(verticalAlignment = Alignment.CenterVertically) {
                                    Icon(Icons.Default.Event, contentDescription = null, tint = textTertiary, modifier = Modifier.size(14.dp))
                                    Spacer(modifier = Modifier.width(4.dp))
                                    Text(item.tanggal, fontSize = 11.sp, color = textSecondary)
                                    if (!item.invoiceIdAsal.isNullOrBlank()) {
                                        Spacer(modifier = Modifier.width(8.dp))
                                        Surface(
                                            shape = RoundedCornerShape(4.dp),
                                            color = subCardBg
                                        ) {
                                            Text(
                                                text = "Inv: ${item.invoiceIdAsal}",
                                                fontFamily = FontFamily.Monospace,
                                                fontSize = 10.sp,
                                                color = ApexRed,
                                                modifier = Modifier.padding(horizontal = 4.dp, vertical = 2.dp)
                                            )
                                        }
                                    }
                                }

                                Surface(
                                    shape = RoundedCornerShape(6.dp),
                                    color = if (isSelesai) StitchTertiaryContainer else Color(0xFFFEF3C7)
                                ) {
                                    Text(
                                        text = item.status.uppercase(),
                                        fontSize = 10.sp,
                                        fontWeight = FontWeight.Bold,
                                        color = if (isSelesai) StitchTertiary else Color(0xFF92400E),
                                        modifier = Modifier.padding(horizontal = 8.dp, vertical = 3.dp)
                                    )
                                }
                            }

                            Spacer(modifier = Modifier.height(8.dp))

                            // Product details & Qty
                            Row(
                                modifier = Modifier.fillMaxWidth(),
                                horizontalArrangement = Arrangement.SpaceBetween,
                                verticalAlignment = Alignment.CenterVertically
                            ) {
                                Column(modifier = Modifier.weight(1f)) {
                                    Text(
                                        text = prod?.namaBarang ?: item.kodeBarang,
                                        fontSize = 14.sp,
                                        fontWeight = FontWeight.Bold,
                                        color = textPrimary
                                    )
                                    Text(
                                        text = "SKU: ${item.kodeBarang}",
                                        fontFamily = FontFamily.Monospace,
                                        fontSize = 11.sp,
                                        color = textSecondary
                                    )
                                }

                                Surface(
                                    shape = RoundedCornerShape(8.dp),
                                    color = ApexRedContainer
                                ) {
                                    Text(
                                        text = "+${Formatters.formatNumber(item.qty)} pcs",
                                        fontSize = 13.sp,
                                        fontWeight = FontWeight.Bold,
                                        color = ApexRedDark,
                                        modifier = Modifier.padding(horizontal = 10.dp, vertical = 4.dp)
                                    )
                                }
                            }

                            Spacer(modifier = Modifier.height(8.dp))
                            HorizontalDivider(color = borderCol, thickness = 0.6.dp)
                            Spacer(modifier = Modifier.height(8.dp))

                            // Reason Note & Bottom Action
                            Row(
                                modifier = Modifier.fillMaxWidth(),
                                horizontalArrangement = Arrangement.SpaceBetween,
                                verticalAlignment = Alignment.CenterVertically
                            ) {
                                Row(
                                    verticalAlignment = Alignment.CenterVertically,
                                    modifier = Modifier.weight(1f)
                                ) {
                                    Icon(Icons.Default.ReportProblem, contentDescription = null, tint = ApexRed, modifier = Modifier.size(14.dp))
                                    Spacer(modifier = Modifier.width(6.dp))
                                    Text(
                                        text = item.alasan,
                                        fontSize = 11.sp,
                                        color = textSecondary,
                                        maxLines = 2
                                    )
                                }

                                Row(verticalAlignment = Alignment.CenterVertically) {
                                    if (!isSelesai) {
                                        Button(
                                            onClick = {
                                                onUpdateStatus(item.id, "Selesai")
                                                Toast.makeText(context, "Retur ${item.kodeBarang} ditandai selesai! Stok dikembalikan.", Toast.LENGTH_SHORT).show()
                                            },
                                            shape = RoundedCornerShape(6.dp),
                                            colors = ButtonDefaults.buttonColors(containerColor = StitchTertiary),
                                            contentPadding = PaddingValues(horizontal = 8.dp, vertical = 3.dp)
                                        ) {
                                            Icon(Icons.Default.Check, contentDescription = null, modifier = Modifier.size(12.dp))
                                            Spacer(modifier = Modifier.width(3.dp))
                                            Text("Tandai Selesai", fontSize = 10.sp, fontWeight = FontWeight.Bold)
                                        }
                                        Spacer(modifier = Modifier.width(4.dp))
                                    }

                                    IconButton(
                                        onClick = { onDeleteRetur(item) },
                                        modifier = Modifier.size(28.dp)
                                    ) {
                                        Icon(Icons.Default.DeleteOutline, contentDescription = "Hapus", tint = textTertiary, modifier = Modifier.size(16.dp))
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
