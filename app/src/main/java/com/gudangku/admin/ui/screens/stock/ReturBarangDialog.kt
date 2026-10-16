package com.gudangku.admin.ui.screens.stock

import android.app.DatePickerDialog
import androidx.compose.ui.platform.LocalContext
import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Locale
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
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
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import com.gudangku.admin.data.local.entities.InvoiceEntity
import com.gudangku.admin.data.local.entities.ProductEntity
import com.gudangku.admin.ui.theme.*
import com.gudangku.admin.utils.Formatters

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun ReturBarangDialog(
    products: List<ProductEntity>,
    invoices: List<InvoiceEntity>,
    onDismiss: () -> Unit,
    onSave: (
        kodeBarang: String,
        qty: Int,
        tanggal: String,
        alasan: String,
        invoiceIdAsal: String?,
        status: String,
        kurangiTagihan: Boolean,
        bisaDijual: Boolean
    ) -> Unit
) {
    val isDark = MaterialTheme.colorScheme.background.red < 0.5f
    val cardBg = if (isDark) CardDark else Color.White
    val subCardBg = if (isDark) CardDarkElevated else SurfaceContainerLow
    val borderCol = if (isDark) BorderDark else BorderLight
    val textPrimary = MaterialTheme.colorScheme.onBackground
    val textSecondary = if (isDark) TextSecondary else TextSecondaryLight
    val textTertiary = if (isDark) TextTertiary else TextTertiaryLight

    var selectedProduct by remember { mutableStateOf<ProductEntity?>(products.firstOrNull()) }
    var qtyStr by remember { mutableStateOf("100") }
    var tanggalStr by remember { mutableStateOf(Formatters.getCurrentDateStr()) }
    val context = LocalContext.current
    val calendar = remember { Calendar.getInstance() }
    val datePickerDialog = remember {
        DatePickerDialog(
            context,
            { _, year, month, dayOfMonth ->
                val cal = Calendar.getInstance().apply {
                    set(year, month, dayOfMonth)
                }
                val sdf = SimpleDateFormat("yyyy-MM-dd", Locale.getDefault())
                tanggalStr = sdf.format(cal.time)
            },
            calendar.get(Calendar.YEAR),
            calendar.get(Calendar.MONTH),
            calendar.get(Calendar.DAY_OF_MONTH)
        )
    }
    var selectedReasonPreset by remember { mutableStateOf("Cacat Produksi") }
    var customReason by remember { mutableStateOf("") }
    var selectedInvoiceId by remember { mutableStateOf<String?>(null) }
    var selectedStatus by remember { mutableStateOf("Selesai") } // Diproses, Selesai
    var kurangiTagihan by remember { mutableStateOf(true) }
    var bisaDijual by remember { mutableStateOf(false) }

    var productDropdownExpanded by remember { mutableStateOf(false) }
    var reasonDropdownExpanded by remember { mutableStateOf(false) }
    var invoiceDropdownExpanded by remember { mutableStateOf(false) }
    var statusDropdownExpanded by remember { mutableStateOf(false) }

    val reasonPresets = listOf(
        "Cacat Produksi",
        "Salah Kirim Barang",
        "Kemasan Bocor / Pecah",
        "Salah Sablon / Cetak",
        "Ukuran Tidak Sesuai",
        "Lainnya"
    )

    val returQty = qtyStr.toIntOrNull() ?: 0

    Dialog(onDismissRequest = onDismiss) {
        Card(
            modifier = Modifier
                .fillMaxWidth()
                .padding(6.dp),
            shape = RoundedCornerShape(16.dp),
            colors = CardDefaults.cardColors(containerColor = cardBg)
        ) {
            Column(
                modifier = Modifier
                    .padding(20.dp)
                    .verticalScroll(rememberScrollState()),
                verticalArrangement = Arrangement.spacedBy(14.dp)
            ) {
                // Header
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Box(
                        modifier = Modifier
                            .size(36.dp)
                            .clip(RoundedCornerShape(8.dp))
                            .background(ApexRedContainer),
                        contentAlignment = Alignment.Center
                    ) {
                        Icon(
                            Icons.Default.AssignmentReturn,
                            contentDescription = null,
                            tint = ApexRed,
                            modifier = Modifier.size(20.dp)
                        )
                    }
                    Spacer(modifier = Modifier.width(10.dp))
                    Column {
                        Text(
                            text = "Retur Barang Masuk",
                            fontSize = 16.sp,
                            fontWeight = FontWeight.Bold,
                            color = textPrimary
                        )
                        Text(
                            text = "Pengembalian barang retur ke gudang & stok",
                            fontSize = 11.sp,
                            color = textTertiary
                        )
                    }
                }

                HorizontalDivider(color = borderCol)

                // 1. Pilih Produk
                Column {
                    Text("PILIH BARANG / PRODUK", fontSize = 10.sp, fontWeight = FontWeight.Bold, color = textTertiary)
                    Spacer(modifier = Modifier.height(6.dp))
                    Box(modifier = Modifier.fillMaxWidth()) {
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .clip(RoundedCornerShape(10.dp))
                                .border(1.dp, borderCol, RoundedCornerShape(10.dp))
                                .background(subCardBg)
                                .clickable { productDropdownExpanded = true }
                                .padding(horizontal = 12.dp, vertical = 10.dp),
                            horizontalArrangement = Arrangement.SpaceBetween,
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Column(modifier = Modifier.weight(1f)) {
                                Text(
                                    text = selectedProduct?.namaBarang ?: "Pilih Barang",
                                    fontSize = 13.sp,
                                    fontWeight = FontWeight.Bold,
                                    color = textPrimary,
                                    maxLines = 1,
                                    overflow = TextOverflow.Ellipsis
                                )
                                Text(
                                    text = "SKU: ${selectedProduct?.kodeBarang ?: "-"} • Stok Sekarang: ${selectedProduct?.stockQty ?: 0} pcs",
                                    fontSize = 10.sp,
                                    color = textSecondary
                                )
                            }
                            Icon(Icons.Default.ArrowDropDown, contentDescription = null, tint = textSecondary)
                        }

                        DropdownMenu(
                            expanded = productDropdownExpanded,
                            onDismissRequest = { productDropdownExpanded = false },
                            modifier = Modifier
                                .fillMaxWidth(0.85f)
                                .background(cardBg)
                        ) {
                            products.forEach { prod ->
                                DropdownMenuItem(
                                    text = {
                                        Column {
                                            Text(prod.namaBarang, fontSize = 12.sp, fontWeight = FontWeight.Bold, color = textPrimary)
                                            Text("${prod.kodeBarang} • Stok: ${prod.stockQty} pcs", fontSize = 10.sp, color = textTertiary)
                                        }
                                    },
                                    onClick = {
                                        selectedProduct = prod
                                        productDropdownExpanded = false
                                    }
                                )
                            }
                        }
                    }
                }

                // 2. Qty & Tanggal
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.spacedBy(10.dp)
                ) {
                    Column(modifier = Modifier.weight(1f)) {
                        Text("JUMLAH RETUR (PCS)", fontSize = 10.sp, fontWeight = FontWeight.Bold, color = textTertiary)
                        Spacer(modifier = Modifier.height(6.dp))
                        OutlinedTextField(
                            value = qtyStr,
                            onValueChange = { qtyStr = it.filter { c -> c.isDigit() } },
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
                    }

                    Column(modifier = Modifier.weight(1f)) {
                        Text("TANGGAL", fontSize = 10.sp, fontWeight = FontWeight.Bold, color = textTertiary)
                        Spacer(modifier = Modifier.height(6.dp))
                        Box(modifier = Modifier.fillMaxWidth()) {
                            OutlinedTextField(
                                value = tanggalStr,
                                onValueChange = {},
                                readOnly = true,
                                leadingIcon = { Icon(Icons.Default.CalendarToday, contentDescription = null, modifier = Modifier.size(15.dp), tint = ApexRed) },
                                trailingIcon = {
                                    IconButton(onClick = { datePickerDialog.show() }, modifier = Modifier.size(24.dp)) {
                                        Icon(Icons.Default.DateRange, contentDescription = "Pilih Tanggal", tint = ApexRed, modifier = Modifier.size(16.dp))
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
                            Box(
                                modifier = Modifier
                                    .matchParentSize()
                                    .clickable { datePickerDialog.show() }
                            )
                        }
                    }
                }

                // 3. Alasan Retur
                Column {
                    Text("ALASAN RETUR", fontSize = 10.sp, fontWeight = FontWeight.Bold, color = textTertiary)
                    Spacer(modifier = Modifier.height(6.dp))
                    Box(modifier = Modifier.fillMaxWidth()) {
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .clip(RoundedCornerShape(10.dp))
                                .border(1.dp, borderCol, RoundedCornerShape(10.dp))
                                .background(subCardBg)
                                .clickable { reasonDropdownExpanded = true }
                                .padding(horizontal = 12.dp, vertical = 10.dp),
                            horizontalArrangement = Arrangement.SpaceBetween,
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Text(
                                text = selectedReasonPreset,
                                fontSize = 13.sp,
                                fontWeight = FontWeight.Medium,
                                color = textPrimary
                            )
                            Icon(Icons.Default.ArrowDropDown, contentDescription = null, tint = textSecondary)
                        }

                        DropdownMenu(
                            expanded = reasonDropdownExpanded,
                            onDismissRequest = { reasonDropdownExpanded = false },
                            modifier = Modifier.background(cardBg)
                        ) {
                            reasonPresets.forEach { preset ->
                                DropdownMenuItem(
                                    text = { Text(preset, fontSize = 12.sp, color = textPrimary) },
                                    onClick = {
                                        selectedReasonPreset = preset
                                        reasonDropdownExpanded = false
                                    }
                                )
                            }
                        }
                    }

                    if (selectedReasonPreset == "Lainnya") {
                        Spacer(modifier = Modifier.height(6.dp))
                        OutlinedTextField(
                            value = customReason,
                            onValueChange = { customReason = it },
                            placeholder = { Text("Tuliskan alasan spesifik...", fontSize = 12.sp, color = textTertiary) },
                            modifier = Modifier.fillMaxWidth(),
                            shape = RoundedCornerShape(10.dp),
                            colors = OutlinedTextFieldDefaults.colors(
                                focusedBorderColor = ApexRed,
                                unfocusedBorderColor = borderCol,
                                focusedTextColor = textPrimary,
                                unfocusedTextColor = textPrimary
                            )
                        )
                    }
                }

                // 4. Invoice Asal (Opsional)
                Column {
                    Text("INVOICE ASAL (OPSIONAL)", fontSize = 10.sp, fontWeight = FontWeight.Bold, color = textTertiary)
                    Spacer(modifier = Modifier.height(6.dp))
                    Box(modifier = Modifier.fillMaxWidth()) {
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .clip(RoundedCornerShape(10.dp))
                                .border(1.dp, borderCol, RoundedCornerShape(10.dp))
                                .background(subCardBg)
                                .clickable { invoiceDropdownExpanded = true }
                                .padding(horizontal = 12.dp, vertical = 10.dp),
                            horizontalArrangement = Arrangement.SpaceBetween,
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            val inv = invoices.find { it.id == selectedInvoiceId }
                            Text(
                                text = inv?.let { "${it.nomorInvoice} (${it.tanggal})" } ?: "Tanpa Referensi Invoice",
                                fontSize = 13.sp,
                                fontWeight = if (selectedInvoiceId != null) FontWeight.Bold else FontWeight.Normal,
                                color = if (selectedInvoiceId != null) ApexRed else textSecondary
                            )
                            Icon(Icons.Default.ArrowDropDown, contentDescription = null, tint = textSecondary)
                        }

                        DropdownMenu(
                            expanded = invoiceDropdownExpanded,
                            onDismissRequest = { invoiceDropdownExpanded = false },
                            modifier = Modifier
                                .fillMaxWidth(0.85f)
                                .background(cardBg)
                        ) {
                            DropdownMenuItem(
                                text = { Text("Tanpa Referensi Invoice", fontSize = 12.sp, color = textSecondary) },
                                onClick = {
                                    selectedInvoiceId = null
                                    invoiceDropdownExpanded = false
                                }
                            )
                            HorizontalDivider(color = borderCol)
                            invoices.take(30).forEach { inv ->
                                DropdownMenuItem(
                                    text = {
                                        Column {
                                            Text(inv.nomorInvoice, fontSize = 12.sp, fontWeight = FontWeight.Bold, color = textPrimary)
                                            Text("${inv.tanggal} • ${Formatters.formatRupiah(inv.totalAkhir)}", fontSize = 10.sp, color = textTertiary)
                                        }
                                    },
                                    onClick = {
                                        selectedInvoiceId = inv.id
                                        invoiceDropdownExpanded = false
                                    }
                                )
                            }
                        }
                    }

                    if (selectedInvoiceId != null) {
                        Spacer(modifier = Modifier.height(6.dp))
                        Row(
                            verticalAlignment = Alignment.CenterVertically,
                            modifier = Modifier.clickable { kurangiTagihan = !kurangiTagihan }
                        ) {
                            Checkbox(
                                checked = kurangiTagihan,
                                onCheckedChange = { kurangiTagihan = it },
                                colors = CheckboxDefaults.colors(checkedColor = ApexRed)
                            )
                            Spacer(modifier = Modifier.width(4.dp))
                            Text(
                                "Kurangi sisa tagihan/piutang pada invoice ini",
                                fontSize = 11.sp,
                                color = textPrimary
                            )
                        }
                    }
                }

                // 4b. Kondisi barang retur: cup sablon berlogo customer tidak bisa dijual lagi -> Scrap
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    modifier = Modifier.clickable { bisaDijual = !bisaDijual }
                ) {
                    Checkbox(
                        checked = bisaDijual,
                        onCheckedChange = { bisaDijual = it },
                        colors = CheckboxDefaults.colors(checkedColor = ApexRed)
                    )
                    Spacer(modifier = Modifier.width(4.dp))
                    Column {
                        Text("Barang masih bisa dijual lagi", fontSize = 11.sp, color = textPrimary)
                        Text("Kosongkan kalau rusak / sudah berlogo customer: dicatat Scrap (kerugian), tidak masuk stok", fontSize = 10.sp, color = textTertiary)
                    }
                }

                // 5. Status Retur (Diproses vs Selesai)
                Column {
                    Text("STATUS RETUR", fontSize = 10.sp, fontWeight = FontWeight.Bold, color = textTertiary)
                    Spacer(modifier = Modifier.height(6.dp))
                    Box(modifier = Modifier.fillMaxWidth()) {
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .clip(RoundedCornerShape(10.dp))
                                .border(1.dp, borderCol, RoundedCornerShape(10.dp))
                                .background(subCardBg)
                                .clickable { statusDropdownExpanded = true }
                                .padding(horizontal = 12.dp, vertical = 10.dp),
                            horizontalArrangement = Arrangement.SpaceBetween,
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Row(verticalAlignment = Alignment.CenterVertically) {
                                Surface(
                                    shape = RoundedCornerShape(6.dp),
                                    color = if (selectedStatus == "Selesai") StitchTertiaryContainer else Color(0xFFFEF3C7)
                                ) {
                                    Text(
                                        text = selectedStatus.uppercase(),
                                        fontSize = 11.sp,
                                        fontWeight = FontWeight.Bold,
                                        color = if (selectedStatus == "Selesai") StitchTertiary else Color(0xFF92400E),
                                        modifier = Modifier.padding(horizontal = 8.dp, vertical = 2.dp)
                                    )
                                }
                                Spacer(modifier = Modifier.width(8.dp))
                                Text(
                                    text = if (selectedStatus == "Selesai") "Stok langsung dikembalikan" else "Menunggu verifikasi fisik",
                                    fontSize = 11.sp,
                                    color = textSecondary
                                )
                            }
                            Icon(Icons.Default.ArrowDropDown, contentDescription = null, tint = textSecondary)
                        }

                        DropdownMenu(
                            expanded = statusDropdownExpanded,
                            onDismissRequest = { statusDropdownExpanded = false },
                            modifier = Modifier.background(cardBg)
                        ) {
                            DropdownMenuItem(
                                text = {
                                    Column {
                                        Text("Selesai (Langsung Masuk Stok)", fontSize = 12.sp, fontWeight = FontWeight.Bold, color = StitchTertiary)
                                        Text("Stok fisik otomatis bertambah dan dicatat di Stock Movement", fontSize = 10.sp, color = textTertiary)
                                    }
                                },
                                onClick = {
                                    selectedStatus = "Selesai"
                                    statusDropdownExpanded = false
                                }
                            )
                            HorizontalDivider(color = borderCol)
                            DropdownMenuItem(
                                text = {
                                    Column {
                                        Text("Diproses (Pending/Dalam Pemeriksaan)", fontSize = 12.sp, fontWeight = FontWeight.Bold, color = Color(0xFF92400E))
                                        Text("Disimpan sebagai riwayat retur terbuka, belum menambah stok", fontSize = 10.sp, color = textTertiary)
                                    }
                                },
                                onClick = {
                                    selectedStatus = "Diproses"
                                    statusDropdownExpanded = false
                                }
                            )
                        }
                    }
                }

                // Callout Stok Info
                Card(
                    modifier = Modifier.fillMaxWidth(),
                    shape = RoundedCornerShape(10.dp),
                    colors = CardDefaults.cardColors(
                        containerColor = if (selectedStatus == "Selesai") StitchTertiaryContainer.copy(alpha = 0.6f) else Color(0xFFFEF3C7).copy(alpha = 0.6f)
                    )
                ) {
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .padding(12.dp),
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Icon(
                            imageVector = if (selectedStatus == "Selesai") Icons.Default.CheckCircle else Icons.Default.Info,
                            contentDescription = null,
                            tint = if (selectedStatus == "Selesai") StitchTertiary else Color(0xFF92400E),
                            modifier = Modifier.size(20.dp)
                        )
                        Spacer(modifier = Modifier.width(10.dp))
                        Text(
                            text = if (selectedStatus == "Selesai") {
                                "Stok SKU ${selectedProduct?.kodeBarang ?: ""} akan bertambah +$returQty pcs di gudang secara otomatis."
                            } else {
                                "Status Diproses: Barang belum masuk stok gudang sampai ditandai 'Selesai'."
                            },
                            fontSize = 11.sp,
                            color = textPrimary
                        )
                    }
                }

                Spacer(modifier = Modifier.height(4.dp))

                // Actions: Simpan & Batal
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.spacedBy(10.dp)
                ) {
                    OutlinedButton(
                        onClick = onDismiss,
                        modifier = Modifier.weight(1f),
                        shape = RoundedCornerShape(10.dp)
                    ) {
                        Text("Batal", color = textSecondary)
                    }

                    Button(
                        onClick = {
                            val prod = selectedProduct ?: return@Button
                            if (returQty <= 0) return@Button
                            val finalReason = if (selectedReasonPreset == "Lainnya" && customReason.isNotBlank()) {
                                customReason.trim()
                            } else {
                                selectedReasonPreset
                            }
                            onSave(
                                prod.kodeBarang,
                                returQty,
                                tanggalStr,
                                finalReason,
                                selectedInvoiceId,
                                selectedStatus,
                                kurangiTagihan,
                                bisaDijual
                            )
                        },
                        modifier = Modifier.weight(1.5f),
                        shape = RoundedCornerShape(10.dp),
                        colors = ButtonDefaults.buttonColors(containerColor = ApexRed),
                        enabled = selectedProduct != null && returQty > 0
                    ) {
                        Text("Simpan Retur", fontWeight = FontWeight.Bold)
                    }
                }
            }
        }
    }
}
