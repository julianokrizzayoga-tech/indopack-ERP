package com.gudangku.admin.ui.screens.stock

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
import androidx.lifecycle.viewmodel.compose.viewModel
import androidx.navigation.NavController
import com.gudangku.admin.data.local.entities.ProductEntity
import com.gudangku.admin.ui.navigation.Screen
import com.gudangku.admin.ui.theme.*
import com.gudangku.admin.utils.Formatters
import android.net.Uri
import android.widget.Toast
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import java.io.File
import java.util.Calendar

@Composable
fun ProductListScreen(
    navController: NavController,
    viewModel: StockViewModel = viewModel()
) {
    val context = androidx.compose.ui.platform.LocalContext.current
    val isDark = MaterialTheme.colorScheme.background.red < 0.5f

    val bgPage = MaterialTheme.colorScheme.background
    val cardBg = if (isDark) CardDark else Color.White
    val subCardBg = if (isDark) CardDarkElevated else SurfaceContainerLow
    val borderCol = if (isDark) BorderDark else BorderLight
    val textPrimary = MaterialTheme.colorScheme.onBackground
    val textSecondary = if (isDark) TextSecondary else TextSecondaryLight
    val textTertiary = if (isDark) TextTertiary else TextTertiaryLight

    val products by viewModel.products.collectAsState()
    val allMovements by viewModel.allMovements.collectAsState()
    val searchQuery by viewModel.searchQuery.collectAsState()
    val selectedCategory by viewModel.selectedCategory.collectAsState()

    // Lookup data for product form dropdowns
    val materialOptions by viewModel.materialLookups.collectAsState()
    val warnaOptions by viewModel.warnaLookups.collectAsState()
    val bottomTypeOptions by viewModel.bottomTypeLookups.collectAsState()
    val merkOptions by viewModel.merkLookups.collectAsState()
    val ukuranOptions by viewModel.ukuranLookups.collectAsState()
    val modelOptions by viewModel.modelLookups.collectAsState()
    val kategoriOptions by viewModel.kategoriLookups.collectAsState()

    var showAddDialog by remember { mutableStateOf(false) }
    var productToDuplicate by remember { mutableStateOf<ProductEntity?>(null) }
    var filterOnlyCriticalStock by remember { mutableStateOf(false) }
    var showAddCategoryDialog by remember { mutableStateOf(false) }
    var showExportMenu by remember { mutableStateOf(false) }
    var showPeriodDialog by remember { mutableStateOf(false) }
    var showOpnameDialog by remember { mutableStateOf(false) }
    var showSesiOpname by remember { mutableStateOf(false) }
    var showReturDialog by remember { mutableStateOf(false) }
    var showExportStockDialog by remember { mutableStateOf(false) }
    var selectedProductForPriceUpdate by remember { mutableStateOf<ProductEntity?>(null) }
    var showPriceUpdatePreviewDialog by remember { mutableStateOf(false) }

    var importMasterResult by remember { mutableStateOf<com.gudangku.admin.utils.ParsedImportMasterBarang?>(null) }
    var showImportMasterPreviewDialog by remember { mutableStateOf(false) }
    var isImportingMaster by remember { mutableStateOf(false) }
    var productToDelete by remember { mutableStateOf<ProductEntity?>(null) }

    val importMasterExcelLauncher = rememberLauncherForActivityResult(
        contract = ActivityResultContracts.OpenDocument()
    ) { uri: Uri? ->
        if (uri != null) {
            try {
                context.contentResolver.openInputStream(uri)?.use { stream ->
                    val result = com.gudangku.admin.utils.ExcelService.parseImportMasterBarangExcel(stream, products)
                    importMasterResult = result
                    showImportMasterPreviewDialog = true
                }
            } catch (e: Exception) {
                Toast.makeText(context, "Gagal membaca file Excel: ${e.message}", Toast.LENGTH_LONG).show()
            }
        }
    }

    val priceUpdateExcelLauncher = rememberLauncherForActivityResult(
        contract = ActivityResultContracts.OpenDocument()
    ) { uri: Uri? ->
        if (uri != null) {
            viewModel.parsePriceUpdateExcel(
                uri = uri,
                onParsed = {
                    showPriceUpdatePreviewDialog = true
                },
                onError = { errMsg ->
                    Toast.makeText(context, errMsg, Toast.LENGTH_LONG).show()
                }
            )
        }
    }

    val returList by viewModel.returList.collectAsState()
    val allInvoices by viewModel.allInvoices.collectAsState()
    var activeStockTab by remember { mutableStateOf(0) } // 0: Katalog SKU, 1: Retur Barang

    fun shareExcel(file: File, dialogTitle: String) {
        val uri = androidx.core.content.FileProvider.getUriForFile(context, "${context.packageName}.provider", file)
        val intent = android.content.Intent(android.content.Intent.ACTION_SEND).apply {
            type = "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet"
            putExtra(android.content.Intent.EXTRA_STREAM, uri)
            flags = android.content.Intent.FLAG_GRANT_READ_URI_PERMISSION
        }
        context.startActivity(android.content.Intent.createChooser(intent, dialogTitle))
    }

    // Aggregate Metrics
    val totalFisik = products.sumOf { it.stockQty.toLong() }
    val menipisCount = products.count { it.stockQty <= 1000 }
    val bodyCount = products.count { it.kategori.equals("BODY", ignoreCase = true) }
    val tutupCount = products.count { it.kategori.equals("TUTUP", ignoreCase = true) }
    val displayProducts = remember(products, filterOnlyCriticalStock) {
        if (filterOnlyCriticalStock) products.filter { it.stockQty <= 1000 } else products
    }

    // Pulsing animation for warning badge
    val infiniteTransition = rememberInfiniteTransition(label = "pulse")
    val pulseAlpha by infiniteTransition.animateFloat(
        initialValue = 0.4f,
        targetValue = 1f,
        animationSpec = infiniteRepeatable(
            animation = tween(800, easing = FastOutSlowInEasing),
            repeatMode = RepeatMode.Reverse
        ),
        label = "pulseAlpha"
    )

    Scaffold(
        topBar = {
            // Apex Red Stitch Header
            Surface(
                color = cardBg,
                shadowElevation = 0.dp,
                border = androidx.compose.foundation.BorderStroke(1.dp, borderCol),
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
                            IconButton(
                                onClick = {
                                    navController.navigate(Screen.Dashboard.route) {
                                        popUpTo(Screen.Dashboard.route) { inclusive = false }
                                        launchSingleTop = true
                                    }
                                },
                                modifier = Modifier.size(40.dp)
                            ) {
                                Icon(Icons.Default.ArrowBack, contentDescription = "Kembali ke Beranda", tint = textPrimary)
                            }
                            Spacer(modifier = Modifier.width(6.dp))
                            Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
                                Text(
                                    text = "Katalog & Stok",
                                    fontSize = 15.sp,
                                    fontWeight = FontWeight.Bold,
                                    color = textPrimary,
                                    maxLines = 1
                                )
                                Text(
                                    text = "IndoPack Lestari",
                                    fontSize = 11.sp,
                                    color = textSecondary,
                                    maxLines = 1
                                )
                            }
                        }

                        Row(
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(8.dp)
                        ) {
                            // Export Excel Button (dropdown: Data Stok / Barang Keluar)
                            Box {
                                FilledTonalButton(
                                    onClick = { showExportMenu = true },
                                    shape = RoundedCornerShape(10.dp),
                                    colors = ButtonDefaults.filledTonalButtonColors(
                                        containerColor = StitchTertiaryContainer,
                                        contentColor = StitchTertiaryDark
                                    ),
                                    contentPadding = PaddingValues(horizontal = 12.dp, vertical = 0.dp),
                                    modifier = Modifier.height(36.dp)
                                ) {
                                    Icon(Icons.Default.TableView, contentDescription = null, modifier = Modifier.size(15.dp))
                                    Spacer(modifier = Modifier.width(5.dp))
                                    Text("Excel", fontSize = 11.sp, fontWeight = FontWeight.Bold)
                                }

                                DropdownMenu(
                                    expanded = showExportMenu,
                                    onDismissRequest = { showExportMenu = false },
                                    modifier = Modifier.background(cardBg)
                                ) {
                                    DropdownMenuItem(
                                        text = {
                                            Column {
                                                Text(
                                                    "Data Stok Barang (Excel)",
                                                    color = textPrimary,
                                                    fontSize = 13.sp,
                                                    fontWeight = FontWeight.Bold
                                                )
                                                Text(
                                                    "Semua master barang & qty stok",
                                                    color = textTertiary,
                                                    fontSize = 10.sp
                                                )
                                            }
                                        },
                                        leadingIcon = {
                                            Icon(Icons.Default.Inventory2, contentDescription = null, tint = ApexRed)
                                        },
                                        colors = MenuDefaults.itemColors(textColor = textPrimary),
                                        onClick = {
                                            showExportMenu = false
                                            showExportStockDialog = true
                                        }
                                    )
                                    HorizontalDivider(color = borderCol, thickness = 0.6.dp)
                                    DropdownMenuItem(
                                        text = {
                                            Column {
                                                Text(
                                                    "Barang Keluar / Terjual",
                                                    color = textPrimary,
                                                    fontSize = 13.sp,
                                                    fontWeight = FontWeight.Bold
                                                )
                                                Text(
                                                    "Rekap penjualan + total nilai",
                                                    color = textTertiary,
                                                    fontSize = 10.sp
                                                )
                                            }
                                        },
                                        leadingIcon = {
                                            Icon(Icons.Default.ArrowUpward, contentDescription = null, tint = StitchTertiary)
                                        },
                                        colors = MenuDefaults.itemColors(textColor = textPrimary),
                                        onClick = {
                                            showExportMenu = false
                                            showPeriodDialog = true
                                        }
                                    )
                                    HorizontalDivider(color = borderCol, thickness = 0.6.dp)
                                    DropdownMenuItem(
                                        text = {
                                            Column {
                                                Text(
                                                    "Cetak Label QR Massal (PDF)",
                                                    color = textPrimary,
                                                    fontSize = 13.sp,
                                                    fontWeight = FontWeight.Bold
                                                )
                                                Text(
                                                    "Grid 3x4 per lembar A4 label stiker",
                                                    color = textTertiary,
                                                    fontSize = 10.sp
                                                )
                                            }
                                        },
                                        leadingIcon = {
                                            Icon(Icons.Default.QrCode2, contentDescription = null, tint = ApexRed)
                                        },
                                        colors = MenuDefaults.itemColors(textColor = textPrimary),
                                        onClick = {
                                            showExportMenu = false
                                            try {
                                                val file = com.gudangku.admin.utils.QrGenerator.generateMassQrLabelPdf(context, products)
                                                val uri = androidx.core.content.FileProvider.getUriForFile(context, "${context.packageName}.provider", file)
                                                val intent = android.content.Intent(android.content.Intent.ACTION_SEND).apply {
                                                    type = "application/pdf"
                                                    putExtra(android.content.Intent.EXTRA_STREAM, uri)
                                                    flags = android.content.Intent.FLAG_GRANT_READ_URI_PERMISSION
                                                }
                                                context.startActivity(android.content.Intent.createChooser(intent, "Cetak Label QR Gudang"))
                                            } catch (e: Exception) {
                                                android.widget.Toast.makeText(context, "Gagal buat PDF Label: ${e.message}", android.widget.Toast.LENGTH_SHORT).show()
                                            }
                                        }
                                    )
                                    HorizontalDivider(color = borderCol, thickness = 0.6.dp)
                                    DropdownMenuItem(
                                        text = {
                                            Column {
                                                Text(
                                                    "Stock Opname Fisik",
                                                    color = textPrimary,
                                                    fontSize = 13.sp,
                                                    fontWeight = FontWeight.Bold
                                                )
                                                Text(
                                                    "Penyesuaian stok real vs sistem",
                                                    color = textTertiary,
                                                    fontSize = 10.sp
                                                )
                                            }
                                        },
                                        leadingIcon = {
                                            Icon(Icons.Default.Checklist, contentDescription = null, tint = ApexRed)
                                        },
                                        colors = MenuDefaults.itemColors(textColor = textPrimary),
                                        onClick = {
                                            showExportMenu = false
                                            showOpnameDialog = true
                                        }
                                    )
                                    DropdownMenuItem(
                                        text = {
                                            Column {
                                                Text("Sesi Opname (banyak barang)", color = textPrimary, fontSize = 13.sp, fontWeight = FontWeight.Bold)
                                                Text("Hitung banyak barang, terapkan sekaligus", color = textTertiary, fontSize = 10.sp)
                                            }
                                        },
                                        leadingIcon = { Icon(Icons.Default.Checklist, contentDescription = null, tint = ApexRed) },
                                        colors = MenuDefaults.itemColors(textColor = textPrimary),
                                        onClick = {
                                            showExportMenu = false
                                            showSesiOpname = true
                                        }
                                    )
                                    HorizontalDivider(color = borderCol, thickness = 0.6.dp)
                                    DropdownMenuItem(
                                        text = {
                                            Column {
                                                Text(
                                                    "Retur Barang Masuk",
                                                    color = textPrimary,
                                                    fontSize = 13.sp,
                                                    fontWeight = FontWeight.Bold
                                                )
                                                Text(
                                                    "Catat pengembalian barang retur",
                                                    color = textTertiary,
                                                    fontSize = 10.sp
                                                )
                                            }
                                        },
                                        leadingIcon = {
                                            Icon(Icons.Default.AssignmentReturn, contentDescription = null, tint = ApexRed)
                                        },
                                        colors = MenuDefaults.itemColors(textColor = textPrimary),
                                        onClick = {
                                            showExportMenu = false
                                            showReturDialog = true
                                        }
                                    )
                                    HorizontalDivider(color = borderCol, thickness = 0.6.dp)
                                    DropdownMenuItem(
                                        text = {
                                            Column {
                                                Text(
                                                    "Import Master Barang (Excel)",
                                                    color = textPrimary,
                                                    fontSize = 13.sp,
                                                    fontWeight = FontWeight.Bold
                                                )
                                                Text(
                                                    "Tambah puluhan SKU baru otomatis via spreadsheet",
                                                    color = textTertiary,
                                                    fontSize = 10.sp
                                                )
                                            }
                                        },
                                        leadingIcon = {
                                            Icon(Icons.Default.CloudUpload, contentDescription = null, tint = StitchTertiary)
                                        },
                                        colors = MenuDefaults.itemColors(textColor = textPrimary),
                                        onClick = {
                                            showExportMenu = false
                                            importMasterExcelLauncher.launch(
                                                arrayOf(
                                                    "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet",
                                                    "application/vnd.ms-excel"
                                                )
                                            )
                                        }
                                    )
                                    HorizontalDivider(color = borderCol, thickness = 0.6.dp)
                                    DropdownMenuItem(
                                        text = {
                                            Column {
                                                Text(
                                                    "Unduh Template Excel Master",
                                                    color = textPrimary,
                                                    fontSize = 13.sp,
                                                    fontWeight = FontWeight.Bold
                                                )
                                                Text(
                                                    "Format resmi + contoh pengisian cup & tutup",
                                                    color = textTertiary,
                                                    fontSize = 10.sp
                                                )
                                            }
                                        },
                                        leadingIcon = {
                                            Icon(Icons.Default.Download, contentDescription = null, tint = StitchPrimary)
                                        },
                                        colors = MenuDefaults.itemColors(textColor = textPrimary),
                                        onClick = {
                                            showExportMenu = false
                                            try {
                                                val file = com.gudangku.admin.utils.ExcelService.generateTemplateMasterBarang(context)
                                                shareExcel(file, "Bagikan Template Master Barang")
                                            } catch (e: Exception) {
                                                Toast.makeText(context, "Gagal membuat template: ${e.message}", Toast.LENGTH_SHORT).show()
                                            }
                                        }
                                    )
                                }
                            }

                            // Quick Restock Button (Identical 36.dp height & 12.dp horizontal padding)
                            FilledTonalButton(
                                onClick = { navController.navigate(Screen.Restock.route) },
                                shape = RoundedCornerShape(10.dp),
                                colors = ButtonDefaults.filledTonalButtonColors(
                                    containerColor = ApexRedContainer,
                                    contentColor = ApexRedDark
                                ),
                                contentPadding = PaddingValues(horizontal = 12.dp, vertical = 0.dp),
                                modifier = Modifier.height(36.dp)
                            ) {
                                Icon(Icons.Default.UploadFile, contentDescription = null, modifier = Modifier.size(15.dp))
                                Spacer(modifier = Modifier.width(5.dp))
                                Text("Restock", fontSize = 11.sp, fontWeight = FontWeight.Bold)
                            }
                        }
                    }
                }
            }
        },
        floatingActionButton = {
            FloatingActionButton(
                onClick = {
                    if (activeStockTab == 0) showAddDialog = true else showReturDialog = true
                },
                containerColor = ApexRed,
                contentColor = Color.White,
                shape = RoundedCornerShape(16.dp)
            ) {
                Row(
                    modifier = Modifier.padding(horizontal = 14.dp),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Icon(if (activeStockTab == 0) Icons.Default.Add else Icons.Default.AssignmentReturn, contentDescription = null)
                    Spacer(modifier = Modifier.width(6.dp))
                    Text(if (activeStockTab == 0) "Tambah SKU" else "Retur Baru", fontWeight = FontWeight.Bold, fontSize = 13.sp)
                }
            }
        },
        containerColor = bgPage
    ) { padding ->
        Column(
            modifier = Modifier
                .fillMaxSize()
                .padding(padding)
        ) {
            // Segmented Control: "Katalog SKU" vs "Retur Barang" (Simetris dengan border 1.dp)
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(start = 16.dp, end = 16.dp, top = 12.dp, bottom = 4.dp)
                    .clip(RoundedCornerShape(12.dp))
                    .background(subCardBg)
                    .border(1.dp, borderCol, RoundedCornerShape(12.dp))
                    .padding(4.dp),
                horizontalArrangement = Arrangement.spacedBy(4.dp)
            ) {
                Box(
                    modifier = Modifier
                        .weight(1f)
                        .height(36.dp)
                        .clip(RoundedCornerShape(8.dp))
                        .background(if (activeStockTab == 0) cardBg else Color.Transparent)
                        .then(
                            if (activeStockTab == 0) Modifier.border(1.dp, borderCol, RoundedCornerShape(8.dp))
                            else Modifier
                        )
                        .clickable { activeStockTab = 0 },
                    contentAlignment = Alignment.Center
                ) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Text(
                            text = "Katalog SKU",
                            fontSize = 12.sp,
                            fontWeight = if (activeStockTab == 0) FontWeight.Bold else FontWeight.Medium,
                            color = if (activeStockTab == 0) ApexRed else textSecondary
                        )
                        Spacer(modifier = Modifier.width(6.dp))
                        Surface(
                            shape = RoundedCornerShape(10.dp),
                            color = if (activeStockTab == 0) ApexRedContainer else borderCol.copy(alpha = 0.5f)
                        ) {
                            Text(
                                text = "${products.size}",
                                fontSize = 10.sp,
                                fontWeight = FontWeight.Bold,
                                color = if (activeStockTab == 0) ApexRedDark else textSecondary,
                                modifier = Modifier.padding(horizontal = 6.dp, vertical = 2.dp)
                            )
                        }
                    }
                }

                Box(
                    modifier = Modifier
                        .weight(1f)
                        .height(36.dp)
                        .clip(RoundedCornerShape(8.dp))
                        .background(if (activeStockTab == 1) cardBg else Color.Transparent)
                        .then(
                            if (activeStockTab == 1) Modifier.border(1.dp, borderCol, RoundedCornerShape(8.dp))
                            else Modifier
                        )
                        .clickable { activeStockTab = 1 },
                    contentAlignment = Alignment.Center
                ) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Text(
                            text = "Retur Barang",
                            fontSize = 12.sp,
                            fontWeight = if (activeStockTab == 1) FontWeight.Bold else FontWeight.Medium,
                            color = if (activeStockTab == 1) ApexRed else textSecondary
                        )
                        Spacer(modifier = Modifier.width(6.dp))
                        Surface(
                            shape = RoundedCornerShape(10.dp),
                            color = if (activeStockTab == 1) ApexRedContainer else borderCol.copy(alpha = 0.5f)
                        ) {
                            Text(
                                text = "${returList.size}",
                                fontSize = 10.sp,
                                fontWeight = FontWeight.Bold,
                                color = if (activeStockTab == 1) ApexRedDark else textSecondary,
                                modifier = Modifier.padding(horizontal = 6.dp, vertical = 2.dp)
                            )
                        }
                    }
                }
            }

            if (activeStockTab == 1) {
                ReturBarangTabContent(
                    returList = returList,
                    products = products,
                    onUpdateStatus = { returId, newStatus ->
                        viewModel.updateReturStatus(returId, newStatus, {}, {})
                    },
                    onDeleteRetur = { retur ->
                        viewModel.deleteReturBarang(retur, {}, {})
                    },
                    onOpenAddDialog = { showReturDialog = true },
                    modifier = Modifier.weight(1f)
                )
            } else {
                LazyColumn(
                    modifier = Modifier
                        .fillMaxWidth()
                        .weight(1f),
                    contentPadding = PaddingValues(bottom = 96.dp)
                ) {
            // 1. SUB-HEADER & STATS TITLE
            item {
                Column(modifier = Modifier.padding(horizontal = 16.dp, vertical = 12.dp)) {
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.SpaceBetween,
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Column {
                            Text(
                                text = "Stok Gudang Fisik",
                                fontSize = 20.sp,
                                fontWeight = FontWeight.Bold,
                                color = textPrimary
                            )
                            Text(
                                text = "Manajemen inventaris & katalog produk",
                                fontSize = 12.sp,
                                color = textSecondary
                            )
                        }
                        Surface(
                            shape = RoundedCornerShape(20.dp),
                            color = StitchTertiaryContainer
                        ) {
                            Text(
                                text = "${products.size} SKU Aktif",
                                fontSize = 11.sp,
                                fontWeight = FontWeight.Bold,
                                color = StitchTertiary,
                                modifier = Modifier.padding(horizontal = 10.dp, vertical = 4.dp)
                            )
                        }
                    }

                    Spacer(modifier = Modifier.height(14.dp))

                    // 2. METRIC PULSE (3-COLUMN INVENTORY OVERVIEW GRID - SIMETRIS TINGGI SAMA)
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .height(IntrinsicSize.Min),
                        horizontalArrangement = Arrangement.spacedBy(10.dp)
                    ) {
                        // Card 1: TOTAL FISIK
                        Card(
                            modifier = Modifier
                                .weight(1f)
                                .fillMaxHeight(),
                            shape = RoundedCornerShape(12.dp),
                            colors = CardDefaults.cardColors(containerColor = cardBg),
                            border = androidx.compose.foundation.BorderStroke(1.dp, borderCol)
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
                                    Text("TOTAL FISIK", fontSize = 9.sp, fontWeight = FontWeight.Bold, color = textTertiary)
                                    Icon(Icons.Default.Inventory, contentDescription = null, tint = ApexRed, modifier = Modifier.size(14.dp))
                                }
                                Column(modifier = Modifier.padding(vertical = 6.dp)) {
                                    Text(
                                        text = if (totalFisik > 1000) "${totalFisik / 1000}k" else "$totalFisik",
                                        fontSize = 17.sp,
                                        fontWeight = FontWeight.Bold,
                                        color = textPrimary,
                                        maxLines = 1
                                    )
                                    Text("Pcs Tersedia", fontSize = 10.sp, color = textSecondary, maxLines = 1)
                                }
                                LinearProgressIndicator(
                                    progress = { 0.82f },
                                    modifier = Modifier
                                        .fillMaxWidth()
                                        .height(4.dp)
                                        .clip(RoundedCornerShape(2.dp)),
                                    color = ApexRed,
                                    trackColor = subCardBg,
                                )
                            }
                        }

                        // Card 2: MENIPIS (WARNING)
                        Card(
                            modifier = Modifier
                                .weight(1f)
                                .fillMaxHeight(),
                            shape = RoundedCornerShape(12.dp),
                            colors = CardDefaults.cardColors(
                                containerColor = if (menipisCount > 0) ApexRedContainer.copy(alpha = 0.35f) else cardBg
                            ),
                            border = androidx.compose.foundation.BorderStroke(
                                1.dp,
                                if (menipisCount > 0) ApexRed.copy(alpha = pulseAlpha) else borderCol
                            )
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
                                    Text("MENIPIS", fontSize = 9.sp, fontWeight = FontWeight.Bold, color = ApexRedDark)
                                    Icon(Icons.Default.PriorityHigh, contentDescription = null, tint = ApexRed, modifier = Modifier.size(14.dp))
                                }
                                Column(modifier = Modifier.padding(vertical = 6.dp)) {
                                    Text(
                                        text = "$menipisCount SKU",
                                        fontSize = 17.sp,
                                        fontWeight = FontWeight.Bold,
                                        color = ApexRed,
                                        maxLines = 1
                                    )
                                    Text("Perlu Restock", fontSize = 10.sp, color = textSecondary, maxLines = 1)
                                }
                                LinearProgressIndicator(
                                    progress = { (menipisCount.toFloat() / (products.size.coerceAtLeast(1))).coerceIn(0f, 1f) },
                                    modifier = Modifier
                                        .fillMaxWidth()
                                        .height(4.dp)
                                        .clip(RoundedCornerShape(2.dp)),
                                    color = ApexRed,
                                    trackColor = subCardBg,
                                )
                            }
                        }

                        // Card 3: KOMPOSISI
                        Card(
                            modifier = Modifier
                                .weight(1f)
                                .fillMaxHeight(),
                            shape = RoundedCornerShape(12.dp),
                            colors = CardDefaults.cardColors(containerColor = cardBg),
                            border = androidx.compose.foundation.BorderStroke(1.dp, borderCol)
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
                                    Text("KOMPOSISI", fontSize = 9.sp, fontWeight = FontWeight.Bold, color = textTertiary)
                                    Icon(Icons.Default.SyncAlt, contentDescription = null, tint = StitchTertiary, modifier = Modifier.size(14.dp))
                                }
                                Column(modifier = Modifier.padding(vertical = 6.dp)) {
                                    Text(
                                        text = "$bodyCount : $tutupCount",
                                        fontSize = 17.sp,
                                        fontWeight = FontWeight.Bold,
                                        color = StitchTertiary,
                                        maxLines = 1
                                    )
                                    Text("Cup vs Tutup", fontSize = 10.sp, color = textSecondary, maxLines = 1)
                                }
                                Row(modifier = Modifier.fillMaxWidth().height(4.dp).clip(RoundedCornerShape(2.dp))) {
                                    val totalPair = (bodyCount + tutupCount).coerceAtLeast(1).toFloat()
                                    val bodyWeight = (bodyCount / totalPair).coerceAtLeast(0.01f)
                                    val tutupWeight = (tutupCount / totalPair).coerceAtLeast(0.01f)
                                    Box(modifier = Modifier.weight(bodyWeight).fillMaxHeight().background(ApexRed))
                                    Box(modifier = Modifier.weight(tutupWeight).fillMaxHeight().background(StitchTertiary))
                                }
                            }
                        }
                    }

                    Spacer(modifier = Modifier.height(14.dp))

                    // 3. SEARCH & FILTER TOOLBAR
                    OutlinedTextField(
                        value = searchQuery,
                        onValueChange = { viewModel.setSearchQuery(it) },
                        placeholder = { Text("Cari kode SKU, nama kemasan, merk...", fontSize = 12.sp, color = textTertiary) },
                        leadingIcon = { Icon(Icons.Default.Search, contentDescription = null, tint = textSecondary, modifier = Modifier.size(20.dp)) },
                        trailingIcon = {
                            Row(verticalAlignment = Alignment.CenterVertically) {
                                if (searchQuery.isNotEmpty()) {
                                    IconButton(onClick = { viewModel.setSearchQuery("") }) {
                                        Icon(Icons.Default.Close, contentDescription = "Clear", tint = textSecondary, modifier = Modifier.size(18.dp))
                                    }
                                }
                                IconButton(
                                    onClick = {
                                        com.gudangku.admin.utils.QrScannerHelper.scanBarcode(
                                            context = context,
                                            onScanned = { scannedCode ->
                                                val match = products.firstOrNull {
                                                    it.kodeBarang.equals(scannedCode, ignoreCase = true) ||
                                                    it.namaBarang.contains(scannedCode, ignoreCase = true)
                                                }
                                                if (match != null) {
                                                    Toast.makeText(context, "Produk Ditemukan: ${match.namaBarang}", Toast.LENGTH_SHORT).show()
                                                    navController.navigate(Screen.ProductDetail.createRoute(match.kodeBarang))
                                                } else {
                                                    viewModel.setSearchQuery(scannedCode)
                                                    Toast.makeText(context, "Kode '$scannedCode' difilter ke daftar", Toast.LENGTH_SHORT).show()
                                                }
                                            }
                                        )
                                    }
                                ) {
                                    Icon(
                                        imageVector = Icons.Default.QrCodeScanner,
                                        contentDescription = "Scan QR / Barcode Produk",
                                        tint = ApexRed,
                                        modifier = Modifier.size(22.dp)
                                    )
                                }
                            }
                        },
                        modifier = Modifier.fillMaxWidth(),
                        shape = RoundedCornerShape(12.dp),
                        colors = OutlinedTextFieldDefaults.colors(
                            focusedContainerColor = cardBg,
                            unfocusedContainerColor = cardBg,
                            focusedBorderColor = ApexRed,
                            unfocusedBorderColor = borderCol,
                            focusedTextColor = textPrimary,
                            unfocusedTextColor = textPrimary
                        ),
                        singleLine = true
                    )

                    Spacer(modifier = Modifier.height(10.dp))

                    // Filter Kategori Dropdown Fleksibel (Simetris 40.dp Height)
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.spacedBy(8.dp),
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        var expandedCatDropdown by remember { mutableStateOf(false) }
                        val activeLabel = when {
                            selectedCategory == "ALL" -> "Semua Kategori (${products.size})"
                            selectedCategory == "BODY" -> "Body Wadah ($bodyCount)"
                            selectedCategory == "TUTUP" -> "Tutup Lid ($tutupCount)"
                            selectedCategory == CATEGORY_ARSIP -> "Barang Diarsip (${products.size})"
                            else -> "$selectedCategory (${products.count { it.kategori.equals(selectedCategory, ignoreCase = true) }})"
                        }

                        Box(modifier = Modifier.weight(1f)) {
                            Surface(
                                shape = RoundedCornerShape(10.dp),
                                color = cardBg,
                                border = androidx.compose.foundation.BorderStroke(1.dp, borderCol),
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .height(40.dp)
                                    .clickable { expandedCatDropdown = true }
                            ) {
                                Row(
                                    modifier = Modifier
                                        .fillMaxSize()
                                        .padding(horizontal = 12.dp),
                                    horizontalArrangement = Arrangement.SpaceBetween,
                                    verticalAlignment = Alignment.CenterVertically
                                ) {
                                    Row(verticalAlignment = Alignment.CenterVertically) {
                                        Icon(
                                            Icons.Default.FilterList,
                                            contentDescription = null,
                                            tint = ApexRed,
                                            modifier = Modifier.size(16.dp)
                                        )
                                        Spacer(modifier = Modifier.width(8.dp))
                                        Text(
                                            text = activeLabel,
                                            fontSize = 12.sp,
                                            fontWeight = FontWeight.SemiBold,
                                            color = textPrimary
                                        )
                                    }
                                    Icon(
                                        Icons.Default.ArrowDropDown,
                                        contentDescription = null,
                                        tint = textSecondary,
                                        modifier = Modifier.size(20.dp)
                                    )
                                }
                            }

                            DropdownMenu(
                                expanded = expandedCatDropdown,
                                onDismissRequest = { expandedCatDropdown = false },
                                modifier = Modifier.background(cardBg)
                            ) {
                                DropdownMenuItem(
                                    text = {
                                        Text(
                                            "Semua Kategori (${products.size})",
                                            fontWeight = if (selectedCategory == "ALL") FontWeight.Bold else FontWeight.Normal,
                                            color = if (selectedCategory == "ALL") ApexRed else textPrimary
                                        )
                                    },
                                    onClick = {
                                        viewModel.setCategory("ALL")
                                        expandedCatDropdown = false
                                    }
                                )
                                HorizontalDivider(color = borderCol)

                                val allCats = (listOf("Body Wadah", "Tutup Lid", com.gudangku.admin.data.repository.KATEGORI_BAHAN) + kategoriOptions).distinct()
                                allCats.forEach { catName ->
                                    val isSel = selectedCategory == catName ||
                                            (selectedCategory == "BODY" && catName == "Body Wadah") ||
                                            (selectedCategory == "TUTUP" && catName == "Tutup Lid")
                                    DropdownMenuItem(
                                        text = {
                                            Text(
                                                catName,
                                                fontWeight = if (isSel) FontWeight.Bold else FontWeight.Normal,
                                                color = if (isSel) ApexRed else textPrimary
                                            )
                                        },
                                        onClick = {
                                            val catKey = if (catName.contains("Body", ignoreCase = true)) "BODY" else if (catName.contains("Tutup", ignoreCase = true)) "TUTUP" else catName
                                            viewModel.setCategory(catKey)
                                            expandedCatDropdown = false
                                        }
                                    )
                                }

                                DropdownMenuItem(
                                    text = {
                                        Text(
                                            "Barang Diarsip",
                                            fontWeight = if (selectedCategory == CATEGORY_ARSIP) FontWeight.Bold else FontWeight.Normal,
                                            color = if (selectedCategory == CATEGORY_ARSIP) ApexRed else textSecondary
                                        )
                                    },
                                    onClick = {
                                        viewModel.setCategory(CATEGORY_ARSIP)
                                        expandedCatDropdown = false
                                    }
                                )
                                HorizontalDivider(color = borderCol)
                                DropdownMenuItem(
                                    text = {
                                        Row(verticalAlignment = Alignment.CenterVertically) {
                                            Icon(Icons.Default.Add, contentDescription = null, tint = ApexRed, modifier = Modifier.size(16.dp))
                                            Spacer(modifier = Modifier.width(6.dp))
                                            Text("+ Tambah Kategori Baru", color = ApexRed, fontWeight = FontWeight.Bold, fontSize = 12.sp)
                                        }
                                    },
                                    onClick = {
                                        expandedCatDropdown = false
                                        showAddCategoryDialog = true
                                    }
                                )
                            }
                        }

                        // Tombol Cepat Tambah Kategori Baru (Identical 40.dp height & border)
                        Surface(
                            onClick = { showAddCategoryDialog = true },
                            shape = RoundedCornerShape(10.dp),
                            color = ApexRedContainer,
                            border = androidx.compose.foundation.BorderStroke(1.dp, ApexRed.copy(alpha = 0.25f)),
                            modifier = Modifier.size(40.dp)
                        ) {
                            Box(contentAlignment = Alignment.Center) {
                                Icon(Icons.Default.Add, contentDescription = "Tambah Kategori", tint = ApexRedDark, modifier = Modifier.size(18.dp))
                            }
                        }
                    }

                    Spacer(modifier = Modifier.height(8.dp))

                    // Chip Filter Cepat: Semua vs Peringatan Stok Kritis
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.spacedBy(8.dp)
                    ) {
                        Surface(
                            shape = RoundedCornerShape(20.dp),
                            color = if (!filterOnlyCriticalStock) ApexRed else cardBg,
                            border = androidx.compose.foundation.BorderStroke(1.dp, if (!filterOnlyCriticalStock) ApexRed else borderCol),
                            modifier = Modifier.clickable { filterOnlyCriticalStock = false }
                        ) {
                            Text(
                                text = "Semua SKU (${products.size})",
                                fontSize = 11.sp,
                                fontWeight = if (!filterOnlyCriticalStock) FontWeight.Bold else FontWeight.Medium,
                                color = if (!filterOnlyCriticalStock) Color.White else textPrimary,
                                modifier = Modifier.padding(horizontal = 12.dp, vertical = 5.dp)
                            )
                        }

                        Surface(
                            shape = RoundedCornerShape(20.dp),
                            color = if (filterOnlyCriticalStock) ApexRed else if (menipisCount > 0) ApexRedContainer else cardBg,
                            border = androidx.compose.foundation.BorderStroke(1.dp, if (filterOnlyCriticalStock) ApexRed else if (menipisCount > 0) ApexRed.copy(alpha = 0.4f) else borderCol),
                            modifier = Modifier.clickable { filterOnlyCriticalStock = !filterOnlyCriticalStock }
                        ) {
                            Row(
                                modifier = Modifier.padding(horizontal = 12.dp, vertical = 5.dp),
                                verticalAlignment = Alignment.CenterVertically
                            ) {
                                Text(
                                    text = "⚠️ Stok Kritis ($menipisCount)",
                                    fontSize = 11.sp,
                                    fontWeight = if (filterOnlyCriticalStock || menipisCount > 0) FontWeight.Bold else FontWeight.Medium,
                                    color = if (filterOnlyCriticalStock) Color.White else if (menipisCount > 0) ApexRedDark else textSecondary
                                )
                            }
                        }
                    }
                }
            }

            // 4. ITEM CATALOG LIST
            if (displayProducts.isEmpty()) {
                item {
                    Box(
                        modifier = Modifier
                            .fillMaxWidth()
                            .padding(top = 40.dp),
                        contentAlignment = Alignment.Center
                    ) {
                        Column(horizontalAlignment = Alignment.CenterHorizontally) {
                            Icon(Icons.Default.Inventory2, contentDescription = null, tint = textTertiary, modifier = Modifier.size(56.dp))
                            Spacer(modifier = Modifier.height(12.dp))
                            Text(
                                text = if (filterOnlyCriticalStock) "Tidak ada stok dalam batas kritis" else "Tidak ada kemasan yang cocok",
                                color = textSecondary,
                                fontWeight = FontWeight.Medium,
                                fontSize = 14.sp
                            )
                            Spacer(modifier = Modifier.height(4.dp))
                            Text(
                                text = if (filterOnlyCriticalStock) "Semua stok produk saat ini dalam level aman (> 1.000 pcs)" else "Coba cari kata kunci lain atau tambahkan produk baru",
                                color = textTertiary,
                                fontSize = 11.sp
                            )
                        }
                    }
                }
            } else {
                items(displayProducts, key = { it.kodeBarang }) { item ->
                    StitchProductCard(
                        product = item,
                        isDark = isDark,
                        cardBg = cardBg,
                        subCardBg = subCardBg,
                        borderCol = borderCol,
                        textPrimary = textPrimary,
                        textSecondary = textSecondary,
                        textTertiary = textTertiary,
                        onClick = {
                            navController.navigate(Screen.ProductDetail.createRoute(item.kodeBarang))
                        },
                        onUpdatePrice = {
                            selectedProductForPriceUpdate = item
                        },
                        onDuplicateProduct = {
                            productToDuplicate = item
                        },
                        onDeleteProduct = {
                            productToDelete = item
                        }
                    )
                }
            }

            // 5. PACKAGING RATIO BANNER
            item {
                Card(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(horizontal = 16.dp, vertical = 12.dp),
                    shape = RoundedCornerShape(12.dp),
                    colors = CardDefaults.cardColors(containerColor = subCardBg),
                    border = androidx.compose.foundation.BorderStroke(1.dp, borderCol)
                ) {
                    Row(
                        modifier = Modifier.padding(12.dp),
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Box(
                            modifier = Modifier
                                .size(36.dp)
                                .clip(CircleShape)
                                .background(StitchTertiary.copy(alpha = 0.15f)),
                            contentAlignment = Alignment.Center
                        ) {
                            Icon(Icons.Default.CheckCircle, contentDescription = null, tint = StitchTertiary, modifier = Modifier.size(20.dp))
                        }
                        Spacer(modifier = Modifier.width(10.dp))
                        Column(modifier = Modifier.weight(1f)) {
                            Text("Packaging Pairing Set", fontSize = 12.sp, fontWeight = FontWeight.Bold, color = textPrimary)
                            Text("Kompatibilitas Body Cup dan Tutup Presisi 94.2% Optimal.", fontSize = 10.sp, color = textSecondary)
                        }
                    }
                }
            }
        }
    }
        }

        if (showAddDialog) {
            ProductFormDialog(
                productToEdit = null,
                materialOptions = materialOptions,
                warnaOptions = warnaOptions,
                bottomTypeOptions = bottomTypeOptions,
                merkOptions = merkOptions,
                ukuranOptions = ukuranOptions,
                modelOptions = modelOptions,
                kategoriOptions = kategoriOptions,
                onSaveLookup = { kat, nama, onDone -> viewModel.saveLookup(kat, nama, onDone) },
                onGenerateNextModel = { mat, uk, kat -> viewModel.generateNextModelNumber(mat, uk, kat) },
                onDismiss = { showAddDialog = false },
                onSave = { newProd, isNew ->
                    viewModel.saveProduct(newProd, isNew) {
                        showAddDialog = false
                    }
                }
            )
        }

        // Dialog Duplikat / Salin SKU Barang
        if (productToDuplicate != null) {
            ProductFormDialog(
                productToEdit = productToDuplicate,
                isDuplicate = true,
                materialOptions = materialOptions,
                warnaOptions = warnaOptions,
                bottomTypeOptions = bottomTypeOptions,
                merkOptions = merkOptions,
                ukuranOptions = ukuranOptions,
                modelOptions = modelOptions,
                kategoriOptions = kategoriOptions,
                onSaveLookup = { kat, nama, onDone -> viewModel.saveLookup(kat, nama, onDone) },
                onGenerateNextModel = { mat, uk, kat -> viewModel.generateNextModelNumber(mat, uk, kat) },
                onDismiss = { productToDuplicate = null },
                onSave = { newProd, isNew ->
                    viewModel.saveProduct(newProd, isNew = true) {
                        productToDuplicate = null
                    }
                }
            )
        }

        if (showPeriodDialog) {
            PeriodFilterDialog(
                onDismiss = { showPeriodDialog = false },
                onConfirm = { startMillis, endMillis, label, basisHarga ->
                    showPeriodDialog = false
                    val filtered = allMovements.filter { m ->
                        (startMillis == null || m.timestamp >= startMillis) &&
                                (endMillis == null || m.timestamp <= endMillis)
                    }
                    try {
                        val file = com.gudangku.admin.utils.ExcelService.exportBarangKeluar(
                            context = context,
                            movements = filtered,
                            products = products,
                            periodeLabel = label,
                            basisHarga = basisHarga
                        )
                        shareExcel(file, "Bagikan Data Barang Keluar Excel")
                    } catch (e: Exception) {
                        android.widget.Toast.makeText(context, "Gagal export: ${e.message}", android.widget.Toast.LENGTH_SHORT).show()
                    }
                }
            )
        }

        if (showExportStockDialog) {
            ExportBasisHargaDialog(
                title = "Export Master Data Stok",
                onDismiss = { showExportStockDialog = false },
                onConfirm = { basis ->
                    showExportStockDialog = false
                    try {
                        val file = com.gudangku.admin.utils.ExcelService.exportMasterDataBarang(
                            context = context,
                            products = products,
                            basisHarga = basis
                        )
                        shareExcel(file, "Bagikan Master Data Stok Excel")
                    } catch (e: Exception) {
                        android.widget.Toast.makeText(context, "Gagal export: ${e.message}", android.widget.Toast.LENGTH_SHORT).show()
                    }
                }
            )
        }

        if (showSesiOpname) {
            SesiOpnameDialog(
                products = products,
                onDismiss = { showSesiOpname = false },
                onTerapkan = { hitungan, selesai ->
                    viewModel.terapkanSesiOpname(hitungan, onSuccess = { n ->
                        selesai()
                        android.widget.Toast.makeText(context, "Opname diterapkan: $n barang disesuaikan", android.widget.Toast.LENGTH_SHORT).show()
                    }, onError = { err ->
                        android.widget.Toast.makeText(context, "Gagal opname: $err", android.widget.Toast.LENGTH_LONG).show()
                    })
                }
            )
        }

        if (showOpnameDialog) {
            StockOpnameDialog(
                products = products,
                onDismiss = { showOpnameDialog = false },
                onSave = { kode, realQty, note ->
                    viewModel.performStockOpname(
                        kodeBarang = kode,
                        stokFisik = realQty,
                        catatan = note,
                        onSuccess = {
                            showOpnameDialog = false
                            android.widget.Toast.makeText(context, "Stock Opname berhasil disimpan!", android.widget.Toast.LENGTH_SHORT).show()
                        },
                        onError = { err ->
                            android.widget.Toast.makeText(context, "Gagal opname: $err", android.widget.Toast.LENGTH_SHORT).show()
                        }
                    )
                }
            )
        }

        if (showReturDialog) {
            ReturBarangDialog(
                products = products,
                invoices = allInvoices,
                onDismiss = { showReturDialog = false },
                onSave = { kode, qty, tgl, alasan, invId, st, kurangiTagihan, bisaDijual ->
                    viewModel.saveReturBarang(
                        kodeBarang = kode,
                        qty = qty,
                        tanggal = tgl,
                        alasan = alasan,
                        invoiceIdAsal = invId,
                        status = st,
                        kurangiTagihan = kurangiTagihan,
                        bisaDijual = bisaDijual,
                        onSuccess = {
                            showReturDialog = false
                            android.widget.Toast.makeText(context, "Retur barang berhasil disimpan!", android.widget.Toast.LENGTH_SHORT).show()
                        },
                        onError = { err ->
                            android.widget.Toast.makeText(context, "Gagal simpan retur: $err", android.widget.Toast.LENGTH_SHORT).show()
                        }
                    )
                }
            )
        }

        if (showAddCategoryDialog) {
            AddNewLookupDialog(
                kategori = "Kategori Baru",
                labelHint = "Contoh: Body Wadah, Tutup Lid, Sedotan...",
                onDismiss = { showAddCategoryDialog = false },
                onSave = { nama ->
                    viewModel.saveLookup("KATEGORI", nama) {
                        showAddCategoryDialog = false
                    }
                },
                textPrimary = textPrimary,
                subCardBg = subCardBg
            )
        }

        if (productToDelete != null) {
            AlertDialog(
                onDismissRequest = { productToDelete = null },
                title = { Text(if (productToDelete!!.isArchived) "Pulihkan Barang?" else "Hapus Barang?", color = textPrimary, fontWeight = FontWeight.Bold) },
                text = {
                    Text(
                        if (productToDelete!!.isArchived) "${productToDelete!!.namaBarang} (${productToDelete!!.kodeBarang}) akan muncul lagi di daftar barang dan pemilih pesanan."
                        else "${productToDelete!!.namaBarang} (${productToDelete!!.kodeBarang}) akan dihapus. Kalau barang ini sudah punya riwayat stok atau pesanan, barang diarsip saja supaya riwayatnya tetap utuh.",
                        color = textSecondary
                    )
                },
                confirmButton = {
                    Button(
                        onClick = {
                            val target = productToDelete!!
                            productToDelete = null
                            if (target.isArchived) viewModel.restoreProduct(target) else viewModel.deleteProduct(target) {}
                        },
                        colors = ButtonDefaults.buttonColors(containerColor = ApexRed)
                    ) {
                        Text(if (productToDelete?.isArchived == true) "Pulihkan" else "Hapus", color = Color.White)
                    }
                },
                dismissButton = {
                    TextButton(onClick = { productToDelete = null }) {
                        Text("Batal")
                    }
                }
            )
        }

        if (selectedProductForPriceUpdate != null) {
            QuickPriceUpdateDialog(
                product = selectedProductForPriceUpdate!!,
                viewModel = viewModel,
                cardBg = cardBg,
                subCardBg = subCardBg,
                borderCol = borderCol,
                textPrimary = textPrimary,
                textSecondary = textSecondary,
                onDismiss = { selectedProductForPriceUpdate = null },
                onSuccess = { selectedProductForPriceUpdate = null }
            )
        }

        val priceUpdateResult by viewModel.priceUpdateParseResult.collectAsState()
        if (showPriceUpdatePreviewDialog && priceUpdateResult != null) {
            ExcelPriceUpdatePreviewDialog(
                parseResult = priceUpdateResult!!,
                viewModel = viewModel,
                cardBg = cardBg,
                subCardBg = subCardBg,
                borderCol = borderCol,
                textPrimary = textPrimary,
                textSecondary = textSecondary,
                textTertiary = textTertiary,
                onDismiss = {
                    showPriceUpdatePreviewDialog = false
                    viewModel.clearPriceUpdateResult()
                },
                onApplied = { count ->
                    showPriceUpdatePreviewDialog = false
                    viewModel.clearPriceUpdateResult()
                }
            )
        }

        if (showImportMasterPreviewDialog && importMasterResult != null) {
            val result = importMasterResult!!
            AlertDialog(
                onDismissRequest = {
                    if (!isImportingMaster) {
                        showImportMasterPreviewDialog = false
                        importMasterResult = null
                    }
                },
                title = {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Icon(Icons.Default.CloudUpload, contentDescription = null, tint = StitchTertiary)
                        Spacer(modifier = Modifier.width(8.dp))
                        Text("Preview Import Master Barang", style = MaterialTheme.typography.titleMedium.copy(fontWeight = FontWeight.Bold))
                    }
                },
                text = {
                    Column(
                        modifier = Modifier
                            .fillMaxWidth()
                            .verticalScroll(rememberScrollState()),
                        verticalArrangement = Arrangement.spacedBy(10.dp)
                    ) {
                        Card(
                            modifier = Modifier.fillMaxWidth(),
                            colors = CardDefaults.cardColors(containerColor = subCardBg),
                            border = CardDefaults.outlinedCardBorder().copy(brush = androidx.compose.ui.graphics.SolidColor(borderCol))
                        ) {
                            Column(modifier = Modifier.padding(12.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                                Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
                                    Text("Total Terbaca:", fontSize = 12.sp, color = textSecondary)
                                    Text("${result.totalProcessed} Baris", fontWeight = FontWeight.Bold, fontSize = 12.sp, color = textPrimary)
                                }
                                Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
                                    Text("Barang Baru (Insert):", fontSize = 12.sp, color = StitchTertiary)
                                    Text("${result.newProducts.size} SKU", fontWeight = FontWeight.Bold, fontSize = 12.sp, color = StitchTertiary)
                                }
                                Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
                                    Text("Sudah Ada (Update):", fontSize = 12.sp, color = StitchPrimary)
                                    Text("${result.updatedProducts.size} SKU", fontWeight = FontWeight.Bold, fontSize = 12.sp, color = StitchPrimary)
                                }
                            }
                        }

                        if (result.errors.isNotEmpty()) {
                            Text("Catatan / Peringatan:", fontWeight = FontWeight.Bold, color = AccentRed, fontSize = 12.sp)
                            result.errors.take(3).forEach { err ->
                                Text("• $err", fontSize = 11.sp, color = AccentRed)
                            }
                        }

                        Text("Contoh data yang akan disimpan:", fontWeight = FontWeight.Bold, fontSize = 12.sp, color = textPrimary)
                        val previewList = (result.newProducts + result.updatedProducts).take(4)
                        previewList.forEach { p ->
                            Column(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .clip(RoundedCornerShape(8.dp))
                                    .background(subCardBg)
                                    .padding(8.dp)
                            ) {
                                Text(p.namaBarang, fontWeight = FontWeight.SemiBold, fontSize = 12.sp, color = textPrimary, maxLines = 1)
                                Text("SKU: ${p.kodeBarang} • Stok: ${p.stockQty} • Jual: Rp ${p.hargaJual.toInt()}", fontSize = 11.sp, color = textSecondary)
                            }
                        }
                        if (result.totalProcessed > 4) {
                            Text("+ ${result.totalProcessed - 4} barang lainnya...", fontSize = 11.sp, color = textSecondary, fontStyle = androidx.compose.ui.text.font.FontStyle.Italic)
                        }
                    }
                },
                confirmButton = {
                    Button(
                        onClick = {
                            isImportingMaster = true
                            viewModel.importMasterProductsBatch(
                                newProducts = result.newProducts,
                                updatedProducts = result.updatedProducts,
                                onDone = { ins, upd ->
                                    isImportingMaster = false
                                    showImportMasterPreviewDialog = false
                                    importMasterResult = null
                                    Toast.makeText(context, "Berhasil import!\n$ins barang baru ditambahkan, $upd barang diperbarui.", Toast.LENGTH_LONG).show()
                                }
                            )
                        },
                        enabled = !isImportingMaster && result.totalProcessed > 0,
                        colors = ButtonDefaults.buttonColors(containerColor = StitchTertiary),
                        shape = RoundedCornerShape(8.dp)
                    ) {
                        if (isImportingMaster) {
                            CircularProgressIndicator(modifier = Modifier.size(16.dp), color = Color.White, strokeWidth = 2.dp)
                            Spacer(modifier = Modifier.width(6.dp))
                            Text("Menyimpan...", fontSize = 13.sp)
                        } else {
                            Text("Simpan ke Database", fontWeight = FontWeight.Bold, fontSize = 13.sp)
                        }
                    }
                },
                dismissButton = {
                    if (!isImportingMaster) {
                        TextButton(onClick = {
                            showImportMasterPreviewDialog = false
                            importMasterResult = null
                        }) {
                            Text("Batal")
                        }
                    }
                }
            )
        }
    }
}

