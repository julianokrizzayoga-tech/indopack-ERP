package com.gudangku.admin.ui.screens.orders

import android.content.Intent
import android.widget.Toast
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.filled.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.core.content.FileProvider
import androidx.navigation.NavController
import com.gudangku.admin.GudangKuApp
import com.gudangku.admin.data.local.entities.CustomerEntity
import com.gudangku.admin.ui.navigation.Screen
import com.gudangku.admin.ui.screens.invoices.StitchNewCustomerDialog
import com.gudangku.admin.ui.theme.*
import com.gudangku.admin.utils.Formatters
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.apache.poi.xssf.usermodel.XSSFWorkbook
import java.io.File
import java.io.FileOutputStream

data class CustomerRankingItem(
    val customer: CustomerEntity,
    val totalSpend: Double,
    val totalOrders: Int,
    val unpaidCount: Int,
    val lastOrderDate: String?
)

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun CustomerListScreen(
    navController: NavController,
    onBackClick: () -> Unit
) {
    val context = LocalContext.current
    val repository = (context.applicationContext as GudangKuApp).repository
    val scope = rememberCoroutineScope()
    // Impor customer dari Excel Master List lama
    val pilihExcel = androidx.activity.compose.rememberLauncherForActivityResult(androidx.activity.result.contract.ActivityResultContracts.OpenDocument()) { uri ->
        if (uri == null) return@rememberLauncherForActivityResult
        scope.launch {
            try {
                val daftar = kotlinx.coroutines.withContext(kotlinx.coroutines.Dispatchers.IO) {
                    context.contentResolver.openInputStream(uri)!!.use { com.gudangku.admin.utils.ImporMasterList.bacaCustomer(it) }
                }
                val baru = repository.imporCustomerLama(daftar)
                Toast.makeText(context, "${daftar.size} customer terbaca, $baru customer baru ditambahkan", Toast.LENGTH_LONG).show()
            } catch (e: Exception) {
                Toast.makeText(context, "Gagal impor: ${e.message}", Toast.LENGTH_LONG).show()
            }
        }
    }

    val isDark = MaterialTheme.colorScheme.background.red < 0.5f
    val bgPage = MaterialTheme.colorScheme.background
    val cardBg = if (isDark) CardDark else Color.White
    val subCardBg = if (isDark) CardDarkElevated else SurfaceContainerLow
    val borderCol = if (isDark) BorderDark else BorderLight
    val textPrimary = MaterialTheme.colorScheme.onBackground
    val textSecondary = if (isDark) TextSecondary else TextSecondaryLight

    val allCustomers by repository.getAllCustomersFlow().collectAsState(initial = emptyList())
    val allInvoices by repository.getAllInvoicesFlow().collectAsState(initial = emptyList())

    var searchQuery by remember { mutableStateOf("") }
    var selectedFilter by remember { mutableStateOf("Semua") } // "Semua", "Top 5 Spender", "Punya Order", "Belum Order"
    var showNewCustomerDialog by remember { mutableStateOf(false) }

    // Map Invoices to Customer
    val invoicesByCustomer = remember(allInvoices) {
        allInvoices.groupBy { it.customerId }
    }

    // Rank customers by Total Spending Descending
    val rankedCustomers = remember(allCustomers, invoicesByCustomer) {
        allCustomers.map { cust ->
            val custInvoices = invoicesByCustomer[cust.id] ?: emptyList()
            val total = custInvoices.sumOf { it.totalAkhir }
            val count = custInvoices.size
            val unpaid = custInvoices.count {
                !it.statusPesanan.equals("Selesai", ignoreCase = true)
            }
            val lastDate = custInvoices.maxByOrNull { it.tanggal }?.tanggal
            CustomerRankingItem(
                customer = cust,
                totalSpend = total,
                totalOrders = count,
                unpaidCount = unpaid,
                lastOrderDate = lastDate
            )
        }.sortedByDescending { it.totalSpend }
    }

    // Filtered by Search & Chip
    val filteredCustomers = remember(rankedCustomers, searchQuery, selectedFilter) {
        var list = rankedCustomers
        if (searchQuery.isNotBlank()) {
            val q = searchQuery.trim().lowercase()
            list = list.filter {
                it.customer.namaCustomer.lowercase().contains(q) ||
                        (it.customer.namaBisnis?.lowercase()?.contains(q) == true) ||
                        (it.customer.lokasi?.lowercase()?.contains(q) == true) ||
                        (it.customer.alamat.lowercase().contains(q)) ||
                        (it.customer.phone?.contains(q) == true)
            }
        }
        when (selectedFilter) {
            "Ada Piutang" -> list.filter { it.unpaidCount > 0 }
            "Aktif Belanja" -> list.filter { it.totalOrders > 0 }
            "Belum Order" -> list.filter { it.totalOrders == 0 }
            else -> list
        }
    }

    val totalAkumulasiOmset = remember(rankedCustomers) { rankedCustomers.sumOf { it.totalSpend } }
    val totalSemuaOrder = remember(rankedCustomers) { rankedCustomers.sumOf { it.totalOrders } }

    fun exportCustomerRankingExcel() {
        scope.launch {
            try {
                Toast.makeText(context, "Mengekspor daftar customer ke Excel...", Toast.LENGTH_SHORT).show()
                val file = withContext(Dispatchers.IO) {
                    val workbook = XSSFWorkbook()
                    val sheet = workbook.createSheet("Daftar Ranking Customer")

                    val headers = listOf("Rank", "ID Customer", "Nama Customer", "Nama Bisnis", "No. Telepon", "Kota / Alamat", "Total Omset (Rp)", "Jumlah Pesanan", "Status Piutang")
                    com.gudangku.admin.utils.ExcelStyleHelper.writeHeader(sheet, headers, workbook)

                    val textS = com.gudangku.admin.utils.ExcelStyleHelper.textStyle(workbook)
                    val centerS = com.gudangku.admin.utils.ExcelStyleHelper.textStyle(workbook, org.apache.poi.ss.usermodel.HorizontalAlignment.CENTER)
                    val rupiahS = com.gudangku.admin.utils.ExcelStyleHelper.rupiahStyle(workbook)
                    val qtyS = com.gudangku.admin.utils.ExcelStyleHelper.qtyStyle(workbook)

                    rankedCustomers.forEachIndexed { idx, item ->
                        val row = sheet.createRow(idx + 2)
                        row.heightInPoints = 22f
                        row.createCell(0).apply { setCellValue((idx + 1).toDouble()); setCellStyle(qtyS) }
                        row.createCell(1).apply { setCellValue(item.customer.id); setCellStyle(textS) }
                        row.createCell(2).apply { setCellValue(item.customer.namaCustomer); setCellStyle(textS) }
                        row.createCell(3).apply { setCellValue(item.customer.namaBisnis ?: "-"); setCellStyle(textS) }
                        row.createCell(4).apply { setCellValue(item.customer.phone ?: "-"); setCellStyle(textS) }
                        row.createCell(5).apply { setCellValue("${item.customer.lokasi ?: ""} ${item.customer.alamat}".trim()); setCellStyle(textS) }
                        row.createCell(6).apply { setCellValue(item.totalSpend); setCellStyle(rupiahS) }
                        row.createCell(7).apply { setCellValue(item.totalOrders.toDouble()); setCellStyle(qtyS) }
                        row.createCell(8).apply { setCellValue(if (item.unpaidCount > 0) "${item.unpaidCount} Belum Lunas" else "Lunas / Tidak Ada"); setCellStyle(centerS) }
                    }

                    if (rankedCustomers.isNotEmpty()) {
                        com.gudangku.admin.utils.ExcelStyleHelper.writeTotalRow(
                            sheet = sheet,
                            wb = workbook,
                            totalRowIndex = rankedCustomers.size + 2,
                            firstDataRow = 2,
                            lastDataRow = rankedCustomers.size + 1,
                            labelColumn = 2,
                            rupiahColumns = setOf(6),
                            qtyColumns = setOf(7)
                        )
                    }

                    com.gudangku.admin.utils.ExcelStyleHelper.autosizeColumns(sheet, headers.size)

                    val exportDir = File(context.cacheDir, "exports").apply { mkdirs() }
                    val outFile = File(exportDir, "Ranking_Customer_${System.currentTimeMillis()}.xlsx")
                    FileOutputStream(outFile).use { workbook.write(it) }
                    workbook.close()
                    outFile
                }

                val uri = FileProvider.getUriForFile(context, "${context.packageName}.provider", file)
                val intent = Intent(Intent.ACTION_SEND).apply {
                    type = "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet"
                    putExtra(Intent.EXTRA_STREAM, uri)
                    flags = Intent.FLAG_GRANT_READ_URI_PERMISSION
                }
                context.startActivity(Intent.createChooser(intent, "Bagikan Daftar Customer Excel"))
            } catch (t: Throwable) {
                t.printStackTrace()
                Toast.makeText(context, "Gagal ekspor Excel: ${t.localizedMessage}", Toast.LENGTH_SHORT).show()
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
                            IconButton(onClick = onBackClick, modifier = Modifier.size(44.dp)) {
                                Icon(Icons.AutoMirrored.Filled.ArrowBack, contentDescription = "Kembali", tint = textPrimary)
                            }
                            Spacer(modifier = Modifier.width(8.dp))
                            Column {
                                Text(
                                    text = "Daftar Customer",
                                    fontSize = 18.sp,
                                    fontWeight = FontWeight.Bold,
                                    color = textPrimary
                                )
                                Text(
                                    text = "${allCustomers.size} Pelanggan • Dirangking Nilai Belanja",
                                    fontSize = 11.sp,
                                    color = textSecondary
                                )
                            }
                        }

                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Button(
                                onClick = { showNewCustomerDialog = true },
                                shape = RoundedCornerShape(10.dp),
                                colors = ButtonDefaults.buttonColors(containerColor = ApexRed),
                                contentPadding = PaddingValues(horizontal = 12.dp, vertical = 6.dp),
                                modifier = Modifier.height(36.dp)
                            ) {
                                Icon(Icons.Default.PersonAdd, contentDescription = null, modifier = Modifier.size(16.dp))
                                Spacer(modifier = Modifier.width(4.dp))
                                Text("+ Baru", fontSize = 12.sp, fontWeight = FontWeight.Bold)
                            }
                            // Menu lain: calon customer (prospek), impor Excel lama, ekspor ranking
                            Box {
                                var menuLain by remember { mutableStateOf(false) }
                                IconButton(onClick = { menuLain = true }) {
                                    Icon(Icons.Default.MoreVert, contentDescription = "Menu lain", tint = textPrimary)
                                }
                                DropdownMenu(expanded = menuLain, onDismissRequest = { menuLain = false }) {
                                    DropdownMenuItem(
                                        text = { Column { Text("Prospek"); Text("Calon customer & follow-up", fontSize = 11.sp, color = textSecondary) } },
                                        onClick = { menuLain = false; navController.navigate(com.gudangku.admin.ui.navigation.Screen.Prospek.route) }
                                    )
                                    DropdownMenuItem(
                                        text = { Column { Text("Impor dari Excel"); Text("Customer dari Master List lama", fontSize = 11.sp, color = textSecondary) } },
                                        onClick = { menuLain = false; pilihExcel.launch(arrayOf("application/vnd.openxmlformats-officedocument.spreadsheetml.sheet", "application/vnd.ms-excel")) }
                                    )
                                    DropdownMenuItem(
                                        text = { Text("Ekspor ranking ke Excel") },
                                        onClick = { menuLain = false; exportCustomerRankingExcel() }
                                    )
                                }
                            }
                        }
                    }
                }
            }
        },
        containerColor = bgPage
    ) { innerPadding ->
        LazyColumn(
            modifier = Modifier
                .fillMaxSize()
                .padding(innerPadding),
            contentPadding = PaddingValues(16.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp)
        ) {
            // 1. KPI SUMMARY CARDS (Proper & High Visibility)
            item {
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.spacedBy(10.dp)
                ) {
                    Card(
                        modifier = Modifier
                            .weight(1f)
                            .wrapContentHeight()
                            .heightIn(min = 96.dp),
                        shape = RoundedCornerShape(14.dp),
                        colors = CardDefaults.cardColors(containerColor = cardBg),
                        border = androidx.compose.foundation.BorderStroke(1.2.dp, borderCol),
                        elevation = CardDefaults.cardElevation(defaultElevation = 2.dp)
                    ) {
                        Column(
                            modifier = Modifier
                                .fillMaxWidth()
                                .padding(12.dp),
                            verticalArrangement = Arrangement.spacedBy(6.dp)
                        ) {
                            Row(
                                modifier = Modifier.fillMaxWidth(),
                                horizontalArrangement = Arrangement.SpaceBetween,
                                verticalAlignment = Alignment.CenterVertically
                            ) {
                                Text("TOTAL CUSTOMER", fontSize = 10.sp, fontWeight = FontWeight.Bold, color = textSecondary)
                                Surface(
                                    shape = CircleShape,
                                    color = StitchTertiaryContainer,
                                    modifier = Modifier.size(24.dp)
                                ) {
                                    Box(contentAlignment = Alignment.Center) {
                                        Icon(Icons.Default.Groups, contentDescription = null, tint = StitchTertiaryDark, modifier = Modifier.size(14.dp))
                                    }
                                }
                            }
                            Text("${allCustomers.size}", fontSize = 22.sp, fontWeight = FontWeight.ExtraBold, color = textPrimary)
                            Text("${rankedCustomers.count { it.totalOrders > 0 }} Aktif Belanja", fontSize = 11.sp, fontWeight = FontWeight.SemiBold, color = StitchTertiaryDark)
                        }
                    }

                    Card(
                        modifier = Modifier
                            .weight(1.3f)
                            .wrapContentHeight()
                            .heightIn(min = 96.dp),
                        shape = RoundedCornerShape(14.dp),
                        colors = CardDefaults.cardColors(containerColor = cardBg),
                        border = androidx.compose.foundation.BorderStroke(1.2.dp, borderCol),
                        elevation = CardDefaults.cardElevation(defaultElevation = 2.dp)
                    ) {
                        Column(
                            modifier = Modifier
                                .fillMaxWidth()
                                .padding(12.dp),
                            verticalArrangement = Arrangement.spacedBy(6.dp)
                        ) {
                            Row(
                                modifier = Modifier.fillMaxWidth(),
                                horizontalArrangement = Arrangement.SpaceBetween,
                                verticalAlignment = Alignment.CenterVertically
                            ) {
                                Text("TOTAL OMSET", fontSize = 10.sp, fontWeight = FontWeight.Bold, color = textSecondary)
                                Surface(
                                    shape = CircleShape,
                                    color = ApexRedContainer,
                                    modifier = Modifier.size(24.dp)
                                ) {
                                    Box(contentAlignment = Alignment.Center) {
                                        Icon(Icons.Default.TrendingUp, contentDescription = null, tint = ApexRedDark, modifier = Modifier.size(14.dp))
                                    }
                                }
                            }
                            Text(
                                text = Formatters.formatRupiah(totalAkumulasiOmset),
                                fontSize = 17.sp,
                                fontWeight = FontWeight.ExtraBold,
                                color = ApexRed,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis
                            )
                            Text("$totalSemuaOrder Total Invoice Selesai", fontSize = 11.sp, fontWeight = FontWeight.Medium, color = textSecondary)
                        }
                    }
                }
            }

            // 2. SEARCH BAR & FILTERS
            item {
                OutlinedTextField(
                    value = searchQuery,
                    onValueChange = { searchQuery = it },
                    placeholder = { Text("Cari nama customer, cafe/bisnis, kota...", fontSize = 13.sp) },
                    leadingIcon = { Icon(Icons.Default.Search, contentDescription = null, tint = textSecondary) },
                    trailingIcon = {
                        if (searchQuery.isNotEmpty()) {
                            IconButton(onClick = { searchQuery = "" }) {
                                Icon(Icons.Default.Clear, contentDescription = "Hapus", tint = textSecondary)
                            }
                        }
                    },
                    shape = RoundedCornerShape(12.dp),
                    colors = OutlinedTextFieldDefaults.colors(
                        focusedContainerColor = cardBg,
                        unfocusedContainerColor = cardBg,
                        focusedBorderColor = ApexRed,
                        unfocusedBorderColor = borderCol
                    ),
                    modifier = Modifier.fillMaxWidth(),
                    singleLine = true
                )
            }

            // Filter Chips Row
            item {
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .horizontalScroll(rememberScrollState()),
                    horizontalArrangement = Arrangement.spacedBy(6.dp)
                ) {
                    listOf("Semua", "Ada Piutang", "Aktif Belanja", "Belum Order").forEach { filterText ->
                        val isSelected = selectedFilter == filterText
                        Surface(
                            shape = RoundedCornerShape(20.dp),
                            color = if (isSelected) ApexRed else cardBg,
                            border = if (isSelected) null else androidx.compose.foundation.BorderStroke(1.dp, borderCol),
                            modifier = Modifier.clickable { selectedFilter = filterText }
                        ) {
                            Text(
                                text = filterText,
                                fontSize = 11.sp,
                                fontWeight = if (isSelected) FontWeight.Bold else FontWeight.Normal,
                                color = if (isSelected) Color.White else textPrimary,
                                modifier = Modifier.padding(horizontal = 12.dp, vertical = 6.dp)
                            )
                        }
                    }
                }
            }

            // 3. CUSTOMER LIST ITEMS
            if (filteredCustomers.isEmpty()) {
                item {
                    Card(
                        modifier = Modifier.fillMaxWidth().padding(top = 24.dp),
                        shape = RoundedCornerShape(16.dp),
                        colors = CardDefaults.cardColors(containerColor = cardBg),
                        border = androidx.compose.foundation.BorderStroke(1.dp, borderCol)
                    ) {
                        Column(
                            modifier = Modifier.fillMaxWidth().padding(32.dp),
                            horizontalAlignment = Alignment.CenterHorizontally,
                            verticalArrangement = Arrangement.Center
                        ) {
                            Icon(Icons.Default.PeopleOutline, contentDescription = null, modifier = Modifier.size(48.dp), tint = textSecondary.copy(alpha = 0.5f))
                            Spacer(modifier = Modifier.height(10.dp))
                            Text("Tidak ada customer yang sesuai", fontWeight = FontWeight.Bold, fontSize = 14.sp, color = textPrimary)
                            Text("Coba cari dengan kata kunci lain atau tambah customer baru.", fontSize = 11.sp, color = textSecondary, textAlign = TextAlign.Center)
                        }
                    }
                }
            } else {
                itemsIndexed(filteredCustomers) { index, item ->
                    val businessName = item.customer.namaBisnis?.takeIf { it.isNotBlank() }
                    val mainTitle = businessName ?: item.customer.namaCustomer
                    val subtitlePic = if (businessName != null && item.customer.namaCustomer.isNotBlank() && item.customer.namaCustomer != businessName) "PIC: ${item.customer.namaCustomer}" else null

                    val initials = remember(mainTitle) {
                        val clean = mainTitle.trim()
                        val parts = clean.split(" ").filter { it.isNotBlank() }
                        if (parts.size >= 2) {
                            "${parts[0].first().uppercaseChar()}${parts[1].first().uppercaseChar()}"
                        } else {
                            clean.take(2).uppercase()
                        }
                    }

                    Card(
                        shape = RoundedCornerShape(14.dp),
                        colors = CardDefaults.cardColors(containerColor = cardBg),
                        border = androidx.compose.foundation.BorderStroke(1.dp, borderCol),
                        modifier = Modifier
                            .fillMaxWidth()
                            .clickable {
                                navController.navigate(Screen.CustomerDetail.createRoute(item.customer.id))
                            }
                    ) {
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .padding(12.dp),
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            // Client Avatar with Brand Initials
                            Surface(
                                shape = RoundedCornerShape(10.dp),
                                color = ApexRedContainer,
                                modifier = Modifier.size(42.dp)
                            ) {
                                Box(contentAlignment = Alignment.Center) {
                                    Text(
                                        text = initials,
                                        fontWeight = FontWeight.Bold,
                                        fontSize = 14.sp,
                                        color = ApexRedDark
                                    )
                                }
                            }

                            Spacer(modifier = Modifier.width(12.dp))

                            // Customer Info
                            Column(modifier = Modifier.weight(1f)) {
                                Text(
                                    text = mainTitle,
                                    fontWeight = FontWeight.Bold,
                                    fontSize = 14.sp,
                                    color = textPrimary,
                                    maxLines = 1,
                                    overflow = TextOverflow.Ellipsis
                                )

                                if (subtitlePic != null) {
                                    Text(
                                        text = subtitlePic,
                                        fontSize = 11.sp,
                                        color = textSecondary,
                                        maxLines = 1,
                                        overflow = TextOverflow.Ellipsis
                                    )
                                }

                                Spacer(modifier = Modifier.height(3.dp))

                                Row(
                                    verticalAlignment = Alignment.CenterVertically,
                                    horizontalArrangement = Arrangement.spacedBy(6.dp)
                                ) {
                                    val lokasiStr = item.customer.lokasi?.takeIf { it.isNotBlank() } ?: item.customer.alamat.take(18).takeIf { it.isNotBlank() }
                                    if (lokasiStr != null) {
                                        Surface(
                                            shape = RoundedCornerShape(4.dp),
                                            color = subCardBg
                                        ) {
                                            Row(
                                                modifier = Modifier.padding(horizontal = 4.dp, vertical = 1.dp),
                                                verticalAlignment = Alignment.CenterVertically
                                            ) {
                                                Icon(Icons.Default.Place, contentDescription = null, tint = textSecondary, modifier = Modifier.size(10.dp))
                                                Spacer(modifier = Modifier.width(2.dp))
                                                Text(lokasiStr, fontSize = 9.sp, color = textSecondary)
                                            }
                                        }
                                    }
                                    val phoneStr = item.customer.phone?.takeIf { it.isNotBlank() }
                                    if (phoneStr != null) {
                                        Row(verticalAlignment = Alignment.CenterVertically) {
                                            Icon(Icons.Default.Phone, contentDescription = null, tint = textSecondary, modifier = Modifier.size(10.dp))
                                            Spacer(modifier = Modifier.width(2.dp))
                                            Text(phoneStr, fontSize = 9.sp, color = textSecondary)
                                        }
                                    }
                                }
                            }

                            Spacer(modifier = Modifier.width(8.dp))

                            // Right Metrics (Total Spend & Orders & Payment Status)
                            Column(horizontalAlignment = Alignment.End) {
                                Text(
                                    text = Formatters.formatRupiah(item.totalSpend),
                                    fontWeight = FontWeight.Bold,
                                    fontSize = 13.sp,
                                    color = if (item.totalSpend > 0) textPrimary else textSecondary
                                )
                                Text(
                                    text = "${item.totalOrders} Pesanan",
                                    fontSize = 10.sp,
                                    color = textSecondary
                                )
                                Spacer(modifier = Modifier.height(2.dp))
                                if (item.unpaidCount > 0) {
                                    Surface(
                                        shape = RoundedCornerShape(4.dp),
                                        color = Color(0xFFFEE2E2)
                                    ) {
                                        Text(
                                            text = "${item.unpaidCount} Belum Lunas",
                                            fontSize = 9.sp,
                                            fontWeight = FontWeight.Bold,
                                            color = Color(0xFFDC2626),
                                            modifier = Modifier.padding(horizontal = 4.dp, vertical = 1.dp)
                                        )
                                    }
                                } else if (item.totalOrders > 0) {
                                    Surface(
                                        shape = RoundedCornerShape(4.dp),
                                        color = Color(0xFFDCFCE7)
                                    ) {
                                        Text(
                                            text = "Lunas",
                                            fontSize = 9.sp,
                                            fontWeight = FontWeight.Bold,
                                            color = Color(0xFF16A34A),
                                            modifier = Modifier.padding(horizontal = 4.dp, vertical = 1.dp)
                                        )
                                    }
                                }
                            }

                            Spacer(modifier = Modifier.width(4.dp))
                            Icon(
                                Icons.Default.ChevronRight,
                                contentDescription = "Detail",
                                tint = textSecondary.copy(alpha = 0.5f),
                                modifier = Modifier.size(18.dp)
                            )
                        }
                    }
                }
            }
        }
    }

    // Reuse StitchNewCustomerDialog from CreateInvoiceScreen
    if (showNewCustomerDialog) {
        StitchNewCustomerDialog(
            cardBg = cardBg,
            subCardBg = subCardBg,
            borderCol = borderCol,
            textPrimary = textPrimary,
            textSecondary = textSecondary,
            onDismiss = { showNewCustomerDialog = false },
            onSave = { newCust ->
                scope.launch {
                    repository.saveCustomer(newCust)
                }
                Toast.makeText(context, "Customer ${newCust.namaCustomer} berhasil ditambahkan!", Toast.LENGTH_SHORT).show()
                showNewCustomerDialog = false
            }
        )
    }
}
