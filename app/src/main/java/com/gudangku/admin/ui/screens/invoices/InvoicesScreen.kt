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
import com.gudangku.admin.ui.components.*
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

    Box(Modifier.fillMaxSize()) {
        SoftPage(
            title = "Invoices",
            subtitle = "Penjualan ke customer",
            actions = {
                IconButton(onClick = { navController.navigate(Screen.MasterListBom.route) }) {
                    Icon(Icons.Default.TableView, contentDescription = "Masterlist", tint = GK.ink)
                }
            }
        ) {
            item {
                Panel(
                    Modifier.entrance(0).fillMaxWidth(), gradient = GK.redGradient, leaf = 68.dp, padding = PaddingValues(18.dp),
                    onClick = { navController.navigate(Screen.CreateInvoice.createRoute()) }
                ) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Column(Modifier.weight(1f)) {
                            Text("Buat invoice baru", color = Color.White, fontSize = 20.sp, fontWeight = FontWeight.ExtraBold)
                            Spacer(Modifier.height(6.dp))
                            Text("Customer, barang & sablon, lalu bayar", color = GK.onBrand, fontSize = 13.sp)
                        }
                        Box(Modifier.size(52.dp).clip(CircleShape).background(Color.White), contentAlignment = Alignment.Center) {
                            Icon(Icons.Default.Add, contentDescription = "Buat invoice", tint = GK.brand, modifier = Modifier.size(28.dp))
                        }
                    }
                }
            }
            item {
                Spacer(Modifier.height(16.dp))
                Row(Modifier.entrance(1), horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                    Panel(Modifier.weight(1f)) {
                        AccentStat("Sisa tagihan", com.gudangku.admin.ui.screens.dashboard.rpRingkas(totalPiutang), note = "$belumLunasCount belum lunas", color = GK.amberMid)
                    }
                    Panel(Modifier.weight(1f)) {
                        AccentStat("Siap kirim", "$siapKirimCount", note = "perlu surat jalan", color = GK.success)
                    }
                }
            }
            item {
                Spacer(Modifier.height(16.dp))
                ChipToggle(
                    listOf("BERJALAN" to "Berjalan ($totalBerjalan)", "RIWAYAT" to "Riwayat ($totalSelesai)"),
                    activeTab, { activeTab = it; selectedPhysicalStatus = "SEMUA" }, Modifier.entrance(2)
                )
            }
            item {
                Spacer(Modifier.height(12.dp))
                OutlinedTextField(
                    value = searchQuery,
                    onValueChange = { searchQuery = it },
                    placeholder = { Text("Cari no invoice, customer, toko", color = GK.muted) },
                    leadingIcon = { Icon(Icons.Default.Search, contentDescription = null, tint = GK.muted) },
                    trailingIcon = {
                        if (searchQuery.isNotEmpty()) IconButton(onClick = { searchQuery = "" }) { Icon(Icons.Default.Close, contentDescription = "Hapus pencarian", tint = GK.muted) }
                    },
                    singleLine = true,
                    shape = RoundedCornerShape(14.dp),
                    colors = OutlinedTextFieldDefaults.colors(
                        focusedContainerColor = Color.White, unfocusedContainerColor = Color.White,
                        focusedBorderColor = GK.brand, unfocusedBorderColor = Color.Transparent
                    ),
                    modifier = Modifier.fillMaxWidth()
                )
            }
            item {
                Spacer(Modifier.height(10.dp))
                val filter = if (activeTab == "BERJALAN") listOf(
                    "SEMUA" to "Semua ($totalBerjalan)",
                    "DEADLINE_TODAY" to "Deadline hari ini ($deadlineHariIniCount)",
                    "DEADLINE_H3" to "H-3 ($deadlineH3Count)",
                    "BELUM_LUNAS" to "Belum lunas ($belumLunasCount)",
                    "Draft" to "Draft ($draftCount)",
                    "DP" to "DP ($dpCount)",
                    "Diproses" to "Diproses ($diprosesCount)",
                    "Siap Kirim" to "Siap kirim ($siapKirimCount)",
                    "Dikirim" to "Dikirim ($dikirimCount)"
                ) else listOf(
                    "SEMUA" to "Semua ($totalSelesai)",
                    "LUNAS" to "Lunas ($lunasCount)",
                    "DIBATALKAN" to "Dibatalkan ($batalCount)"
                )
                Row(Modifier.horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    filter.forEach { (key, label) -> FilterKecil(label, selectedPhysicalStatus == key) { selectedPhysicalStatus = key } }
                }
            }
            item { TitleView(if (activeTab == "BERJALAN") "Invoice berjalan" else "Riwayat selesai") }
            if (filteredInvoices.isEmpty()) {
                item {
                    Panel(Modifier.fillMaxWidth()) {
                        Text(
                            if (activeTab == "BERJALAN") "Tidak ada invoice berjalan. Tekan \"Buat invoice baru\" untuk mencatat pesanan."
                            else "Invoice lunas atau dibatalkan otomatis pindah ke sini.",
                            color = GK.muted
                        )
                    }
                }
            } else {
                items(filteredInvoices, key = { it.id }) { inv ->
                    val customer = custMap[inv.customerId]
                    val isLunas = isInvoiceLunas(inv)
                    val isBatal = isInvoiceBatal(inv)
                    KartuInvoice(
                        invoice = inv,
                        customerName = customer?.namaCustomer ?: "Customer Umum",
                        customerBusiness = customer?.namaBisnis,
                        isLunas = isLunas,
                        isBatal = isBatal,
                        remainingBalance = getRemainingBalance(inv),
                        onClick = { navController.navigate(Screen.OrderDetail.createRoute(inv.id)) },
                        onReorder = if (isLunas) ({ navController.navigate(Screen.CreateInvoice.createRoute(reorderFrom = inv.id)) }) else null,
                        onPay = if (!isLunas && !isBatal) ({ invoiceToPay = inv }) else null,
                        onDelete = if (isLunas || isBatal) ({ invoiceToDelete = inv }) else null
                    )
                    Spacer(Modifier.height(12.dp))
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
private fun FilterKecil(label: String, selected: Boolean, onClick: () -> Unit) {
    Text(
        label, fontSize = 12.sp, fontWeight = if (selected) FontWeight.ExtraBold else FontWeight.SemiBold,
        color = if (selected) Color.White else GK.ink,
        modifier = Modifier
            .clip(RoundedCornerShape(99.dp))
            .background(if (selected) GK.ink else Color.White)
            .clickable(onClick = onClick)
            .padding(horizontal = 14.dp, vertical = 9.dp)
    )
}

/** Kartu invoice GudangKu v2: inisial customer, nomor monospace, total + status, deadline & sisa tagihan. */
@Composable
fun KartuInvoice(
    invoice: InvoiceEntity,
    customerName: String,
    customerBusiness: String?,
    isLunas: Boolean,
    isBatal: Boolean,
    remainingBalance: Double,
    onClick: () -> Unit,
    onReorder: (() -> Unit)?,
    onPay: (() -> Unit)?,
    onDelete: (() -> Unit)?
) {
    val menungguDp = invoice.statusApproval == "Disetujui" && !isLunas && !isBatal &&
        invoice.statusPesanan.equals("Diproses", ignoreCase = true) && invoice.totalAkhir > 0 && remainingBalance >= invoice.totalAkhir - 0.5
    Panel(Modifier.fillMaxWidth(), leaf = 40.dp, onClick = onClick) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Monogram(inisial(customerName), size = 44.dp, brush = androidx.compose.ui.graphics.Brush.linearGradient(listOf(GK.sky, Color(0xFF2F6BB8))))
            Spacer(Modifier.width(12.dp))
            Column(Modifier.weight(1f)) {
                Text(customerName, fontWeight = FontWeight.ExtraBold, fontSize = 15.sp, color = GK.ink, maxLines = 1, overflow = TextOverflow.Ellipsis)
                Text(invoice.nomorInvoice, fontFamily = MonoFamily, fontSize = 12.sp, color = GK.muted, maxLines = 1)
                if (!customerBusiness.isNullOrBlank() && customerBusiness != "-") {
                    Text(customerBusiness, fontSize = 12.sp, color = GK.muted, maxLines = 1, overflow = TextOverflow.Ellipsis)
                }
            }
            Column(horizontalAlignment = Alignment.End) {
                Text(Formatters.formatRupiah(invoice.totalAkhir), fontWeight = FontWeight.ExtraBold, color = GK.ink)
                Spacer(Modifier.height(4.dp))
                when {
                    isBatal -> Pill("Batal", PillTone.Brand)
                    isLunas -> Pill("Lunas", PillTone.Success, Icons.Default.Check)
                    invoice.statusApproval == "Draft" -> Pill("Draft", PillTone.Gray)
                    invoice.statusApproval.startsWith("Menunggu") -> Pill("Menunggu ACC", PillTone.Amber)
                    else -> Pill("Belum lunas", PillTone.Amber)
                }
            }
        }
        if (!isBatal) {
            Spacer(Modifier.height(10.dp))
            SoftDivider()
            Spacer(Modifier.height(10.dp))
            Row(verticalAlignment = Alignment.CenterVertically) {
                if (invoice.statusApproval != "Draft") {
                    Pill(if (menungguDp) "Menunggu DP" else invoice.statusPesanan, PillTone.Sky)
                    Spacer(Modifier.width(8.dp))
                }
                val hari = Formatters.getDaysUntilDeadline(invoice.deadlineTanggal)
                if (!isLunas && hari != null) {
                    Text(
                        when {
                            hari < 0 -> "Lewat ${-hari} hari"
                            hari == 0 -> "Deadline hari ini"
                            else -> "Deadline H-$hari"
                        },
                        fontSize = 12.sp, fontWeight = FontWeight.Bold, color = if (hari <= 0) GK.brand else if (hari <= 3) GK.amberMid else GK.muted
                    )
                } else {
                    Text(Formatters.formatDateShortIndo(invoice.tanggal), fontSize = 12.sp, color = GK.muted)
                }
                Spacer(Modifier.weight(1f))
                if (!isLunas && remainingBalance > 0.5 && invoice.statusApproval != "Draft") {
                    Text("Sisa ${Formatters.formatRupiah(remainingBalance)}", fontSize = 12.sp, fontWeight = FontWeight.ExtraBold, color = GK.brand)
                }
            }
        }
        if (onPay != null || onReorder != null || onDelete != null) {
            Spacer(Modifier.height(8.dp))
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                if (onPay != null && invoice.statusApproval != "Draft") AksiKecil("Catat bayar", Icons.Default.Payments, GK.brand, onPay)
                if (onReorder != null) AksiKecil("Pesan ulang", Icons.Default.Replay, GK.ink, onReorder)
                if (onDelete != null) AksiKecil("Hapus", Icons.Default.DeleteOutline, GK.muted, onDelete)
            }
        }
    }
}

@Composable
private fun AksiKecil(label: String, icon: androidx.compose.ui.graphics.vector.ImageVector, color: Color, onClick: () -> Unit) {
    Row(
        Modifier.clip(RoundedCornerShape(99.dp)).background(GK.ground).clickable(onClick = onClick).padding(horizontal = 12.dp, vertical = 8.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Icon(icon, contentDescription = null, tint = color, modifier = Modifier.size(16.dp))
        Spacer(Modifier.width(6.dp))
        Text(label, fontSize = 12.sp, fontWeight = FontWeight.Bold, color = color)
    }
}