private data class PeriodPreset(
    val key: String,
    val label: String,
    val subtitle: String,
    val icon: androidx.compose.ui.graphics.vector.ImageVector
)

@Composable
fun PeriodFilterDialog(
    onDismiss: () -> Unit,
    onConfirm: (startMillis: Long?, endMillis: Long?, label: String, basisHarga: String) -> Unit
) {
    val isDark = MaterialTheme.colorScheme.background.red < 0.5f
    val cardBg = if (isDark) CardDark else Color.White
    val subCardBg = if (isDark) CardDarkElevated else SurfaceContainerLow
    val borderCol = if (isDark) BorderDark else BorderLight
    val textPrimary = MaterialTheme.colorScheme.onBackground
    val textSecondary = if (isDark) TextSecondary else TextSecondaryLight
    val textTertiary = if (isDark) TextTertiary else TextTertiaryLight

    var selectedPreset by remember { mutableStateOf("SEMUA") }
    var basisHarga by remember { mutableStateOf("BELI") }
    var customStart by remember { mutableStateOf<Long?>(null) }
    var customEnd by remember { mutableStateOf<Long?>(null) }
    // "start" atau "end" saat date picker M3 sedang terbuka, null kalau tertutup
    var datePickerTarget by remember { mutableStateOf<String?>(null) }

    val dateFormatter = remember { java.text.SimpleDateFormat("dd/MM/yyyy", java.util.Locale("id", "ID")) }

    val presets = remember {
        listOf(
            PeriodPreset("SEMUA", "Semua Periode", "Seluruh riwayat penjualan", Icons.Default.AllInclusive),
            PeriodPreset("HARI_INI", "Hari Ini", "Transaksi hari ini saja", Icons.Default.Today),
            PeriodPreset("7_HARI", "7 Hari Terakhir", "Rolling seminggu ke belakang", Icons.Default.DateRange),
            PeriodPreset("BULAN_INI", "Bulan Ini", "Dari tanggal 1 s.d. sekarang", Icons.Default.CalendarViewMonth),
            PeriodPreset("CUSTOM", "Custom Tanggal", "Pilih rentang tanggal sendiri", Icons.Default.EditCalendar)
        )
    }

    val isCustomReady = selectedPreset != "CUSTOM" || (customStart != null && customEnd != null)

    Dialog(onDismissRequest = onDismiss) {
        Card(
            modifier = Modifier
                .fillMaxWidth()
                .padding(8.dp),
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
                            .size(38.dp)
                            .clip(RoundedCornerShape(10.dp))
                            .background(ApexRedContainer),
                        contentAlignment = Alignment.Center
                    ) {
                        Icon(Icons.Default.FilterAlt, contentDescription = null, tint = ApexRedDark, modifier = Modifier.size(20.dp))
                    }
                    Spacer(modifier = Modifier.width(10.dp))
                    Column {
                        Text(
                            "Filter Periode Export",
                            style = MaterialTheme.typography.titleMedium.copy(fontWeight = FontWeight.Bold, color = textPrimary)
                        )
                        Text(
                            "Barang Keluar / Terjual",
                            fontSize = 11.sp,
                            color = textSecondary
                        )
                    }
                }

                HorizontalDivider(color = borderCol, thickness = 0.8.dp)

                // Basis Harga Toggle
                Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    Text(
                        "BASIS HARGA LAPORAN",
                        fontSize = 10.sp,
                        fontWeight = FontWeight.Bold,
                        color = textTertiary
                    )
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.spacedBy(8.dp)
                    ) {
                        listOf(
                            "BELI" to "Harga Awal (Beli)",
                            "JUAL" to "Harga Jual"
                        ).forEach { (key, title) ->
                            val isSelected = basisHarga == key
                            Row(
                                modifier = Modifier
                                    .weight(1f)
                                    .clip(RoundedCornerShape(8.dp))
                                    .background(if (isSelected) ApexRedContainer.copy(alpha = 0.35f) else subCardBg)
                                    .border(
                                        1.dp,
                                        if (isSelected) ApexRed else borderCol,
                                        RoundedCornerShape(8.dp)
                                    )
                                    .clickable { basisHarga = key }
                                    .padding(horizontal = 8.dp, vertical = 8.dp),
                                verticalAlignment = Alignment.CenterVertically
                            ) {
                                RadioButton(
                                    selected = isSelected,
                                    onClick = { basisHarga = key },
                                    colors = RadioButtonDefaults.colors(
                                        selectedColor = ApexRed,
                                        unselectedColor = textTertiary
                                    ),
                                    modifier = Modifier.size(20.dp)
                                )
                                Spacer(modifier = Modifier.width(6.dp))
                                Text(
                                    text = title,
                                    fontSize = 11.sp,
                                    fontWeight = if (isSelected) FontWeight.Bold else FontWeight.Normal,
                                    color = if (isSelected) ApexRedDark else textPrimary
                                )
                            }
                        }
                    }
                }

                // Preset list
                Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    presets.forEach { preset ->
                        val isSelected = selectedPreset == preset.key
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .clip(RoundedCornerShape(12.dp))
                                .background(if (isSelected) ApexRedContainer.copy(alpha = 0.35f) else subCardBg)
                                .border(
                                    width = 1.dp,
                                    color = if (isSelected) ApexRed else borderCol,
                                    shape = RoundedCornerShape(12.dp)
                                )
                                .clickable { selectedPreset = preset.key }
                                .padding(horizontal = 12.dp, vertical = 10.dp),
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Box(
                                modifier = Modifier
                                    .size(32.dp)
                                    .clip(RoundedCornerShape(8.dp))
                                    .background(if (isSelected) ApexRed else cardBg),
                                contentAlignment = Alignment.Center
                            ) {
                                Icon(
                                    preset.icon,
                                    contentDescription = null,
                                    tint = if (isSelected) Color.White else textSecondary,
                                    modifier = Modifier.size(16.dp)
                                )
                            }
                            Spacer(modifier = Modifier.width(10.dp))
                            Column(modifier = Modifier.weight(1f)) {
                                Text(
                                    preset.label,
                                    fontSize = 13.sp,
                                    fontWeight = FontWeight.Bold,
                                    color = if (isSelected) ApexRedDark else textPrimary
                                )
                                Text(
                                    preset.subtitle,
                                    fontSize = 10.sp,
                                    color = textTertiary
                                )
                            }
                            if (isSelected) {
                                Icon(Icons.Default.CheckCircle, contentDescription = null, tint = ApexRed, modifier = Modifier.size(18.dp))
                            }
                        }
                    }
                }

                // Custom date pickers
                if (selectedPreset == "CUSTOM") {
                    Column(
                        modifier = Modifier
                            .fillMaxWidth()
                            .clip(RoundedCornerShape(12.dp))
                            .background(subCardBg)
                            .padding(12.dp),
                        verticalArrangement = Arrangement.spacedBy(8.dp)
                    ) {
                        Text(
                            "RENTANG TANGGAL",
                            fontSize = 10.sp,
                            fontWeight = FontWeight.Bold,
                            color = textTertiary
                        )
                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            horizontalArrangement = Arrangement.spacedBy(8.dp)
                        ) {
                            OutlinedButton(
                                onClick = { datePickerTarget = "start" },
                                modifier = Modifier.weight(1f),
                                shape = RoundedCornerShape(10.dp),
                                colors = ButtonDefaults.outlinedButtonColors(
                                    containerColor = cardBg,
                                    contentColor = textPrimary
                                ),
                                border = androidx.compose.foundation.BorderStroke(
                                    1.dp,
                                    if (customStart != null) ApexRed else borderCol
                                )
                            ) {
                                Icon(Icons.Default.CalendarMonth, contentDescription = null, modifier = Modifier.size(15.dp), tint = if (customStart != null) ApexRed else textSecondary)
                                Spacer(modifier = Modifier.width(6.dp))
                                Text(
                                    customStart?.let { dateFormatter.format(java.util.Date(it)) } ?: "Dari",
                                    fontSize = 11.sp,
                                    fontWeight = FontWeight.Medium,
                                    color = textPrimary
                                )
                            }
                            OutlinedButton(
                                onClick = { datePickerTarget = "end" },
                                modifier = Modifier.weight(1f),
                                shape = RoundedCornerShape(10.dp),
                                colors = ButtonDefaults.outlinedButtonColors(
                                    containerColor = cardBg,
                                    contentColor = textPrimary
                                ),
                                border = androidx.compose.foundation.BorderStroke(
                                    1.dp,
                                    if (customEnd != null) ApexRed else borderCol
                                )
                            ) {
                                Icon(Icons.Default.CalendarMonth, contentDescription = null, modifier = Modifier.size(15.dp), tint = if (customEnd != null) ApexRed else textSecondary)
                                Spacer(modifier = Modifier.width(6.dp))
                                Text(
                                    customEnd?.let { dateFormatter.format(java.util.Date(it)) } ?: "Sampai",
                                    fontSize = 11.sp,
                                    fontWeight = FontWeight.Medium,
                                    color = textPrimary
                                )
                            }
                        }
                        if (!isCustomReady) {
                            Text(
                                "Pilih kedua tanggal untuk melanjutkan",
                                fontSize = 10.sp,
                                color = ApexRed
                            )
                        }
                    }
                }

                Spacer(modifier = Modifier.height(2.dp))

                // Action buttons
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.spacedBy(10.dp)
                ) {
                    OutlinedButton(
                        onClick = onDismiss,
                        modifier = Modifier.weight(1f),
                        shape = RoundedCornerShape(10.dp),
                        colors = ButtonDefaults.outlinedButtonColors(contentColor = textSecondary),
                        border = androidx.compose.foundation.BorderStroke(1.dp, borderCol)
                    ) {
                        Text("Batal", color = textSecondary, fontWeight = FontWeight.Medium)
                    }
                    Button(
                        onClick = {
                            val now = Calendar.getInstance()
                            when (selectedPreset) {
                                "SEMUA" -> onConfirm(null, null, "Semua Periode", basisHarga)
                                "HARI_INI" -> {
                                    val start = (now.clone() as Calendar).apply {
                                        set(Calendar.HOUR_OF_DAY, 0); set(Calendar.MINUTE, 0); set(Calendar.SECOND, 0)
                                    }.timeInMillis
                                    onConfirm(start, now.timeInMillis, "Hari Ini", basisHarga)
                                }
                                "7_HARI" -> {
                                    val start = (now.clone() as Calendar).apply { add(Calendar.DAY_OF_YEAR, -7) }.timeInMillis
                                    onConfirm(start, now.timeInMillis, "7 Hari Terakhir", basisHarga)
                                }
                                "BULAN_INI" -> {
                                    val start = (now.clone() as Calendar).apply {
                                        set(Calendar.DAY_OF_MONTH, 1); set(Calendar.HOUR_OF_DAY, 0); set(Calendar.MINUTE, 0); set(Calendar.SECOND, 0)
                                    }.timeInMillis
                                    onConfirm(start, now.timeInMillis, "Bulan Ini", basisHarga)
                                }
                                "CUSTOM" -> {
                                    if (customStart == null || customEnd == null) return@Button
                                    val endOfDay = (Calendar.getInstance().apply { timeInMillis = customEnd!! }).apply {
                                        set(Calendar.HOUR_OF_DAY, 23); set(Calendar.MINUTE, 59); set(Calendar.SECOND, 59)
                                    }.timeInMillis
                                    val label = "${dateFormatter.format(java.util.Date(customStart!!))} - ${dateFormatter.format(java.util.Date(endOfDay))}"
                                    onConfirm(customStart, endOfDay, label, basisHarga)
                                }
                            }
                        },
                        modifier = Modifier.weight(1f),
                        shape = RoundedCornerShape(10.dp),
                        enabled = isCustomReady,
                        colors = ButtonDefaults.buttonColors(
                            containerColor = ApexRed,
                            disabledContainerColor = ApexRed.copy(alpha = 0.4f)
                        )
                    ) {
                        Icon(Icons.Default.IosShare, contentDescription = null, modifier = Modifier.size(15.dp), tint = Color.White)
                        Spacer(modifier = Modifier.width(6.dp))
                        Text("Export", color = Color.White, fontWeight = FontWeight.Bold)
                    }
                }
            }
        }
    }

    // Date picker Material3 - muncul di atas dialog saat tombol Dari/Sampai ditekan
    if (datePickerTarget != null) {
        val target = datePickerTarget!!
        AppDatePickerDialog(
            initialMillis = if (target == "start") customStart else customEnd,
            onDismiss = { datePickerTarget = null },
            onConfirm = { millis ->
                if (target == "start") customStart = millis else customEnd = millis
                datePickerTarget = null
            }
        )
    }
}

