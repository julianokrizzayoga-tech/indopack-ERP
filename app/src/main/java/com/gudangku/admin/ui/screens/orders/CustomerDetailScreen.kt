package com.gudangku.admin.ui.screens.orders

import android.app.DatePickerDialog
import android.content.Context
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
import androidx.core.content.FileProvider
import androidx.navigation.NavController
import com.gudangku.admin.GudangKuApp
import com.gudangku.admin.data.local.entities.CustomerEntity
import com.gudangku.admin.data.local.entities.InvoiceEntity
import com.gudangku.admin.data.local.entities.PaymentEntity
import com.gudangku.admin.ui.navigation.Screen
import com.gudangku.admin.ui.theme.*
import com.gudangku.admin.utils.ExcelService
import com.gudangku.admin.utils.Formatters
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.io.File
import java.text.SimpleDateFormat
import java.util.*

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun CustomerDetailScreen(
    customerId: String,
    navController: NavController
) {
    val izinScope = rememberCoroutineScope()
    val context = LocalContext.current
    val repository = (context.applicationContext as GudangKuApp).repository
    val scope = rememberCoroutineScope()

    val isDark = MaterialTheme.colorScheme.background.red < 0.5f
    val bgPage = Color(0xFFF7F5F0)
    val cardBg = Color.White
    val subCardBg = SurfaceContainerLow
    val borderCol = BorderLight
    val textPrimary = Color(0xFF2C2C2A)
    val textSecondary = TextSecondaryLight
    val textTertiary = TextTertiaryLight

    var customer by remember { mutableStateOf<CustomerEntity?>(null) }
    var invoices by remember { mutableStateOf<List<InvoiceEntity>>(emptyList()) }
    var allPayments by remember { mutableStateOf<List<PaymentEntity>>(emptyList()) }
    var isLoading by remember { mutableStateOf(true) }

    var selectedPeriodFilter by remember { mutableStateOf("Semua") } // Hari ini, Minggu ini, Bulan ini, Tahun ini, Semua, Custom
    var customStartDate by remember { mutableStateOf<String?>(null) }
    var customEndDate by remember { mutableStateOf<String?>(null) }
    var showCustomDateDialog by remember { mutableStateOf(false) }

    // Load Customer and Invoices
    LaunchedEffect(customerId) {
        withContext(Dispatchers.IO) {
            customer = repository.getCustomerById(customerId)
            invoices = repository.getCustomerInvoices(customerId)
        }
        isLoading = false
    }

    LaunchedEffect(Unit) {
        repository.getAllPaymentsFlow().collect {
            allPayments = it
        }
    }

    val paymentsByInvoice = remember(allPayments) {
        allPayments.groupBy { it.invoiceId }
    }

    // Helper date parser
    fun parseInvoiceDate(dateStr: String): Date? {
        val formats = listOf("dd/MM/yyyy", "yyyy-MM-dd", "dd-MM-yyyy")
        for (f in formats) {
            try {
                return SimpleDateFormat(f, Locale.getDefault()).parse(dateStr)
            } catch (_: Exception) {}
        }
        return null
    }

    // Filter Invoices by Period
    val filteredInvoices = remember(invoices, selectedPeriodFilter, customStartDate, customEndDate) {
        val now = Calendar.getInstance()
        val todayStr = SimpleDateFormat("dd/MM/yyyy", Locale.getDefault()).format(now.time)

        invoices.filter { inv ->
            when (selectedPeriodFilter) {
                "Hari ini" -> {
                    inv.tanggal == todayStr || inv.tanggal.startsWith(SimpleDateFormat("yyyy-MM-dd", Locale.getDefault()).format(now.time))
                }
                "Minggu ini" -> {
                    val invDate = parseInvoiceDate(inv.tanggal)
                    if (invDate == null) true
                    else {
                        val cal = Calendar.getInstance().apply { time = invDate }
                        val diffDays = (now.timeInMillis - cal.timeInMillis) / (1000 * 60 * 60 * 24)
                        diffDays in 0..7
                    }
                }
                "Bulan ini" -> {
                    val invDate = parseInvoiceDate(inv.tanggal)
                    if (invDate == null) true
                    else {
                        val cal = Calendar.getInstance().apply { time = invDate }
                        cal.get(Calendar.MONTH) == now.get(Calendar.MONTH) &&
                                cal.get(Calendar.YEAR) == now.get(Calendar.YEAR)
                    }
                }
                "Tahun ini" -> {
                    val invDate = parseInvoiceDate(inv.tanggal)
                    if (invDate == null) true
                    else {
                        val cal = Calendar.getInstance().apply { time = invDate }
                        cal.get(Calendar.YEAR) == now.get(Calendar.YEAR)
                    }
                }
                "Custom" -> {
                    if (customStartDate == null || customEndDate == null) true
                    else {
                        val invDate = parseInvoiceDate(inv.tanggal)
                        val start = parseInvoiceDate(customStartDate!!)
                        val end = parseInvoiceDate(customEndDate!!)
                        if (invDate != null && start != null && end != null) {
                            !invDate.before(start) && !invDate.after(end)
                        } else true
                    }
                }
                else -> true
            }
        }
    }

    // Summary Metrics
    val totalTransaksi = filteredInvoices.size
    val totalNilai = filteredInvoices.sumOf { it.totalAkhir }
    val rataRataNilai = if (totalTransaksi > 0) totalNilai / totalTransaksi else 0.0

    fun exportToExcel() {
        val cust = customer ?: return
        scope.launch {
            try {
                Toast.makeText(context, "Membuat file Excel...", Toast.LENGTH_SHORT).show()
                val itemsByInvoice = withContext(Dispatchers.IO) {
                    filteredInvoices.associate { inv ->
                        inv.id to repository.getInvoiceItems(inv.id)
                    }
                }
                val file = withContext(Dispatchers.IO) {
                    ExcelService.exportCustomerOrderHistory(
                        context = context,
                        customer = cust,
                        invoices = filteredInvoices,
                        itemsByInvoice = itemsByInvoice
                    )
                }
                val uri = FileProvider.getUriForFile(context, "${context.packageName}.provider", file)
                val intent = Intent(Intent.ACTION_SEND).apply {
                    type = "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet"
                    putExtra(Intent.EXTRA_STREAM, uri)
                    flags = Intent.FLAG_GRANT_READ_URI_PERMISSION
                }
                context.startActivity(Intent.createChooser(intent, "Bagikan Riwayat Pesanan Excel"))
            } catch (e: Exception) {
                Toast.makeText(context, "Gagal export Excel: ${e.message}", Toast.LENGTH_SHORT).show()
            }
        }
    }

    Scaffold(
        topBar = {
            Surface(
                color = cardBg,
                shadowElevation = 2.dp,
                modifier = Modifier.fillMaxWidth()
            ) {
                Column(
                    modifier = Modifier
                        .fillMaxWidth()
                        .statusBarsPadding()
                        .padding(horizontal = 16.dp, vertical = 12.dp)
                ) {
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.SpaceBetween,
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            IconButton(onClick = { navController.popBackStack() }) {
                                Icon(Icons.Default.ArrowBack, contentDescription = "Kembali", tint = textPrimary)
                            }
                            Spacer(modifier = Modifier.width(4.dp))
                            Column {
                                Text(
                                    text = customer?.namaCustomer ?: "Detail Customer",
                                    fontSize = 16.sp,
                                    fontWeight = FontWeight.Bold,
                                    color = textPrimary
                                )
                                Text(
                                    text = "Profil Pelanggan & Riwayat Transaksi",
                                    fontSize = 11.sp,
                                    color = textSecondary
                                )
                            }
                        }

                        // Top Action: Export to Excel
                        FilledTonalButton(
                            onClick = { exportToExcel() },
                            shape = RoundedCornerShape(8.dp),
                            colors = ButtonDefaults.filledTonalButtonColors(
                                containerColor = StitchTertiaryContainer,
                                contentColor = StitchTertiary
                            ),
                            contentPadding = PaddingValues(horizontal = 10.dp, vertical = 4.dp)
                        ) {
                            Icon(Icons.Default.TableView, contentDescription = null, modifier = Modifier.size(15.dp))
                            Spacer(modifier = Modifier.width(4.dp))
                            Text("Excel", fontSize = 11.sp, fontWeight = FontWeight.Bold)
                        }
                    }
                }
            }
        },
        containerColor = bgPage
    ) { padding ->
        if (isLoading) {
            Box(
                modifier = Modifier
                    .fillMaxSize()
                    .padding(padding),
                contentAlignment = Alignment.Center
            ) {
                CircularProgressIndicator(color = ApexRed)
            }
        } else {
            LazyColumn(
                modifier = Modifier
                    .fillMaxSize()
                    .padding(padding),
                contentPadding = PaddingValues(bottom = 96.dp)
            ) {
                // 1. CUSTOMER PROFILE CARD
                item {
                    Column(modifier = Modifier.padding(16.dp)) {
                        Card(
                            modifier = Modifier.fillMaxWidth(),
                            shape = RoundedCornerShape(14.dp),
                            colors = CardDefaults.cardColors(containerColor = cardBg),
                            border = androidx.compose.foundation.BorderStroke(1.dp, borderCol)
                        ) {
                            Column(modifier = Modifier.padding(14.dp)) {
                                Row(
                                    modifier = Modifier.fillMaxWidth(),
                                    horizontalArrangement = Arrangement.SpaceBetween,
                                    verticalAlignment = Alignment.CenterVertically
                                ) {
                                    Row(verticalAlignment = Alignment.CenterVertically) {
                                        Box(
                                            modifier = Modifier
                                                .size(38.dp)
                                                .clip(RoundedCornerShape(8.dp))
                                                .background(ApexRedContainer),
                                            contentAlignment = Alignment.Center
                                        ) {
                                            Icon(Icons.Default.Person, contentDescription = null, tint = ApexRed, modifier = Modifier.size(22.dp))
                                        }
                                        Spacer(modifier = Modifier.width(10.dp))
                                        Column {
                                            Text(
                                                text = customer?.namaCustomer ?: "Customer Umum",
                                                fontSize = 15.sp,
                                                fontWeight = FontWeight.Bold,
                                                color = textPrimary
                                            )
                                            Text(
                                                text = customer?.namaBisnis ?: "Direct Buyer",
                                                fontSize = 11.sp,
                                                color = textSecondary
                                            )
                                        }
                                    }
                                }

                                Spacer(modifier = Modifier.height(10.dp))
                                HorizontalDivider(color = borderCol)
                                Spacer(modifier = Modifier.height(10.dp))

                                Row(verticalAlignment = Alignment.CenterVertically) {
                                    Icon(Icons.Default.Place, contentDescription = null, tint = textTertiary, modifier = Modifier.size(14.dp))
                                    Spacer(modifier = Modifier.width(6.dp))
                                    Text(
                                        text = "${customer?.alamat ?: "-"}, ${customer?.lokasi ?: ""}",
                                        fontSize = 11.sp,
                                        color = textSecondary
                                    )
                                }

                                Spacer(modifier = Modifier.height(6.dp))
                                Row(verticalAlignment = Alignment.CenterVertically) {
                                    Column(modifier = Modifier.weight(1f)) {
                                        Text("Boleh produksi tanpa DP", fontSize = 12.sp, fontWeight = FontWeight.Bold, color = textPrimary)
                                        Text("Izin Owner: pesanan customer ini langsung diproduksi walau DP belum masuk", fontSize = 10.sp, color = textSecondary)
                                    }
                                    Switch(
                                        checked = customer?.bolehTanpaDp == true,
                                        enabled = com.gudangku.admin.auth.FirebaseAuthManager.isOwner(),
                                        onCheckedChange = { boleh ->
                                            val c = customer ?: return@Switch
                                            izinScope.launch {
                                                repository.setBolehTanpaDp(c.id, boleh)
                                                customer = repository.getCustomerById(c.id)
                                            }
                                        },
                                        colors = SwitchDefaults.colors(checkedTrackColor = Color(0xFF059669))
                                    )
                                }

                                // Batas kredit (Odoo credit limit): pesanan yang membuat piutang melewati batas butuh ACC Owner
                                Spacer(modifier = Modifier.height(6.dp))
                                var batasTeks by remember(customer?.batasKredit) {
                                    mutableStateOf(customer?.batasKredit?.takeIf { it > 0 }?.toLong()?.let { Formatters.formatInputRibuan(it.toString()) } ?: "")
                                }
                                val bolehUbahBatas = com.gudangku.admin.auth.FirebaseAuthManager.isOwner()
                                OutlinedTextField(
                                    value = batasTeks,
                                    onValueChange = { batasTeks = Formatters.formatInputRibuan(it.filter(Char::isDigit)) },
                                    enabled = bolehUbahBatas,
                                    label = { Text("Batas kredit (kosong = tanpa batas)", fontSize = 11.sp) },
                                    prefix = { Text("Rp ") },
                                    singleLine = true,
                                    keyboardOptions = androidx.compose.foundation.text.KeyboardOptions(keyboardType = androidx.compose.ui.text.input.KeyboardType.Number),
                                    trailingIcon = {
                                        if (bolehUbahBatas) TextButton(onClick = {
                                            val c = customer ?: return@TextButton
                                            izinScope.launch {
                                                repository.setBatasKredit(c.id, Formatters.parseInputRibuan(batasTeks))
                                                customer = repository.getCustomerById(c.id)
                                            }
                                        }) { Text("Simpan") }
                                    },
                                    modifier = Modifier.fillMaxWidth()
                                )
                                Text("Melewati batas atau ada tagihan telat > 60 hari: pesanan baru menunggu ACC Owner.", fontSize = 10.sp, color = textSecondary)

                                Spacer(modifier = Modifier.height(6.dp))
                                OutlinedButton(
                                    onClick = { customer?.let { navController.navigate(com.gudangku.admin.ui.navigation.Screen.HppCustomer.createRoute(it.id)) } },
                                    modifier = Modifier.fillMaxWidth()
                                ) { Text("HPP & harga khusus customer ini", color = ApexRed) }

                                // Rekap semua tagihan yang belum dibayar, langsung ke WA customer
                                val tagihanTerbuka = invoices
                                    .filter { it.statusApproval == "Disetujui" && !it.statusPesanan.equals("Batal", ignoreCase = true) }
                                    .map { inv -> Triple(inv.nomorInvoice, inv.tanggal, inv.totalAkhir - (paymentsByInvoice[inv.id]?.sumOf { it.jumlah } ?: 0.0)) }
                                    .filter { it.third > 0.5 }
                                if (tagihanTerbuka.isNotEmpty()) {
                                    Spacer(modifier = Modifier.height(6.dp))
                                    OutlinedButton(
                                        onClick = {
                                            val c = customer ?: return@OutlinedButton
                                            val pesan = com.gudangku.admin.utils.PengingatTagihan.pesanRekap(
                                                c.namaBisnis?.takeIf { it.isNotBlank() } ?: c.namaCustomer,
                                                tagihanTerbuka,
                                                com.gudangku.admin.utils.PengingatTagihan.rekeningUtama(context)
                                            )
                                            val nomor = com.gudangku.admin.utils.PenawaranHarga.normalisasiNomor(c.phone)
                                            runCatching {
                                                context.startActivity(Intent(Intent.ACTION_VIEW, android.net.Uri.parse("https://wa.me/$nomor?text=" + android.net.Uri.encode(pesan))))
                                            }
                                        },
                                        modifier = Modifier.fillMaxWidth(),
                                        shape = RoundedCornerShape(8.dp)
                                    ) {
                                        Text(
                                            "Kirim Rekap Tagihan via WA (${tagihanTerbuka.size} tagihan, ${Formatters.formatRupiah(tagihanTerbuka.sumOf { it.third })})",
                                            fontSize = 12.sp,
                                            color = Color(0xFF059669)
                                        )
                                    }
                                }

                                Spacer(modifier = Modifier.height(6.dp))

                                Row(
                                    modifier = Modifier.fillMaxWidth(),
                                    horizontalArrangement = Arrangement.SpaceBetween,
                                    verticalAlignment = Alignment.CenterVertically
                                ) {
                                    Row(verticalAlignment = Alignment.CenterVertically) {
                                        Icon(Icons.Default.Call, contentDescription = null, tint = textTertiary, modifier = Modifier.size(14.dp))
                                        Spacer(modifier = Modifier.width(6.dp))
                                        Text(
                                            text = customer?.phone ?: "-",
                                            fontSize = 11.sp,
                                            color = textSecondary
                                        )
                                    }

                                    if (!customer?.phone.isNullOrBlank()) {
                                        Surface(
                                            shape = RoundedCornerShape(6.dp),
                                            color = StitchTertiaryContainer,
                                            modifier = Modifier.clickable {
                                                val rawPhone = customer?.phone?.filter { it.isDigit() } ?: ""
                                                val normalizedPhone = when {
                                                    rawPhone.startsWith("0") -> "62" + rawPhone.substring(1)
                                                    rawPhone.startsWith("62") -> rawPhone
                                                    rawPhone.startsWith("8") -> "62" + rawPhone
                                                    else -> rawPhone
                                                }
                                                val url = "https://wa.me/$normalizedPhone"
                                                val waIntent = Intent(Intent.ACTION_VIEW, android.net.Uri.parse(url))
                                                context.startActivity(waIntent)
                                            }
                                        ) {
                                            Row(
                                                modifier = Modifier.padding(horizontal = 8.dp, vertical = 4.dp),
                                                verticalAlignment = Alignment.CenterVertically
                                            ) {
                                                Icon(Icons.Default.Chat, contentDescription = null, tint = StitchTertiary, modifier = Modifier.size(12.dp))
                                                Spacer(modifier = Modifier.width(4.dp))
                                                Text("WhatsApp", fontSize = 10.sp, fontWeight = FontWeight.Bold, color = StitchTertiary)
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                // 1b. GALERI DESAIN: semua desain sablon yang pernah dipakai customer ini
                val desain = com.gudangku.admin.ui.components.galeriDesain(invoices)
                if (desain.isNotEmpty()) {
                    item {
                        Column(modifier = Modifier.padding(horizontal = 16.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                            Text("GALERI DESAIN", fontSize = 11.sp, fontWeight = FontWeight.Bold, color = textSecondary)
                            com.gudangku.admin.ui.components.GaleriDesain(desain)
                        }
                    }
                }

                // 2. SECTION HEADER & TAB "RIWAYAT PESANAN"
                item {
                    Column(modifier = Modifier.padding(horizontal = 16.dp)) {
                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            horizontalArrangement = Arrangement.SpaceBetween,
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Row(verticalAlignment = Alignment.CenterVertically) {
                                Icon(Icons.Default.ReceiptLong, contentDescription = null, tint = ApexRed, modifier = Modifier.size(18.dp))
                                Spacer(modifier = Modifier.width(6.dp))
                                Text(
                                    text = "Riwayat Pesanan",
                                    fontSize = 16.sp,
                                    fontWeight = FontWeight.Bold,
                                    color = textPrimary
                                )
                            }

                            Row(verticalAlignment = Alignment.CenterVertically) {
                                Text(
                                    text = "$totalTransaksi Pesanan",
                                    fontSize = 11.sp,
                                    fontWeight = FontWeight.Medium,
                                    color = textSecondary
                                )
                                Spacer(modifier = Modifier.width(8.dp))
                                Button(
                                    onClick = { exportToExcel() },
                                    shape = RoundedCornerShape(8.dp),
                                    colors = ButtonDefaults.buttonColors(containerColor = StitchTertiary),
                                    contentPadding = PaddingValues(horizontal = 10.dp, vertical = 4.dp),
                                    modifier = Modifier.height(32.dp)
                                ) {
                                    Icon(Icons.Default.Download, contentDescription = null, modifier = Modifier.size(14.dp), tint = Color.White)
                                    Spacer(modifier = Modifier.width(4.dp))
                                    Text("Ekspor Excel", fontSize = 11.sp, fontWeight = FontWeight.Bold, color = Color.White)
                                }
                            }
                        }

                        Spacer(modifier = Modifier.height(10.dp))

                        // 3. RINGKASAN AGREGAT (3-COLUMN KPI CARDS - SIMETRIS)
                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            horizontalArrangement = Arrangement.spacedBy(8.dp)
                        ) {
                            // Total Transaksi
                            Card(
                                modifier = Modifier
                                    .weight(1f)
                                    .height(82.dp),
                                shape = RoundedCornerShape(12.dp),
                                colors = CardDefaults.cardColors(containerColor = cardBg),
                                border = androidx.compose.foundation.BorderStroke(1.dp, borderCol)
                            ) {
                                Column(
                                    modifier = Modifier
                                        .fillMaxSize()
                                        .padding(8.dp),
                                    verticalArrangement = Arrangement.SpaceBetween
                                ) {
                                    Text("TRANSAKSI", fontSize = 8.sp, fontWeight = FontWeight.Bold, color = textTertiary, maxLines = 1)
                                    Text("$totalTransaksi", fontSize = 16.sp, fontWeight = FontWeight.Bold, color = textPrimary, maxLines = 1)
                                    Text("Total Order", fontSize = 9.sp, color = textSecondary, maxLines = 1)
                                }
                            }

                            // Total Nilai (SUM)
                            Card(
                                modifier = Modifier
                                    .weight(1f)
                                    .height(82.dp),
                                shape = RoundedCornerShape(12.dp),
                                colors = CardDefaults.cardColors(containerColor = cardBg),
                                border = androidx.compose.foundation.BorderStroke(1.dp, borderCol)
                            ) {
                                Column(
                                    modifier = Modifier
                                        .fillMaxSize()
                                        .padding(8.dp),
                                    verticalArrangement = Arrangement.SpaceBetween
                                ) {
                                    Text("TOTAL NILAI", fontSize = 8.sp, fontWeight = FontWeight.Bold, color = textTertiary, maxLines = 1)
                                    Text(Formatters.formatRupiah(totalNilai), fontSize = 13.sp, fontWeight = FontWeight.Bold, color = ApexRed, maxLines = 1, overflow = TextOverflow.Ellipsis)
                                    Text("Akumulatif", fontSize = 9.sp, color = textSecondary, maxLines = 1)
                                }
                            }

                            // Rata-rata per Transaksi
                            Card(
                                modifier = Modifier
                                    .weight(1f)
                                    .height(82.dp),
                                shape = RoundedCornerShape(12.dp),
                                colors = CardDefaults.cardColors(containerColor = cardBg),
                                border = androidx.compose.foundation.BorderStroke(1.dp, borderCol)
                            ) {
                                Column(
                                    modifier = Modifier
                                        .fillMaxSize()
                                        .padding(8.dp),
                                    verticalArrangement = Arrangement.SpaceBetween
                                ) {
                                    Text("RATA-RATA", fontSize = 8.sp, fontWeight = FontWeight.Bold, color = textTertiary, maxLines = 1)
                                    Text(Formatters.formatRupiah(rataRataNilai), fontSize = 13.sp, fontWeight = FontWeight.Bold, color = StitchTertiary, maxLines = 1, overflow = TextOverflow.Ellipsis)
                                    Text("Basket Size", fontSize = 9.sp, color = textSecondary, maxLines = 1)
                                }
                            }
                        }

                        Spacer(modifier = Modifier.height(12.dp))

                        // 4. FILTER PERIODE CHIPS
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .horizontalScroll(rememberScrollState()),
                            horizontalArrangement = Arrangement.spacedBy(6.dp)
                        ) {
                            listOf("Semua", "Hari ini", "Minggu ini", "Bulan ini", "Tahun ini", "Custom").forEach { preset ->
                                val isSel = selectedPeriodFilter == preset
                                FilterChip(
                                    selected = isSel,
                                    onClick = {
                                        selectedPeriodFilter = preset
                                        if (preset == "Custom") {
                                            showCustomDateDialog = true
                                        }
                                    },
                                    label = {
                                        Text(
                                            text = if (preset == "Custom" && customStartDate != null) "$customStartDate - $customEndDate" else preset,
                                            fontSize = 11.sp
                                        )
                                    },
                                    shape = RoundedCornerShape(8.dp),
                                    colors = FilterChipDefaults.filterChipColors(
                                        selectedContainerColor = ApexRed,
                                        selectedLabelColor = Color.White
                                    )
                                )
                            }
                        }

                        Spacer(modifier = Modifier.height(10.dp))
                    }
                }

                // 5. LIST INVOICE
                if (filteredInvoices.isEmpty()) {
                    item {
                        Box(
                            modifier = Modifier
                                .fillMaxWidth()
                                .padding(32.dp),
                            contentAlignment = Alignment.Center
                        ) {
                            Column(horizontalAlignment = Alignment.CenterHorizontally) {
                                Icon(Icons.Default.Receipt, contentDescription = null, tint = textTertiary, modifier = Modifier.size(42.dp))
                                Spacer(modifier = Modifier.height(8.dp))
                                Text("Tidak ada invoice pada periode ini", fontWeight = FontWeight.Bold, fontSize = 13.sp, color = textPrimary)
                                Text("Coba ubah filter periode di atas", fontSize = 11.sp, color = textSecondary)
                            }
                        }
                    }
                } else {
                    items(filteredInvoices, key = { it.id }) { inv ->
                        val payments = paymentsByInvoice[inv.id].orEmpty()
                        val totalPaid = payments.sumOf { it.jumlah }
                        val payStatus = when {
                            totalPaid >= inv.totalAkhir && inv.totalAkhir > 0 -> "Lunas"
                            totalPaid > 0 -> "DP"
                            else -> "Belum Lunas"
                        }

                        Card(
                            modifier = Modifier
                                .fillMaxWidth()
                                .padding(horizontal = 16.dp, vertical = 5.dp)
                                .clickable {
                                    navController.navigate(Screen.OrderDetail.createRoute(inv.id))
                                },
                            shape = RoundedCornerShape(12.dp),
                            colors = CardDefaults.cardColors(containerColor = cardBg),
                            border = androidx.compose.foundation.BorderStroke(1.dp, borderCol)
                        ) {
                            Column(modifier = Modifier.padding(14.dp)) {
                                Row(
                                    modifier = Modifier.fillMaxWidth(),
                                    horizontalArrangement = Arrangement.SpaceBetween,
                                    verticalAlignment = Alignment.CenterVertically
                                ) {
                                    Column {
                                        Text(
                                            text = inv.nomorInvoice,
                                            fontFamily = FontFamily.Monospace,
                                            fontSize = 13.sp,
                                            fontWeight = FontWeight.Bold,
                                            color = ApexRed
                                        )
                                        Text(
                                            text = inv.tanggal,
                                            fontSize = 11.sp,
                                            color = textSecondary
                                        )
                                    }

                                    // Status Badge (Lunas / DP / Belum Lunas)
                                    Surface(
                                        shape = RoundedCornerShape(6.dp),
                                        color = when (payStatus) {
                                            "Lunas" -> StitchTertiaryContainer
                                            "DP" -> Color(0xFFE0F2FE)
                                            else -> Color(0xFFFEF3C7)
                                        }
                                    ) {
                                        Text(
                                            text = payStatus.uppercase(),
                                            fontSize = 10.sp,
                                            fontWeight = FontWeight.Bold,
                                            color = when (payStatus) {
                                                "Lunas" -> StitchTertiary
                                                "DP" -> Color(0xFF0369A1)
                                                else -> Color(0xFF92400E)
                                            },
                                            modifier = Modifier.padding(horizontal = 8.dp, vertical = 3.dp)
                                        )
                                    }
                                }

                                Spacer(modifier = Modifier.height(10.dp))
                                HorizontalDivider(color = borderCol, thickness = 0.6.dp)
                                Spacer(modifier = Modifier.height(10.dp))

                                Row(
                                    modifier = Modifier.fillMaxWidth(),
                                    horizontalArrangement = Arrangement.SpaceBetween,
                                    verticalAlignment = Alignment.CenterVertically
                                ) {
                                    Row(verticalAlignment = Alignment.CenterVertically) {
                                        Text(
                                            text = "Status Pesanan: ",
                                            fontSize = 11.sp,
                                            color = textSecondary
                                        )
                                        Text(
                                            text = inv.statusPesanan,
                                            fontSize = 11.sp,
                                            fontWeight = FontWeight.SemiBold,
                                            color = textPrimary
                                        )
                                    }

                                    Row(verticalAlignment = Alignment.CenterVertically) {
                                        Text(
                                            text = Formatters.formatRupiah(inv.totalAkhir),
                                            fontSize = 13.sp,
                                            fontWeight = FontWeight.Bold,
                                            color = textPrimary
                                        )
                                        Spacer(modifier = Modifier.width(4.dp))
                                        Icon(Icons.Default.ChevronRight, contentDescription = null, tint = textTertiary, modifier = Modifier.size(16.dp))
                                    }
                                }

                                Spacer(modifier = Modifier.height(8.dp))

                                Row(
                                    modifier = Modifier.fillMaxWidth(),
                                    horizontalArrangement = Arrangement.End
                                ) {
                                    OutlinedButton(
                                        onClick = {
                                            navController.navigate(Screen.CreateInvoice.createRoute(reorderFrom = inv.id))
                                        },
                                        shape = RoundedCornerShape(8.dp),
                                        border = androidx.compose.foundation.BorderStroke(1.dp, ApexRed.copy(alpha = 0.7f)),
                                        colors = ButtonDefaults.outlinedButtonColors(contentColor = ApexRed),
                                        contentPadding = PaddingValues(horizontal = 10.dp, vertical = 4.dp),
                                        modifier = Modifier.height(30.dp)
                                    ) {
                                        Icon(Icons.Default.Repeat, contentDescription = null, modifier = Modifier.size(13.dp))
                                        Spacer(modifier = Modifier.width(4.dp))
                                        Text("Pesan Ulang", fontSize = 11.sp, fontWeight = FontWeight.Bold)
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // Custom Date Range Dialog (kalender pilih tanggal A s.d. B)
    if (showCustomDateDialog) {
        val isoFmt = SimpleDateFormat("yyyy-MM-dd", Locale.US)
        val idFmt = SimpleDateFormat("dd/MM/yyyy", Locale.getDefault())
        fun toIso(d: String?): String? = try { d?.let { isoFmt.format(idFmt.parse(it)!!) } } catch (e: Exception) { null }
        com.gudangku.admin.ui.components.DateRangePickerDialog(
            initialStartIso = toIso(customStartDate),
            initialEndIso = toIso(customEndDate),
            onDismiss = { showCustomDateDialog = false },
            onConfirm = { s, e ->
                customStartDate = idFmt.format(isoFmt.parse(s)!!)
                customEndDate = idFmt.format(isoFmt.parse(e)!!)
                showCustomDateDialog = false
            }
        )
    }
}