@Composable
fun ExportBasisHargaDialog(
    title: String = "Export Master Data Stok",
    onDismiss: () -> Unit,
    onConfirm: (basisHarga: String) -> Unit
) {
    val isDark = MaterialTheme.colorScheme.background.red < 0.5f
    val cardBg = if (isDark) CardDark else Color.White
    val subCardBg = if (isDark) CardDarkElevated else SurfaceContainerLow
    val borderCol = if (isDark) BorderDark else BorderLight
    val textPrimary = MaterialTheme.colorScheme.onBackground
    val textSecondary = if (isDark) TextSecondary else TextSecondaryLight
    val textTertiary = if (isDark) TextTertiary else TextTertiaryLight

    var basisHarga by remember { mutableStateOf("BELI") }

    Dialog(onDismissRequest = onDismiss) {
        Card(
            modifier = Modifier
                .fillMaxWidth()
                .padding(8.dp),
            shape = RoundedCornerShape(16.dp),
            colors = CardDefaults.cardColors(containerColor = cardBg)
        ) {
            Column(
                modifier = Modifier.padding(20.dp),
                verticalArrangement = Arrangement.spacedBy(16.dp)
            ) {
                // Header
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Box(
                        modifier = Modifier
                            .size(38.dp)
                            .clip(RoundedCornerShape(10.dp))
                            .background(ApexRedContainer),
                        contentAlignment = Alignment.Center
                    ) {
                        Icon(Icons.Default.PriceChange, contentDescription = null, tint = ApexRedDark, modifier = Modifier.size(20.dp))
                    }
                    Spacer(modifier = Modifier.width(10.dp))
                    Column {
                        Text(
                            title,
                            style = MaterialTheme.typography.titleMedium.copy(fontWeight = FontWeight.Bold, color = textPrimary)
                        )
                        Text(
                            "Pilih basis harga untuk file Excel",
                            fontSize = 11.sp,
                            color = textSecondary
                        )
                    }
                }

                HorizontalDivider(color = borderCol, thickness = 0.8.dp)

                // Basis Harga Option
                Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    listOf(
                        Triple("BELI", "Harga Awal (Beli)", "Gunakan harga beli dari supplier (HPP / Nilai Aset Stok)"),
                        Triple("JUAL", "Harga Jual", "Gunakan harga jual ke customer (Potensi Omset Penjualan)")
                    ).forEach { (key, name, desc) ->
                        val isSelected = basisHarga == key
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .clip(RoundedCornerShape(12.dp))
                                .background(if (isSelected) ApexRedContainer.copy(alpha = 0.35f) else subCardBg)
                                .border(
                                    width = 1.dp,
                                    color = if (isSelected) ApexRed else borderCol,
                                    shape = RoundedCornerShape(12.dp)
                                )
                                .clickable { basisHarga = key }
                                .padding(horizontal = 12.dp, vertical = 10.dp),
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            RadioButton(
                                selected = isSelected,
                                onClick = { basisHarga = key },
                                colors = RadioButtonDefaults.colors(
                                    selectedColor = ApexRed,
                                    unselectedColor = textTertiary
                                ),
                                modifier = Modifier.size(20.dp)
                            )
                            Spacer(modifier = Modifier.width(10.dp))
                            Column(modifier = Modifier.weight(1f)) {
                                Text(
                                    name,
                                    fontSize = 13.sp,
                                    fontWeight = FontWeight.Bold,
                                    color = if (isSelected) ApexRedDark else textPrimary
                                )
                                Text(
                                    desc,
                                    fontSize = 10.sp,
                                    color = textTertiary
                                )
                            }
                        }
                    }
                }

                // Action buttons
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.spacedBy(10.dp)
                ) {
                    OutlinedButton(
                        onClick = onDismiss,
                        modifier = Modifier.weight(1f),
                        shape = RoundedCornerShape(10.dp),
                        colors = ButtonDefaults.outlinedButtonColors(contentColor = textSecondary),
                        border = androidx.compose.foundation.BorderStroke(1.dp, borderCol)
                    ) {
                        Text("Batal", color = textSecondary, fontWeight = FontWeight.Medium)
                    }
                    Button(
                        onClick = { onConfirm(basisHarga) },
                        modifier = Modifier.weight(1f),
                        shape = RoundedCornerShape(10.dp),
                        colors = ButtonDefaults.buttonColors(containerColor = ApexRed)
                    ) {
                        Icon(Icons.Default.IosShare, contentDescription = null, modifier = Modifier.size(15.dp), tint = Color.White)
                        Spacer(modifier = Modifier.width(6.dp))
                        Text("Export", color = Color.White, fontWeight = FontWeight.Bold)
                    }
                }
            }
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun AppDatePickerDialog(
    initialMillis: Long?,
    onDismiss: () -> Unit,
    onConfirm: (Long) -> Unit
) {
    val isDark = MaterialTheme.colorScheme.background.red < 0.5f
    val cardBg = if (isDark) CardDark else Color.White
    val textPrimary = MaterialTheme.colorScheme.onBackground

    val state = rememberDatePickerState(
        initialSelectedDateMillis = initialMillis ?: System.currentTimeMillis()
    )

    DatePickerDialog(
        onDismissRequest = onDismiss,
        colors = DatePickerDefaults.colors(containerColor = cardBg),
        confirmButton = {
            TextButton(onClick = {
                val utcMillis = state.selectedDateMillis
                if (utcMillis != null) {
                    // DatePicker M3 mengembalikan waktu UTC tengah malam, konversi ke tengah malam lokal
                    val utcCal = Calendar.getInstance(java.util.TimeZone.getTimeZone("UTC")).apply {
                        timeInMillis = utcMillis
                    }
                    val localCal = Calendar.getInstance().apply {
                        set(
                            utcCal.get(Calendar.YEAR),
                            utcCal.get(Calendar.MONTH),
                            utcCal.get(Calendar.DAY_OF_MONTH),
                            0, 0, 0
                        )
                        set(Calendar.MILLISECOND, 0)
                    }
                    onConfirm(localCal.timeInMillis)
                } else {
                    onDismiss()
                }
            }) {
                Text("Pilih", color = ApexRed, fontWeight = FontWeight.Bold)
            }
        },
        dismissButton = {
            TextButton(onClick = onDismiss) {
                Text("Batal", color = textPrimary)
            }
        }
    ) {
        DatePicker(
            state = state,
            colors = DatePickerDefaults.colors(
                containerColor = cardBg,
                titleContentColor = textPrimary,
                headlineContentColor = textPrimary,
                weekdayContentColor = textPrimary,
                subheadContentColor = textPrimary,
                yearContentColor = textPrimary,
                currentYearContentColor = ApexRed,
                selectedYearContainerColor = ApexRed,
                selectedYearContentColor = Color.White,
                dayContentColor = textPrimary,
                selectedDayContainerColor = ApexRed,
                selectedDayContentColor = Color.White,
                todayContentColor = ApexRed,
                todayDateBorderColor = ApexRed
            )
        )
    }
}

@Composable
fun StitchProductCard(
    product: ProductEntity,
    isDark: Boolean,
    cardBg: Color,
    subCardBg: Color,
    borderCol: Color,
    textPrimary: Color,
    textSecondary: Color,
    textTertiary: Color,
    onClick: () -> Unit,
    onUpdatePrice: () -> Unit = {},
    onDuplicateProduct: () -> Unit = {},
    onDeleteProduct: () -> Unit = {}
) {
    val isCritical = product.stockQty <= 1000
    val isMelimpah = product.stockQty >= 10000

    val statusBadgeBg = when {
        isCritical -> ApexRedContainer
        isMelimpah -> StitchTertiaryFixed
        else -> SecondaryContainer
    }

    val statusBadgeText = when {
        isCritical -> ApexRedDark
        isMelimpah -> StitchTertiary
        else -> SecondaryTextCol
    }

    val statusLabel = when {
        product.stockQty <= 0 -> "HABIS"
        isCritical -> "KRITIS"
        isMelimpah -> "MELIMPAH"
        else -> "AMAN"
    }

    Card(
        modifier = Modifier
            .fillMaxWidth()
            .padding(horizontal = 16.dp, vertical = 6.dp)
            .clickable { onClick() },
        shape = RoundedCornerShape(StitchRadius.card),
        colors = CardDefaults.cardColors(containerColor = cardBg),
        border = androidx.compose.foundation.BorderStroke(1.dp, if (isCritical) ApexRed.copy(alpha = 0.5f) else borderCol),
        elevation = CardDefaults.cardElevation(defaultElevation = StitchElevation.level0)
    ) {
        Column {
            // Main body card
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(12.dp),
                verticalAlignment = Alignment.Top
            ) {
                // Left thumbnail with category pill overlay
                Box(
                    modifier = Modifier
                        .size(64.dp)
                        .clip(RoundedCornerShape(10.dp))
                        .background(subCardBg),
                    contentAlignment = Alignment.Center
                ) {
                    Icon(
                        if (product.kategori.equals("BODY", ignoreCase = true)) Icons.Default.LocalCafe else Icons.Default.Circle,
                        contentDescription = null,
                        tint = if (product.kategori.equals("BODY", ignoreCase = true)) ApexRed else StitchTertiary,
                        modifier = Modifier.size(30.dp)
                    )
                    // Mini bottom pill
                    Box(
                        modifier = Modifier
                            .align(Alignment.BottomCenter)
                            .fillMaxWidth()
                            .background(if (isCritical) ApexRed else if (product.kategori.equals("BODY", ignoreCase = true)) ApexRed.copy(alpha = 0.85f) else StitchTertiary)
                            .padding(vertical = 2.dp),
                        contentAlignment = Alignment.Center
                    ) {
                        Text(
                            text = if (isCritical) "KRITIS" else product.kategori,
                            fontSize = 8.sp,
                            fontWeight = FontWeight.Bold,
                            color = Color.White
                        )
                    }
                }

                Spacer(modifier = Modifier.width(12.dp))

                // Metadata block
                Column(modifier = Modifier.weight(1f)) {
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.SpaceBetween,
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        // SKU Monospace
                        Text(
                            text = product.kodeBarang,
                            fontFamily = FontFamily.Monospace,
                            fontSize = 11.sp,
                            fontWeight = FontWeight.Bold,
                            color = ApexRed
                        )

                        // Status Badge Pill (Simetris 8dp x 4dp)
                        Surface(
                            shape = RoundedCornerShape(StitchRadius.chipLg),
                            color = statusBadgeBg,
                            border = androidx.compose.foundation.BorderStroke(1.dp, statusBadgeText.copy(alpha = 0.25f))
                        ) {
                            Text(
                                text = statusLabel,
                                fontSize = 9.sp,
                                fontWeight = FontWeight.Bold,
                                color = statusBadgeText,
                                modifier = Modifier.padding(horizontal = 8.dp, vertical = 3.dp)
                            )
                        }
                    }

                    Spacer(modifier = Modifier.height(4.dp))

                    // Product Title
                    Text(
                        text = product.namaBarang,
                        fontSize = 13.sp,
                        fontWeight = FontWeight.Bold,
                        color = textPrimary,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis
                    )

                    Spacer(modifier = Modifier.height(6.dp))

                    // Spec Attributes Row
                    Row(
                        horizontalArrangement = Arrangement.spacedBy(6.dp),
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        StitchMiniChip(product.merk, subCardBg, textSecondary)
                        StitchMiniChip(product.material, subCardBg, textSecondary)
                        if (product.ukuran != "-") StitchMiniChip(product.ukuran, subCardBg, textSecondary)
                    }

                    Spacer(modifier = Modifier.height(8.dp))

                    // Price & Stock counts (Tabular Monospace)
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.SpaceBetween,
                        verticalAlignment = Alignment.Bottom
                    ) {
                        Column {
                            Text(
                                text = "${Formatters.formatRupiah(product.hargaJual.takeIf { it > 0 } ?: product.harga)} / pcs",
                                fontFamily = FontFamily.Monospace,
                                fontSize = 13.sp,
                                fontWeight = FontWeight.Bold,
                                color = ApexRed
                            )
                            if (product.hargaBeli > 0) {
                                Text(
                                    text = "Beli: ${Formatters.formatRupiah(product.hargaBeli)}",
                                    fontFamily = FontFamily.Monospace,
                                    fontSize = 10.sp,
                                    color = textTertiary
                                )
                            }
                        }

                        Text(
                            text = "${Formatters.formatNumber(product.stockQty)} ${product.unit}",
                            fontFamily = FontFamily.Monospace,
                            fontSize = 14.sp,
                            fontWeight = FontWeight.Bold,
                            color = if (isCritical) ApexRed else textPrimary
                        )
                    }

                    if (product.isHargaBeliEstimasi || product.hargaBeli <= 0.0 || (product.hargaJual > 0 && product.hargaBeli == product.hargaJual)) {
                        Spacer(modifier = Modifier.height(6.dp))
                        Surface(
                            shape = RoundedCornerShape(6.dp),
                            color = ApexRedContainer.copy(alpha = 0.5f),
                            modifier = Modifier.fillMaxWidth()
                        ) {
                            Row(
                                modifier = Modifier.padding(horizontal = 8.dp, vertical = 3.dp),
                                verticalAlignment = Alignment.CenterVertically
                            ) {
                                Text(
                                    text = "⚠️ Harga Beli estimasi, verifikasi manual",
                                    fontSize = 9.sp,
                                    fontWeight = FontWeight.Medium,
                                    color = ApexRedDark
                                )
                            }
                        }
                    }
                }
            }

            HorizontalDivider(color = borderCol.copy(alpha = 0.7f), thickness = 0.8.dp)

            // Bottom Location & Actions strip (Simetris 40.dp height, tombol seragam 28.dp, bebas dempet)
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .height(40.dp)
                    .background(if (isCritical) ApexRedContainer.copy(alpha = 0.25f) else subCardBg)
                    .padding(horizontal = 12.dp),
                horizontalArrangement = Arrangement.SpaceBetween,
                verticalAlignment = Alignment.CenterVertically
            ) {
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    modifier = Modifier
                        .weight(1f)
                        .padding(end = 8.dp)
                ) {
                    Icon(
                        Icons.Default.Place,
                        contentDescription = null,
                        tint = textTertiary,
                        modifier = Modifier.size(13.dp)
                    )
                    Spacer(modifier = Modifier.width(4.dp))
                    Text(
                        text = "Blok A",
                        fontSize = 10.sp,
                        fontWeight = FontWeight.Medium,
                        color = textSecondary,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis
                    )
                }

                Row(
                    horizontalArrangement = Arrangement.spacedBy(6.dp),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    // Tombol Salin / Duplikat SKU Produk
                    Surface(
                        shape = RoundedCornerShape(6.dp),
                        color = cardBg,
                        border = androidx.compose.foundation.BorderStroke(1.dp, borderCol),
                        modifier = Modifier
                            .height(28.dp)
                            .clickable { onDuplicateProduct() }
                    ) {
                        Row(
                            modifier = Modifier.padding(horizontal = 8.dp),
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Icon(Icons.Default.ContentCopy, contentDescription = "Salin SKU", tint = textSecondary, modifier = Modifier.size(11.dp))
                            Spacer(modifier = Modifier.width(4.dp))
                            Text(
                                text = "Salin SKU",
                                fontSize = 10.sp,
                                fontWeight = FontWeight.Bold,
                                color = textSecondary,
                                maxLines = 1,
                                softWrap = false
                            )
                        }
                    }

                    // Tombol Ubah Harga
                    Surface(
                        shape = RoundedCornerShape(6.dp),
                        color = ApexRedContainer,
                        border = androidx.compose.foundation.BorderStroke(1.dp, ApexRed.copy(alpha = 0.2f)),
                        modifier = Modifier
                            .height(28.dp)
                            .clickable { onUpdatePrice() }
                    ) {
                        Row(
                            modifier = Modifier.padding(horizontal = 8.dp),
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Icon(Icons.Default.PriceChange, contentDescription = null, tint = ApexRedDark, modifier = Modifier.size(12.dp))
                            Spacer(modifier = Modifier.width(4.dp))
                            Text(
                                text = "Ubah Harga",
                                fontSize = 10.sp,
                                fontWeight = FontWeight.Bold,
                                color = ApexRedDark,
                                maxLines = 1,
                                softWrap = false
                            )
                        }
                    }

                    // Tombol Hapus Produk (Square 28.dp x 28.dp)
                    Surface(
                        shape = RoundedCornerShape(6.dp),
                        color = ApexRedContainer,
                        border = androidx.compose.foundation.BorderStroke(1.dp, ApexRed.copy(alpha = 0.2f)),
                        modifier = Modifier
                            .size(28.dp)
                            .clickable { onDeleteProduct() }
                    ) {
                        Box(contentAlignment = Alignment.Center) {
                            Icon(Icons.Default.DeleteOutline, contentDescription = "Hapus Produk", tint = ApexRedDark, modifier = Modifier.size(14.dp))
                        }
                    }

                    // Icon Navigasi Detail Kartu
                    Icon(
                        Icons.Default.ChevronRight,
                        contentDescription = "Detail",
                        tint = textSecondary,
                        modifier = Modifier.size(16.dp)
                    )
                }
            }
        }
    }
}

@Composable
fun StitchMiniChip(text: String, bg: Color, textColor: Color) {
    Box(
        modifier = Modifier
            .clip(RoundedCornerShape(4.dp))
            .background(bg)
            .padding(horizontal = 5.dp, vertical = 1.dp)
    ) {
        Text(
            text = text,
            fontSize = 9.sp,
            fontWeight = FontWeight.Medium,
            color = textColor
        )
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun StockOpnameDialog(
    products: List<ProductEntity>,
    onDismiss: () -> Unit,
    onSave: (kodeBarang: String, realQty: Int, note: String?) -> Unit
) {
    val context = androidx.compose.ui.platform.LocalContext.current
    val isDark = MaterialTheme.colorScheme.background.red < 0.5f
    val cardBg = if (isDark) CardDark else Color.White
    val subCardBg = if (isDark) CardDarkElevated else SurfaceContainerLow
    val borderCol = if (isDark) BorderDark else BorderLight
    val textPrimary = MaterialTheme.colorScheme.onBackground
    val textSecondary = if (isDark) TextSecondary else TextSecondaryLight
    val textTertiary = if (isDark) TextTertiary else TextTertiaryLight

    var selectedProduct by remember { mutableStateOf<ProductEntity?>(products.firstOrNull()) }
    var showProductPickerModal by remember { mutableStateOf(false) }
    var productSearchQuery by remember { mutableStateOf("") }

    val uomRatio = remember(selectedProduct) {
        selectedProduct?.uomDusToPcs?.takeIf { it > 0 } ?: 1000
    }

    // Input hitung fisik: Dus + Pcs Eceran
    var dusQtyStr by remember(selectedProduct) {
        val curStok = selectedProduct?.stockQty ?: 0
        mutableStateOf((curStok / uomRatio).toString())
    }
    var pcsEceranStr by remember(selectedProduct) {
        val curStok = selectedProduct?.stockQty ?: 0
        mutableStateOf((curStok % uomRatio).toString())
    }
    var noteStr by remember { mutableStateOf("Audit rutin stok fisik gudang") }

    val dusQty = dusQtyStr.toIntOrNull() ?: 0
    val pcsEceran = pcsEceranStr.toIntOrNull() ?: 0
    val totalPhysicalStock = (dusQty * uomRatio) + pcsEceran

    val systemStock = selectedProduct?.stockQty ?: 0
    val selisihPcs = totalPhysicalStock - systemStock
    val selisihDus = if (uomRatio > 0) selisihPcs / uomRatio else 0

    val unitHpp = selectedProduct?.hargaBeli?.takeIf { it > 0 } ?: 320.0
    val financialImpact = selisihPcs * unitHpp

    Dialog(
        onDismissRequest = onDismiss,
        properties = androidx.compose.ui.window.DialogProperties(usePlatformDefaultWidth = false)
    ) {
        Card(
            modifier = Modifier
                .fillMaxWidth(0.92f)
                .fillMaxHeight(0.90f)
                .padding(vertical = 12.dp),
            shape = RoundedCornerShape(16.dp),
            colors = CardDefaults.cardColors(containerColor = cardBg),
            border = androidx.compose.foundation.BorderStroke(1.dp, borderCol),
            elevation = CardDefaults.cardElevation(defaultElevation = 8.dp)
        ) {
            Column(
                modifier = Modifier
                    .fillMaxSize()
                    .padding(16.dp)
            ) {
                // ── 1. HEADER DIALOG (Simetris & Rapi) ──
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.SpaceBetween,
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Row(
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(10.dp)
                    ) {
                        Surface(
                            modifier = Modifier.size(38.dp),
                            shape = RoundedCornerShape(10.dp),
                            color = ApexRedContainer
                        ) {
                            Box(contentAlignment = Alignment.Center) {
                                Icon(
                                    imageVector = Icons.Default.ChecklistRtl,
                                    contentDescription = null,
                                    tint = ApexRedDark,
                                    modifier = Modifier.size(20.dp)
                                )
                            }
                        }
                        Column {
                            Text(
                                text = "Stock Opname Fisik",
                                fontSize = 16.sp,
                                fontWeight = FontWeight.Bold,
                                color = textPrimary
                            )
                            Text(
                                text = "Rekonsiliasi stok fisik gudang vs catatan sistem",
                                fontSize = 11.sp,
                                color = textSecondary
                            )
                        }
                    }

                    IconButton(
                        onClick = onDismiss,
                        modifier = Modifier
                            .size(32.dp)
                            .clip(CircleShape)
                            .background(subCardBg)
                    ) {
                        Icon(Icons.Default.Close, contentDescription = "Tutup", tint = textSecondary, modifier = Modifier.size(16.dp))
                    }
                }

                Spacer(modifier = Modifier.height(10.dp))
                HorizontalDivider(color = borderCol, thickness = 0.8.dp)
                Spacer(modifier = Modifier.height(10.dp))

                // ── CONTENT BERGULIR (Scrollable Area) ──
                Column(
                    modifier = Modifier
                        .weight(1f)
                        .verticalScroll(rememberScrollState()),
                    verticalArrangement = Arrangement.spacedBy(12.dp)
                ) {
                    // ── 2. KARTU BARANG TERPILIH ──
                    Card(
                        shape = RoundedCornerShape(12.dp),
                        colors = CardDefaults.cardColors(containerColor = subCardBg),
                        border = androidx.compose.foundation.BorderStroke(1.dp, borderCol),
                        modifier = Modifier.fillMaxWidth()
                    ) {
                        Column(
                            modifier = Modifier.padding(12.dp),
                            verticalArrangement = Arrangement.spacedBy(8.dp)
                        ) {
                            Row(
                                modifier = Modifier.fillMaxWidth(),
                                horizontalArrangement = Arrangement.SpaceBetween,
                                verticalAlignment = Alignment.CenterVertically
                            ) {
                                Surface(
                                    shape = RoundedCornerShape(6.dp),
                                    color = ApexRedContainer
                                ) {
                                    Text(
                                        text = selectedProduct?.kodeBarang ?: "-",
                                        fontFamily = FontFamily.Monospace,
                                        fontSize = 11.sp,
                                        fontWeight = FontWeight.Bold,
                                        color = ApexRedDark,
                                        modifier = Modifier.padding(horizontal = 8.dp, vertical = 3.dp)
                                    )
                                }

                                Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                                    // Tombol Scan Barcode
                                    Surface(
                                        shape = RoundedCornerShape(8.dp),
                                        color = cardBg,
                                        border = androidx.compose.foundation.BorderStroke(1.dp, borderCol),
                                        modifier = Modifier.clickable {
                                            com.gudangku.admin.utils.QrScannerHelper.scanBarcode(
                                                context = context,
                                                onScanned = { scannedCode ->
                                                    val found = products.firstOrNull {
                                                        it.kodeBarang.equals(scannedCode, ignoreCase = true) ||
                                                        it.namaBarang.contains(scannedCode, ignoreCase = true)
                                                    }
                                                    if (found != null) {
                                                        selectedProduct = found
                                                        Toast.makeText(context, "Produk: ${found.namaBarang}", Toast.LENGTH_SHORT).show()
                                                    } else {
                                                        Toast.makeText(context, "Barcode '$scannedCode' tidak ditemukan", Toast.LENGTH_SHORT).show()
                                                    }
                                                }
                                            )
                                        }
                                    ) {
                                        Row(
                                            modifier = Modifier.padding(horizontal = 8.dp, vertical = 4.dp),
                                            verticalAlignment = Alignment.CenterVertically
                                        ) {
                                            Icon(Icons.Default.QrCodeScanner, contentDescription = null, tint = ApexRed, modifier = Modifier.size(14.dp))
                                            Spacer(modifier = Modifier.width(4.dp))
                                            Text("Scan", fontSize = 11.sp, fontWeight = FontWeight.Bold, color = ApexRed)
                                        }
                                    }

                                    // Tombol Ganti Produk
                                    Surface(
                                        shape = RoundedCornerShape(8.dp),
                                        color = ApexRed,
                                        modifier = Modifier.clickable {
                                            productSearchQuery = ""
                                            showProductPickerModal = true
                                        }
                                    ) {
                                        Row(
                                            modifier = Modifier.padding(horizontal = 8.dp, vertical = 4.dp),
                                            verticalAlignment = Alignment.CenterVertically
                                        ) {
                                            Icon(Icons.Default.SwapHoriz, contentDescription = null, tint = Color.White, modifier = Modifier.size(14.dp))
                                            Spacer(modifier = Modifier.width(4.dp))
                                            Text("Ganti", fontSize = 11.sp, fontWeight = FontWeight.Bold, color = Color.White)
                                        }
                                    }
                                }
                            }

                            Text(
                                text = selectedProduct?.namaBarang ?: "Pilih Barang Gudang",
                                fontSize = 14.sp,
                                fontWeight = FontWeight.Bold,
                                color = textPrimary,
                                maxLines = 2,
                                overflow = TextOverflow.Ellipsis
                            )

                            Row(
                                modifier = Modifier.fillMaxWidth(),
                                horizontalArrangement = Arrangement.SpaceBetween,
                                verticalAlignment = Alignment.CenterVertically
                            ) {
                                Text(
                                    text = "Kemasan: 1 Dus = ${Formatters.formatNumber(uomRatio)} Pcs",
                                    fontSize = 11.sp,
                                    color = textSecondary
                                )
                                Text(
                                    text = "HPP: ${Formatters.formatRupiah(unitHpp)}/pcs",
                                    fontSize = 11.sp,
                                    color = textTertiary
                                )
                            }
                        }
                    }

                    // Warna Status Selisih Fisik (Harmonis & Adaptif Dark/Light Mode)
                    val rightPanelBg = when {
                        selisihPcs == 0 -> if (isDark) Color(0xFF064E3B).copy(alpha = 0.25f) else Color(0xFFECFDF5)
                        selisihPcs > 0 -> if (isDark) Color(0xFF1E3A8A).copy(alpha = 0.25f) else Color(0xFFEFF6FF)
                        else -> if (isDark) ApexRedContainer.copy(alpha = 0.25f) else Color(0xFFFEF2F2)
                    }
                    val rightBorderColor = when {
                        selisihPcs == 0 -> if (isDark) Color(0xFF059669).copy(alpha = 0.5f) else Color(0xFFA7F3D0)
                        selisihPcs > 0 -> if (isDark) Color(0xFF3B82F6).copy(alpha = 0.5f) else Color(0xFFBFDBFE)
                        else -> if (isDark) ApexRed.copy(alpha = 0.5f) else Color(0xFFFECACA)
                    }
                    val rightTextColor = when {
                        selisihPcs == 0 -> if (isDark) Color(0xFF34D399) else Color(0xFF047857)
                        selisihPcs > 0 -> if (isDark) Color(0xFF60A5FA) else Color(0xFF1D4ED8)
                        else -> if (isDark) ApexRedLight else ApexRedDark
                    }

                    // ── 3. KOMPARASI STOK SEBELUM VS SESUDAH (DUAL HERO PANEL SIMETRIS) ──
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.spacedBy(10.dp)
                    ) {
                        // Kiri: Catatan Sistem (Buku)
                        Surface(
                            modifier = Modifier.weight(1f),
                            shape = RoundedCornerShape(12.dp),
                            color = subCardBg,
                            border = androidx.compose.foundation.BorderStroke(1.dp, borderCol)
                        ) {
                            Column(
                                modifier = Modifier.padding(12.dp),
                                horizontalAlignment = Alignment.CenterHorizontally
                            ) {
                                Text(
                                    text = "STOK SISTEM (BUKU)",
                                    fontSize = 9.sp,
                                    fontWeight = FontWeight.Bold,
                                    color = textSecondary,
                                    letterSpacing = 0.5.sp
                                )
                                Spacer(modifier = Modifier.height(4.dp))
                                Text(
                                    text = Formatters.formatNumber(systemStock),
                                    fontSize = 18.sp,
                                    fontWeight = FontWeight.Bold,
                                    color = textPrimary
                                )
                                Text(
                                    text = "${systemStock / uomRatio} Dus + ${systemStock % uomRatio} Pcs",
                                    fontSize = 10.sp,
                                    color = textTertiary
                                )
                            }
                        }

                        // Kanan: Fisik Real Hasil Opname
                        Surface(
                            modifier = Modifier.weight(1f),
                            shape = RoundedCornerShape(12.dp),
                            color = rightPanelBg,
                            border = androidx.compose.foundation.BorderStroke(1.dp, rightBorderColor)
                        ) {
                            Column(
                                modifier = Modifier.padding(12.dp),
                                horizontalAlignment = Alignment.CenterHorizontally
                            ) {
                                Text(
                                    text = "HASIL FISIK REAL",
                                    fontSize = 9.sp,
                                    fontWeight = FontWeight.Bold,
                                    color = rightTextColor,
                                    letterSpacing = 0.5.sp
                                )
                                Spacer(modifier = Modifier.height(4.dp))
                                Text(
                                    text = Formatters.formatNumber(totalPhysicalStock),
                                    fontSize = 18.sp,
                                    fontWeight = FontWeight.Bold,
                                    color = rightTextColor
                                )
                                Text(
                                    text = "${dusQty} Dus + ${pcsEceran} Pcs",
                                    fontSize = 10.sp,
                                    color = rightTextColor.copy(alpha = 0.85f)
                                )
                            }
                        }
                    }

                    // ── 4. INPUT JUMLAH FISIK DI GUDANG (Dus & Pcs Eceran) ──
                    Card(
                        shape = RoundedCornerShape(12.dp),
                        colors = CardDefaults.cardColors(containerColor = cardBg),
                        border = androidx.compose.foundation.BorderStroke(1.dp, borderCol),
                        modifier = Modifier.fillMaxWidth()
                    ) {
                        Column(
                            modifier = Modifier.padding(12.dp),
                            verticalArrangement = Arrangement.spacedBy(10.dp)
                        ) {
                            // Header Section
                            Text(
                                text = "INPUT HITUNG FISIK LAPANGAN",
                                fontSize = 11.sp,
                                fontWeight = FontWeight.Bold,
                                color = textTertiary,
                                letterSpacing = 0.5.sp
                            )

                            // Quick Action Buttons (Simetris, Luas, Selaras Tema)
                            Row(
                                modifier = Modifier.fillMaxWidth(),
                                horizontalArrangement = Arrangement.spacedBy(8.dp)
                            ) {
                                Surface(
                                    shape = RoundedCornerShape(8.dp),
                                    color = subCardBg,
                                    border = androidx.compose.foundation.BorderStroke(1.dp, borderCol),
                                    modifier = Modifier
                                        .weight(1f)
                                        .height(38.dp)
                                        .clickable {
                                            dusQtyStr = (systemStock / uomRatio).toString()
                                            pcsEceranStr = (systemStock % uomRatio).toString()
                                        }
                                ) {
                                    Row(
                                        modifier = Modifier.padding(horizontal = 8.dp),
                                        horizontalArrangement = Arrangement.Center,
                                        verticalAlignment = Alignment.CenterVertically
                                    ) {
                                        Icon(Icons.Default.Sync, contentDescription = null, tint = textSecondary, modifier = Modifier.size(15.dp))
                                        Spacer(modifier = Modifier.width(6.dp))
                                        Text(
                                            text = "Sesuai Buku",
                                            fontSize = 11.sp,
                                            fontWeight = FontWeight.SemiBold,
                                            color = textPrimary
                                        )
                                    }
                                }

                                Surface(
                                    shape = RoundedCornerShape(8.dp),
                                    color = subCardBg,
                                    border = androidx.compose.foundation.BorderStroke(1.dp, borderCol),
                                    modifier = Modifier
                                        .weight(1f)
                                        .height(38.dp)
                                        .clickable {
                                            dusQtyStr = "0"
                                            pcsEceranStr = "0"
                                        }
                                ) {
                                    Row(
                                        modifier = Modifier.padding(horizontal = 8.dp),
                                        horizontalArrangement = Arrangement.Center,
                                        verticalAlignment = Alignment.CenterVertically
                                    ) {
                                        Icon(Icons.Default.Refresh, contentDescription = null, tint = textSecondary, modifier = Modifier.size(15.dp))
                                        Spacer(modifier = Modifier.width(6.dp))
                                        Text(
                                            text = "Reset Nol (0)",
                                            fontSize = 11.sp,
                                            fontWeight = FontWeight.SemiBold,
                                            color = textPrimary
                                        )
                                    }
                                }
                            }

                            Row(
                                modifier = Modifier.fillMaxWidth(),
                                horizontalArrangement = Arrangement.spacedBy(10.dp)
                            ) {
                                OutlinedTextField(
                                    value = dusQtyStr,
                                    onValueChange = { dusQtyStr = it.filter { c -> c.isDigit() } },
                                    label = { Text("Jumlah Dus", fontSize = 11.sp) },
                                    trailingIcon = {
                                        Text("Dus", fontSize = 11.sp, fontWeight = FontWeight.Bold, color = textSecondary, modifier = Modifier.padding(end = 10.dp))
                                    },
                                    singleLine = true,
                                    shape = RoundedCornerShape(10.dp),
                                    modifier = Modifier.weight(1f),
                                    colors = OutlinedTextFieldDefaults.colors(
                                        focusedBorderColor = ApexRed,
                                        unfocusedBorderColor = borderCol,
                                        focusedContainerColor = subCardBg,
                                        unfocusedContainerColor = subCardBg
                                    )
                                )

                                OutlinedTextField(
                                    value = pcsEceranStr,
                                    onValueChange = { pcsEceranStr = it.filter { c -> c.isDigit() } },
                                    label = { Text("Pcs Eceran", fontSize = 11.sp) },
                                    trailingIcon = {
                                        Text("Pcs", fontSize = 11.sp, fontWeight = FontWeight.Bold, color = textSecondary, modifier = Modifier.padding(end = 10.dp))
                                    },
                                    singleLine = true,
                                    shape = RoundedCornerShape(10.dp),
                                    modifier = Modifier.weight(1f),
                                    colors = OutlinedTextFieldDefaults.colors(
                                        focusedBorderColor = ApexRed,
                                        unfocusedBorderColor = borderCol,
                                        focusedContainerColor = subCardBg,
                                        unfocusedContainerColor = subCardBg
                                    )
                                )
                            }
                        }
                    }

                    // ── 5. KARTU ANALISIS SELISIH & DAMPAK VALUASI ASET (Simetris & Elegan) ──
                    Surface(
                        shape = RoundedCornerShape(12.dp),
                        color = rightPanelBg,
                        border = androidx.compose.foundation.BorderStroke(1.dp, rightBorderColor),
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
                                Text(
                                    text = when {
                                        selisihPcs == 0 -> "Status: Stok Balance (Cocok)"
                                        selisihPcs > 0 -> "Status: Surplus Stok Fisik"
                                        else -> "Status: Defisit / Selisih Kurang"
                                    },
                                    fontSize = 12.sp,
                                    fontWeight = FontWeight.Bold,
                                    color = rightTextColor
                                )
                                Text(
                                    text = if (selisihPcs == 0) "Tidak ada penyesuaian nilai buku"
                                    else "Dampak HPP: ${if (financialImpact > 0) "+" else ""}${Formatters.formatRupiah(financialImpact)}",
                                    fontSize = 11.sp,
                                    color = if (selisihPcs < 0) rightTextColor else textSecondary
                                )
                            }

                            Text(
                                text = "${if (selisihPcs > 0) "+" else ""}${Formatters.formatNumber(selisihPcs)} Pcs",
                                fontSize = 15.sp,
                                fontWeight = FontWeight.Bold,
                                color = rightTextColor
                            )
                        }
                    }

                    // ── 6. ALASAN / KETERANGAN OPNAME ──
                    Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                        Text(
                            text = "KETERANGAN / ALASAN OPNAME",
                            fontSize = 10.sp,
                            fontWeight = FontWeight.Bold,
                            color = textTertiary,
                            letterSpacing = 0.5.sp
                        )

                        val quickReasons = listOf(
                            "Audit Rutin Bulanan",
                            "Selisih Hitung Dus",
                            "Barang Cacat/Pecah",
                            "Salah Catat Surat Jalan"
                        )
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .horizontalScroll(rememberScrollState()),
                            horizontalArrangement = Arrangement.spacedBy(6.dp)
                        ) {
                            quickReasons.forEach { r ->
                                val isSel = noteStr.contains(r)
                                Surface(
                                    shape = RoundedCornerShape(12.dp),
                                    color = if (isSel) ApexRed else subCardBg,
                                    border = androidx.compose.foundation.BorderStroke(1.dp, if (isSel) ApexRed else borderCol),
                                    modifier = Modifier.clickable { noteStr = r }
                                ) {
                                    Text(
                                        text = r,
                                        fontSize = 10.5.sp,
                                        color = if (isSel) Color.White else textSecondary,
                                        fontWeight = if (isSel) FontWeight.Bold else FontWeight.Medium,
                                        modifier = Modifier.padding(horizontal = 9.dp, vertical = 4.dp)
                                    )
                                }
                            }
                        }

                        OutlinedTextField(
                            value = noteStr,
                            onValueChange = { noteStr = it },
                            placeholder = { Text("Keterangan opname...", fontSize = 11.sp, color = textTertiary) },
                            modifier = Modifier.fillMaxWidth(),
                            shape = RoundedCornerShape(10.dp),
                            singleLine = true,
                            colors = OutlinedTextFieldDefaults.colors(
                                focusedBorderColor = ApexRed,
                                unfocusedBorderColor = borderCol,
                                focusedContainerColor = subCardBg,
                                unfocusedContainerColor = subCardBg
                            )
                        )
                    }
                }

                Spacer(modifier = Modifier.height(10.dp))
                HorizontalDivider(color = borderCol, thickness = 0.8.dp)
                Spacer(modifier = Modifier.height(10.dp))

                // ── 7. FOOTER ACTION BUTTONS (Simetris & Kokoh) ──
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.spacedBy(10.dp)
                ) {
                    OutlinedButton(
                        onClick = onDismiss,
                        modifier = Modifier
                            .weight(1f)
                            .height(44.dp),
                        shape = RoundedCornerShape(10.dp),
                        border = androidx.compose.foundation.BorderStroke(1.dp, borderCol)
                    ) {
                        Text("Batal", color = textPrimary, fontWeight = FontWeight.SemiBold, fontSize = 12.sp)
                    }

                    Button(
                        onClick = {
                            selectedProduct?.let { prod ->
                                onSave(prod.kodeBarang, totalPhysicalStock, noteStr.ifBlank { null })
                            }
                        },
                        modifier = Modifier
                            .weight(1.3f)
                            .height(44.dp),
                        shape = RoundedCornerShape(10.dp),
                        colors = ButtonDefaults.buttonColors(containerColor = ApexRed),
                        enabled = selectedProduct != null
                    ) {
                        Icon(Icons.Default.Save, contentDescription = null, tint = Color.White, modifier = Modifier.size(16.dp))
                        Spacer(modifier = Modifier.width(6.dp))
                        Text("Simpan Hasil", color = Color.White, fontWeight = FontWeight.Bold, fontSize = 12.sp)
                    }
                }
            }
        }
    }

    // Modal Pencarian Produk untuk Opname (Bersih, Rapi, & Elegan)
    if (showProductPickerModal) {
        Dialog(onDismissRequest = { showProductPickerModal = false }) {
            Card(
                shape = RoundedCornerShape(18.dp),
                colors = CardDefaults.cardColors(containerColor = cardBg),
                border = androidx.compose.foundation.BorderStroke(1.dp, borderCol),
                elevation = CardDefaults.cardElevation(defaultElevation = 8.dp),
                modifier = Modifier
                    .fillMaxWidth()
                    .height(500.dp)
                    .padding(8.dp)
            ) {
                Column(
                    modifier = Modifier
                        .fillMaxSize()
                        .padding(16.dp)
                ) {
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.SpaceBetween,
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Text(
                            text = "Pilih Produk untuk Opname",
                            fontSize = 15.sp,
                            fontWeight = FontWeight.Bold,
                            color = textPrimary
                        )
                        IconButton(
                            onClick = { showProductPickerModal = false },
                            modifier = Modifier.size(28.dp)
                        ) {
                            Icon(Icons.Default.Close, contentDescription = null, tint = textSecondary, modifier = Modifier.size(18.dp))
                        }
                    }

                    Spacer(modifier = Modifier.height(10.dp))

                    OutlinedTextField(
                        value = productSearchQuery,
                        onValueChange = { productSearchQuery = it },
                        placeholder = { Text("Cari kode SKU atau nama barang...", fontSize = 12.sp, color = textTertiary) },
                        leadingIcon = { Icon(Icons.Default.Search, contentDescription = null, tint = textSecondary, modifier = Modifier.size(18.dp)) },
                        trailingIcon = {
                            if (productSearchQuery.isNotEmpty()) {
                                IconButton(onClick = { productSearchQuery = "" }) {
                                    Icon(Icons.Default.Clear, contentDescription = "Clear", tint = textSecondary, modifier = Modifier.size(16.dp))
                                }
                            }
                        },
                        singleLine = true,
                        shape = RoundedCornerShape(10.dp),
                        modifier = Modifier.fillMaxWidth(),
                        colors = OutlinedTextFieldDefaults.colors(
                            focusedBorderColor = ApexRed,
                            unfocusedBorderColor = borderCol,
                            focusedContainerColor = subCardBg,
                            unfocusedContainerColor = subCardBg
                        )
                    )

                    Spacer(modifier = Modifier.height(12.dp))

                    val filteredProducts = products.filter {
                        productSearchQuery.isBlank() ||
                        it.namaBarang.contains(productSearchQuery, ignoreCase = true) ||
                        it.kodeBarang.contains(productSearchQuery, ignoreCase = true)
                    }

                    LazyColumn(
                        modifier = Modifier.weight(1f),
                        verticalArrangement = Arrangement.spacedBy(8.dp)
                    ) {
                        items(filteredProducts, key = { it.kodeBarang }) { p ->
                            val isChosen = selectedProduct?.kodeBarang == p.kodeBarang
                            Surface(
                                shape = RoundedCornerShape(10.dp),
                                color = if (isChosen) ApexRedContainer.copy(alpha = 0.5f) else subCardBg,
                                border = androidx.compose.foundation.BorderStroke(1.dp, if (isChosen) ApexRed else borderCol),
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .clickable {
                                        selectedProduct = p
                                        showProductPickerModal = false
                                    }
                            ) {
                                Row(
                                    modifier = Modifier.padding(12.dp),
                                    horizontalArrangement = Arrangement.SpaceBetween,
                                    verticalAlignment = Alignment.CenterVertically
                                ) {
                                    Column(modifier = Modifier.weight(1f)) {
                                        Text(p.namaBarang, fontSize = 13.sp, fontWeight = FontWeight.Bold, color = textPrimary)
                                        Spacer(modifier = Modifier.height(2.dp))
                                        Row(verticalAlignment = Alignment.CenterVertically) {
                                            Text(
                                                text = p.kodeBarang,
                                                fontFamily = FontFamily.Monospace,
                                                fontSize = 10.sp,
                                                color = ApexRed,
                                                fontWeight = FontWeight.Bold
                                            )
                                            Spacer(modifier = Modifier.width(6.dp))
                                            Text("•", fontSize = 10.sp, color = textTertiary)
                                            Spacer(modifier = Modifier.width(6.dp))
                                            Text("Stok: ${Formatters.formatNumber(p.stockQty)} pcs", fontSize = 11.sp, color = textSecondary)
                                        }
                                    }
                                    if (isChosen) {
                                        Box(
                                            modifier = Modifier
                                                .size(24.dp)
                                                .clip(CircleShape)
                                                .background(ApexRed),
                                            contentAlignment = Alignment.Center
                                        ) {
                                            Icon(Icons.Default.Check, contentDescription = null, tint = Color.White, modifier = Modifier.size(16.dp))
                                        }
                                    }
                                }
                            }
                        }
                    }

                    Spacer(modifier = Modifier.height(10.dp))
                    OutlinedButton(
                        onClick = { showProductPickerModal = false },
                        shape = RoundedCornerShape(10.dp),
                        modifier = Modifier.fillMaxWidth()
                    ) {
                        Text("Tutup", color = textPrimary, fontWeight = FontWeight.Medium)
                    }
                }
            }
        }
    }
}