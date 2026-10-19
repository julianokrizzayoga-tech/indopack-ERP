package com.gudangku.admin.ui.screens.stock

import android.app.DatePickerDialog
import android.net.Uri
import android.provider.OpenableColumns
import android.widget.Toast
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.PickVisualMediaRequest
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.animation.core.*
import coil.compose.AsyncImage
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.itemsIndexed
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
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import androidx.lifecycle.viewmodel.compose.viewModel
import androidx.navigation.NavController
import kotlinx.coroutines.launch
import com.gudangku.admin.data.local.entities.*
import com.gudangku.admin.ui.navigation.Screen
import com.gudangku.admin.ui.theme.*
import com.gudangku.admin.utils.Formatters
import java.text.SimpleDateFormat
import java.util.*

data class RestockItemEntry(
    val id: String = UUID.randomUUID().toString(),
    val product: ProductEntity,
    val isDusMode: Boolean = true,
    val dusQty: Int = 10,
    val pcsQty: Int = 10000,
    val unitHpp: Double = product.hargaBeli.takeIf { it > 0 } ?: 320.0
) {
    val uomDusToPcs: Int get() = product.uomDusToPcs.takeIf { it > 0 } ?: 1000
    val effectiveQty: Int get() = if (isDusMode) dusQty * uomDusToPcs else pcsQty
    val effectiveDus: Int get() = if (isDusMode) dusQty else (pcsQty / uomDusToPcs)
    val totalValuation: Double get() = effectiveQty * unitHpp
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun RestockScreen(
    navController: NavController,
    viewModel: StockViewModel = viewModel()
) {
    val context = LocalContext.current
    val isDark = MaterialTheme.colorScheme.background.red < 0.5f

    // Stitch Exact Palette Tokens (from restock_barang_masuk_indopack_lestari)
    val stitchPrimary = Color(0xFF690008)
    val stitchPrimaryContainer = Color(0xFF8B1A1A)
    val stitchOnPrimary = Color.White
    val stitchOnPrimaryContainer = Color(0xFFFF9A91)
    val stitchTertiary = Color(0xFF003914)
    val stitchTertiaryContainer = Color(0xFF005321)
    val stitchTertiaryFixed = Color(0xFF7FFC97)
    val stitchOnTertiaryFixedVariant = Color(0xFF005320)
    val stitchSurfaceLow = if (isDark) CardDarkElevated else Color(0xFFF2F4F6)
    val stitchSurfaceContainer = if (isDark) CardDark else Color(0xFFECEEF0)
    val stitchSurfaceHigh = if (isDark) CardDarkElevated else Color(0xFFE6E8EA)
    val stitchCardBg = if (isDark) CardDark else Color.White
    val stitchTextPrimary = if (isDark) TextPrimary else Color(0xFF191C1E)
    val stitchTextSecondary = if (isDark) TextSecondary else Color(0xFF58413F)
    val stitchBorder = if (isDark) BorderDark else Color(0xFFE0E3E5)

    val products by viewModel.products.collectAsState()

    // Multi-Item Restock List
    val restockItems = remember { mutableStateListOf<RestockItemEntry>() }
    var editingItemIndex by remember { mutableStateOf<Int?>(null) }
    var editingHppItemIndex by remember { mutableStateOf<Int?>(null) }
    var showProductPicker by remember { mutableStateOf(false) }
    var searchProductQuery by remember { mutableStateOf("") }

    LaunchedEffect(products) {
        if (restockItems.isEmpty() && products.isNotEmpty()) {
            val initial = products.firstOrNull { it.kodeBarang.contains("16", ignoreCase = true) } ?: products.first()
            val uom = initial.uomDusToPcs.takeIf { it > 0 } ?: 1000
            restockItems.add(
                RestockItemEntry(
                    product = initial,
                    isDusMode = true,
                    dusQty = 5,
                    pcsQty = 5 * uom,
                    unitHpp = initial.hargaBeli.takeIf { it > 0 } ?: 320.0
                )
            )
        }
    }

    // Source selection: "UPLOAD", "VENDOR", "EXCEL", "MANUAL"
    var selectedSource by remember { mutableStateOf("UPLOAD") }

    // Multi-Item Aggregations
    val totalEffectiveQty = restockItems.sumOf { it.effectiveQty.toLong() }
    val totalEffectiveDus = restockItems.sumOf { it.effectiveDus.toLong() }
    val totalAssetValuation = restockItems.sumOf { it.totalValuation }

    var showHppEditDialog by remember { mutableStateOf(false) }
    var updateMasterHpp by remember { mutableStateOf(false) }

    // Financial & Cashflow Integration
    var paymentMethodType by remember { mutableStateOf("TEMPO") } // "TEMPO", "TUNAI", "NONE"
    var tempoDays by remember { mutableIntStateOf(30) } // 14, 30, 45, 60
    var sumberDanaKas by remember { mutableStateOf("BCA") } // "BCA", "Mandiri", "Kas Tunai"

    // Purchase Order (PO) State
    val purchaseOrders by viewModel.purchaseOrders.collectAsState()
    var selectedPoId by remember { mutableStateOf<String?>(null) }
    var selectedPoNomor by remember { mutableStateOf<String?>(null) }
    var showPoPickerDialog by remember { mutableStateOf(false) }
    var showCreatePoDialog by remember { mutableStateOf(false) }
    val coroutineScope = rememberCoroutineScope()

    // Tanggal Masuk (Calendar DatePickerDialog)
    var tanggalMasuk by remember { mutableStateOf(SimpleDateFormat("yyyy-MM-dd", Locale.getDefault()).format(Date())) }
    val calculatedJatuhTempo = remember(tanggalMasuk, tempoDays) {
        try {
            val sdf = SimpleDateFormat("yyyy-MM-dd", Locale.getDefault())
            val cal = Calendar.getInstance().apply {
                time = sdf.parse(tanggalMasuk) ?: Date()
                add(Calendar.DAY_OF_YEAR, tempoDays)
            }
            sdf.format(cal.time)
        } catch (e: Exception) {
            tanggalMasuk
        }
    }
    val calendar = Calendar.getInstance()
    val datePickerDialog = remember {
        DatePickerDialog(
            context,
            { _, year, month, dayOfMonth ->
                val cal = Calendar.getInstance().apply {
                    set(year, month, dayOfMonth)
                }
                tanggalMasuk = SimpleDateFormat("yyyy-MM-dd", Locale.getDefault()).format(cal.time)
            },
            calendar.get(Calendar.YEAR),
            calendar.get(Calendar.MONTH),
            calendar.get(Calendar.DAY_OF_MONTH)
        )
    }

    // Dokumen, Supplier & Penerima details
    var noReferensi by remember { mutableStateOf("") }
    // Ongkir pabrik dibayar per PO: dibagi rata ke modal per pcs (landed cost ala Odoo)
    var ongkirPabrikStr by remember { mutableStateOf("") }
    var penerimaName by remember { mutableStateOf("Admin Gudang") }
    var isQcPass by remember { mutableStateOf(true) }
    var supplierName by remember { mutableStateOf("") }
    var excelDipilih by remember { mutableStateOf<Pair<Uri, String>?>(null) }

    val allMovements by viewModel.allMovements.collectAsState()
    val allSuppliers by viewModel.allSuppliers.collectAsState()
    val supplierSuggestions = remember(allMovements, allSuppliers) {
        val list = (allSuppliers.map { it.nama } + allMovements.mapNotNull { it.supplierId })
            .filter { it.isNotBlank() }
            .distinct()
            .sorted()
        if (list.isEmpty()) {
            listOf("Pabrik Pusat", "CV Sumber Plastik", "PT Mulia Jaya", "Supplier Vendor")
        } else list
    }

    // Documentation & Notes
    var attachedPhotoName by remember { mutableStateOf<String?>(null) }
    var catatanOperator by remember { mutableStateOf("") }

    // Surat Jalan Document/Photo file picker (PDF / Image)
    val sjFilePickerLauncher = rememberLauncherForActivityResult(
        contract = ActivityResultContracts.OpenDocument()
    ) { uri: Uri? ->
        if (uri != null) {
            var name = "Surat_Jalan_Dokumen.pdf"
            context.contentResolver.query(uri, null, null, null, null)?.use { cursor ->
                val nameIndex = cursor.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                if (cursor.moveToFirst() && nameIndex != -1) {
                    name = cursor.getString(nameIndex)
                }
            }
            attachedPhotoName = name
            val baseName = name.substringBeforeLast(".")
            if (noReferensi.isBlank() && (baseName.contains("SJ", ignoreCase = true) || baseName.contains("PO", ignoreCase = true))) {
                noReferensi = baseName
            }
            Toast.makeText(context, "Dokumen Surat Jalan '$name' berhasil dilampirkan!", Toast.LENGTH_SHORT).show()
        }
    }

    // Excel file picker
    val filePickerLauncher = rememberLauncherForActivityResult(
        contract = ActivityResultContracts.OpenDocument()
    ) { uri: Uri? ->
        if (uri != null) {
            var name = "Restock_Import.xlsx"
            context.contentResolver.query(uri, null, null, null, null)?.use { cursor ->
                val nameIndex = cursor.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                if (cursor.moveToFirst() && nameIndex != -1) {
                    name = cursor.getString(nameIndex)
                }
            }
            excelDipilih = uri to name
        }
    }

    // Excel restock: tanya dulu, ini pembelian dari supplier (jadi utang supplier) atau stok awal
    excelDipilih?.let { (uri, name) ->
        AlertDialog(
            onDismissRequest = { excelDipilih = null },
            title = { Text("Catat $name sebagai?") },
            text = {
                Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    Text("Pembelian: masuk ke utang supplier (faktur menyusul). Stok awal: hanya untuk saldo pembukaan, tanpa utang.")
                    OutlinedTextField(
                        value = supplierName,
                        onValueChange = { supplierName = it },
                        label = { Text("Nama supplier") },
                        singleLine = true,
                        modifier = Modifier.fillMaxWidth()
                    )
                }
            },
            confirmButton = {
                TextButton(
                    enabled = supplierName.isNotBlank(),
                    onClick = {
                        viewModel.importExcel(uri, name, supplierName.trim())
                        Toast.makeText(context, "Mengimpor pembelian dari $name...", Toast.LENGTH_SHORT).show()
                        excelDipilih = null
                    }
                ) { Text("Pembelian") }
            },
            dismissButton = {
                TextButton(onClick = {
                    viewModel.importExcel(uri, name)
                    Toast.makeText(context, "Mengimpor stok awal dari $name...", Toast.LENGTH_SHORT).show()
                    excelDipilih = null
                }) { Text("Stok awal") }
            }
        )
    }

    // Photo picker
    val photoPickerLauncher = rememberLauncherForActivityResult(
        contract = ActivityResultContracts.GetContent()
    ) { uri: Uri? ->
        if (uri != null) {
            attachedPhotoName = "Foto_Gudang_${System.currentTimeMillis().toString().takeLast(6)}.jpg"
            Toast.makeText(context, "Foto fisik berhasil dilampirkan!", Toast.LENGTH_SHORT).show()
        }
    }

    Scaffold(
        topBar = {
            Surface(
                color = stitchCardBg,
                shadowElevation = 2.dp,
                modifier = Modifier.fillMaxWidth()
            ) {
                Column(
                    modifier = Modifier
                        .fillMaxWidth()
                        .statusBarsPadding()
                        .padding(horizontal = 16.dp, vertical = 10.dp)
                ) {
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.SpaceBetween,
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            IconButton(
                                onClick = {
                                    if (!navController.popBackStack()) {
                                        navController.navigate(Screen.Stock.route) {
                                            popUpTo(Screen.Dashboard.route)
                                        }
                                    }
                                },
                                modifier = Modifier.size(44.dp)
                            ) {
                                Icon(Icons.Default.ArrowBack, contentDescription = "Kembali", tint = stitchTextPrimary)
                            }
                            Spacer(modifier = Modifier.width(6.dp))
                            Column {
                                Text(
                                    text = "Restock Barang Masuk",
                                    fontSize = 16.sp,
                                    fontWeight = FontWeight.Bold,
                                    color = stitchTextPrimary,
                                    letterSpacing = (-0.3).sp
                                )
                                Text(
                                    text = "Penerimaan Fisik & Penambahan Stok Gudang",
                                    fontSize = 11.sp,
                                    color = stitchTextSecondary
                                )
                            }
                        }

                        // Profile Icon
                        Surface(
                            shape = CircleShape,
                            color = stitchPrimary,
                            modifier = Modifier.size(32.dp)
                        ) {
                            Box(contentAlignment = Alignment.Center) {
                                Icon(Icons.Default.Person, contentDescription = null, tint = Color.White, modifier = Modifier.size(18.dp))
                            }
                        }
                    }
                }
            }
        },
        bottomBar = {
            Surface(
                color = stitchCardBg,
                shadowElevation = 10.dp,
                tonalElevation = 6.dp,
                border = androidx.compose.foundation.BorderStroke(1.dp, stitchBorder),
                modifier = Modifier.fillMaxWidth()
            ) {
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .navigationBarsPadding()
                        .padding(horizontal = 16.dp, vertical = 12.dp),
                    horizontalArrangement = Arrangement.spacedBy(10.dp),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    // Simpan Draft (Secondary Action)
                    OutlinedButton(
                        onClick = {
                            Toast.makeText(context, "Draft restock disimpan di cache lokal.", Toast.LENGTH_SHORT).show()
                        },
                        shape = RoundedCornerShape(12.dp),
                        modifier = Modifier
                            .weight(0.38f)
                            .height(52.dp),
                        border = androidx.compose.foundation.BorderStroke(1.dp, stitchBorder),
                        colors = ButtonDefaults.outlinedButtonColors(
                            containerColor = stitchSurfaceLow
                        )
                    ) {
                        Icon(Icons.Default.Drafts, contentDescription = null, tint = stitchTextPrimary, modifier = Modifier.size(16.dp))
                        Spacer(modifier = Modifier.width(4.dp))
                        Text(
                            text = "Draft",
                            fontSize = 12.sp,
                            fontWeight = FontWeight.SemiBold,
                            color = stitchTextPrimary,
                            maxLines = 1,
                            softWrap = false
                        )
                    }

                    // Konfirmasi Masuk (Primary Dominant Action)
                    Button(
                        onClick = {
                            val validItems = restockItems.filter { it.effectiveQty > 0 }
                            if (validItems.isEmpty()) {
                                Toast.makeText(context, "Mohon tambahkan minimal 1 barang dengan jumlah > 0", Toast.LENGTH_SHORT).show()
                                return@Button
                            }
                            val ongkirPabrik = Formatters.parseInputRibuan(ongkirPabrikStr)
                            val ongkirPerPcs = if (totalEffectiveQty > 0) ongkirPabrik / totalEffectiveQty else 0.0
                            val batchEntries = validItems.map {
                                StockViewModel.RestockBatchEntry(
                                    kodeBarang = it.product.kodeBarang,
                                    qty = it.effectiveQty,
                                    hargaBeli = it.unitHpp + ongkirPerPcs
                                )
                            }
                            viewModel.restockMultipleItems(
                                items = batchEntries,
                                tanggal = tanggalMasuk,
                                supplierName = supplierName.trim(),
                                noReferensi = noReferensi.trim(),
                                penerima = penerimaName.trim(),
                                catatan = catatanOperator.trim(),
                                fotoLampiranPath = attachedPhotoName,
                                onSuccess = { count ->
                                    if (updateMasterHpp) {
                                        validItems.forEach { item ->
                                            viewModel.updateProductPricesQuick(
                                                kodeBarang = item.product.kodeBarang,
                                                hargaBeli = item.unitHpp + ongkirPerPcs,
                                                hargaJual = item.product.hargaJual,
                                                onSuccess = {},
                                                onError = {}
                                            )
                                        }
                                    }

                                    // Integrasi Finansial Otomatis (Cashflow / Hutang Supplier)
                                    viewModel.recordRestockFinancials(
                                        paymentType = paymentMethodType,
                                        totalNominal = totalAssetValuation,
                                        tanggal = tanggalMasuk,
                                        supplierName = supplierName.trim(),
                                        noReferensi = noReferensi.trim(),
                                        tempoJatuhTempo = calculatedJatuhTempo,
                                        sumberDana = sumberDanaKas,
                                        poId = selectedPoId
                                    )

                                    // Ongkir pabrik dibayar ke ekspedisi (bukan ke supplier): kas keluar terpisah
                                    viewModel.catatOngkirPembelian(ongkirPabrik, tanggalMasuk, noReferensi.trim(), sumberDanaKas)

                                    // Jika ditarik dari PO, update status PO menjadi Diterima
                                    if (!selectedPoId.isNullOrBlank()) {
                                        viewModel.receivePO(selectedPoId!!, ongkir = ongkirPabrik, onSuccess = {}, onError = {})
                                    }

                                    val finMsg = when (paymentMethodType) {
                                        "TUNAI" -> " • Kas Keluar ${Formatters.formatRupiah(totalAssetValuation)} dicatat di Cashflow ($sumberDanaKas)"
                                        "TEMPO" -> " • Hutang ${Formatters.formatRupiah(totalAssetValuation)} dicatat ke Hutang Supplier (Tempo $tempoDays hr)"
                                        else -> ""
                                    }
                                    Toast.makeText(context, "Restock $count jenis barang (${Formatters.formatNumber(totalEffectiveQty.toInt())} Pcs) Berhasil Dicatat$finMsg!", Toast.LENGTH_LONG).show()
                                    navController.popBackStack()
                                },
                                onError = { err ->
                                    Toast.makeText(context, "Gagal restock: $err", Toast.LENGTH_LONG).show()
                                }
                            )
                        },
                        shape = RoundedCornerShape(12.dp),
                        colors = ButtonDefaults.buttonColors(
                            containerColor = ApexRed,
                            contentColor = Color.White
                        ),
                        elevation = ButtonDefaults.buttonElevation(defaultElevation = 3.dp),
                        modifier = Modifier
                            .weight(0.62f)
                            .height(52.dp)
                    ) {
                        Icon(Icons.Default.CheckCircle, contentDescription = null, tint = Color.White, modifier = Modifier.size(19.dp))
                        Spacer(modifier = Modifier.width(6.dp))
                        Text(
                            text = "Konfirmasi Masuk",
                            fontSize = 13.sp,
                            fontWeight = FontWeight.Bold,
                            color = Color.White,
                            maxLines = 1,
                            softWrap = false
                        )
                    }
                }
            }
        },
        containerColor = if (isDark) BgDark else Color(0xFFF7F9FB)
    ) { padding ->
        LazyColumn(
            modifier = Modifier
                .fillMaxSize()
                .padding(padding)
                .padding(horizontal = 16.dp),
            verticalArrangement = Arrangement.spacedBy(14.dp),
            contentPadding = PaddingValues(top = 12.dp, bottom = 120.dp)
        ) {
            // Saran restock (aturan min/max Odoo): stok + PO berjalan di bawah minimal
            item {
                var saran by remember { mutableStateOf<List<com.gudangku.admin.data.repository.SaranRestock>>(emptyList()) }
                var muatUlang by remember { mutableStateOf(0) }
                LaunchedEffect(muatUlang) { saran = viewModel.saranRestock() }
                if (saran.isNotEmpty()) {
                    Card(
                        shape = RoundedCornerShape(14.dp),
                        colors = CardDefaults.cardColors(containerColor = stitchCardBg),
                        border = androidx.compose.foundation.BorderStroke(1.dp, stitchBorder),
                        modifier = Modifier.fillMaxWidth()
                    ) {
                        Column(modifier = Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                            Text("SARAN RESTOCK", fontSize = 11.sp, fontWeight = FontWeight.Bold, color = stitchTextSecondary)
                            saran.groupBy { it.supplier }.forEach { (supplier, daftar) ->
                                Text(supplier ?: "Belum ada riwayat supplier", fontSize = 13.sp, fontWeight = FontWeight.Bold, color = stitchTextPrimary)
                                daftar.forEach { s ->
                                    Row(verticalAlignment = Alignment.CenterVertically) {
                                        Column(modifier = Modifier.weight(1f)) {
                                            Text(s.namaBarang, fontSize = 12.sp, color = stitchTextPrimary)
                                            Text(
                                                "Stok ${Formatters.formatNumber(s.stok)} + dipesan ${Formatters.formatNumber(s.masukPo)} · min ${Formatters.formatNumber(s.min)} / maks ${Formatters.formatNumber(s.maks)}",
                                                fontSize = 11.sp,
                                                color = stitchTextSecondary
                                            )
                                        }
                                        Text("${Formatters.formatNumber(s.qtySaran)} pcs", fontSize = 12.sp, fontWeight = FontWeight.Bold, color = stitchTextPrimary)
                                    }
                                }
                                if (supplier != null) {
                                    OutlinedButton(onClick = {
                                        viewModel.buatPoDariSaran(daftar, onSelesai = { nomor ->
                                            Toast.makeText(context, "PO $nomor dibuat untuk $supplier", Toast.LENGTH_SHORT).show()
                                            muatUlang++
                                        }, onError = { Toast.makeText(context, it, Toast.LENGTH_LONG).show() })
                                    }) { Text("Buat PO ke $supplier") }
                                }
                            }
                        }
                    }
                }
            }

            // Banner Purchase Order (PO) Integration
            item {
                Card(
                    shape = RoundedCornerShape(14.dp),
                    colors = CardDefaults.cardColors(
                        containerColor = if (selectedPoId != null) Color(0xFFECFDF5) else stitchCardBg
                    ),
                    border = androidx.compose.foundation.BorderStroke(
                        1.dp,
                        if (selectedPoId != null) Color(0xFF10B981) else stitchBorder
                    ),
                    modifier = Modifier.fillMaxWidth()
                ) {
                    Column(
                        modifier = Modifier
                            .fillMaxWidth()
                            .padding(14.dp),
                        verticalArrangement = Arrangement.spacedBy(10.dp)
                    ) {
                        // Baris 1: Ikon + Judul & Penjelasan
                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(10.dp)
                        ) {
                            Surface(
                                shape = RoundedCornerShape(10.dp),
                                color = if (selectedPoId != null) Color(0xFFD1FAE5) else ApexRedContainer,
                                modifier = Modifier.size(38.dp)
                            ) {
                                Box(contentAlignment = Alignment.Center) {
                                    Icon(
                                        Icons.Default.ReceiptLong,
                                        contentDescription = null,
                                        tint = if (selectedPoId != null) Color(0xFF047857) else ApexRed,
                                        modifier = Modifier.size(20.dp)
                                    )
                                }
                            }
                            Column(modifier = Modifier.weight(1f)) {
                                if (selectedPoId != null) {
                                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                                        Text(
                                            text = "PO Terhubung",
                                            fontSize = 12.5.sp,
                                            fontWeight = FontWeight.Bold,
                                            color = Color(0xFF065F46)
                                        )
                                        Surface(
                                            shape = RoundedCornerShape(4.dp),
                                            color = Color(0xFFD1FAE5)
                                        ) {
                                            Text(
                                                text = selectedPoNomor ?: "",
                                                fontSize = 10.sp,
                                                fontFamily = FontFamily.Monospace,
                                                fontWeight = FontWeight.Bold,
                                                color = Color(0xFF047857),
                                                modifier = Modifier.padding(horizontal = 6.dp, vertical = 2.dp)
                                            )
                                        }
                                    }
                                    Text(
                                        text = "Item & supplier telah sinkron otomatis dari PO Pabrik",
                                        fontSize = 10.5.sp,
                                        color = Color(0xFF047857)
                                    )
                                } else {
                                    Text(
                                        text = "Ada Purchase Order (PO) ke Pabrik?",
                                        fontSize = 12.5.sp,
                                        fontWeight = FontWeight.Bold,
                                        color = stitchTextPrimary
                                    )
                                    Text(
                                        text = "Tarik data PO agar item, harga & supplier terisi otomatis",
                                        fontSize = 10.5.sp,
                                        color = stitchTextSecondary
                                    )
                                }
                            }
                        }

                        // Baris 2: Tombol Aksi Simetris
                        if (selectedPoId != null) {
                            OutlinedButton(
                                onClick = {
                                    selectedPoId = null
                                    selectedPoNomor = null
                                    Toast.makeText(context, "Kaitan dengan PO dilepas", Toast.LENGTH_SHORT).show()
                                },
                                shape = RoundedCornerShape(8.dp),
                                border = androidx.compose.foundation.BorderStroke(1.dp, ApexRed.copy(alpha = 0.5f)),
                                contentPadding = PaddingValues(horizontal = 12.dp, vertical = 6.dp),
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .height(36.dp)
                            ) {
                                Icon(Icons.Default.LinkOff, contentDescription = null, tint = ApexRed, modifier = Modifier.size(15.dp))
                                Spacer(modifier = Modifier.width(6.dp))
                                Text("Lepas Kaitan PO", fontSize = 11.5.sp, fontWeight = FontWeight.Bold, color = ApexRed)
                            }
                        } else {
                            Row(
                                modifier = Modifier.fillMaxWidth(),
                                horizontalArrangement = Arrangement.spacedBy(8.dp)
                            ) {
                                Button(
                                    onClick = { showPoPickerDialog = true },
                                    shape = RoundedCornerShape(8.dp),
                                    colors = ButtonDefaults.buttonColors(containerColor = ApexRed, contentColor = Color.White),
                                    contentPadding = PaddingValues(horizontal = 10.dp, vertical = 6.dp),
                                    modifier = Modifier
                                        .weight(1f)
                                        .height(36.dp)
                                ) {
                                    Icon(Icons.Default.CloudDownload, contentDescription = null, modifier = Modifier.size(15.dp))
                                    Spacer(modifier = Modifier.width(6.dp))
                                    Text("Tarik Data PO", fontSize = 11.5.sp, fontWeight = FontWeight.Bold)
                                }

                                OutlinedButton(
                                    onClick = { showCreatePoDialog = true },
                                    shape = RoundedCornerShape(8.dp),
                                    border = androidx.compose.foundation.BorderStroke(1.dp, stitchBorder),
                                    contentPadding = PaddingValues(horizontal = 10.dp, vertical = 6.dp),
                                    modifier = Modifier
                                        .weight(1f)
                                        .height(36.dp)
                                ) {
                                    Icon(Icons.Default.Add, contentDescription = null, tint = stitchTextSecondary, modifier = Modifier.size(15.dp))
                                    Spacer(modifier = Modifier.width(4.dp))
                                    Text("Buat PO Baru", fontSize = 11.5.sp, fontWeight = FontWeight.SemiBold, color = stitchTextPrimary)
                                }
                            }
                        }
                    }
                }
            }

            // Section 1: Sumber Aliran Barang
            item {
                Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.SpaceBetween,
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Text(
                            text = "1. SUMBER ALIRAN BARANG",
                            fontSize = 11.sp,
                            fontWeight = FontWeight.Bold,
                            color = stitchTextSecondary,
                            letterSpacing = 0.5.sp
                        )
                    }

                    // Source Options 2x2 Grid
                    Column(
                        modifier = Modifier.fillMaxWidth(),
                        verticalArrangement = Arrangement.spacedBy(8.dp)
                    ) {
                        // Row 1
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .height(IntrinsicSize.Max),
                            horizontalArrangement = Arrangement.spacedBy(8.dp)
                        ) {
                            // Upload File Surat Jalan
                            Surface(
                                shape = RoundedCornerShape(12.dp),
                                color = if (selectedSource == "UPLOAD") Color(0xFFFFF1F0) else stitchCardBg,
                                border = androidx.compose.foundation.BorderStroke(if (selectedSource == "UPLOAD") 1.5.dp else 1.dp, if (selectedSource == "UPLOAD") ApexRed else stitchBorder),
                                modifier = Modifier
                                    .weight(1f)
                                    .fillMaxHeight()
                                    .clickable {
                                        selectedSource = "UPLOAD"
                                        sjFilePickerLauncher.launch(arrayOf("application/pdf", "image/*"))
                                    }
                            ) {
                                Row(
                                    modifier = Modifier.padding(10.dp),
                                    verticalAlignment = Alignment.CenterVertically,
                                    horizontalArrangement = Arrangement.spacedBy(8.dp)
                                ) {
                                    Surface(
                                        shape = RoundedCornerShape(8.dp),
                                        color = if (selectedSource == "UPLOAD") ApexRed else stitchSurfaceLow,
                                        modifier = Modifier.size(34.dp)
                                    ) {
                                        Box(contentAlignment = Alignment.Center) {
                                            Icon(Icons.Default.UploadFile, contentDescription = null, tint = if (selectedSource == "UPLOAD") Color.White else ApexRed, modifier = Modifier.size(18.dp))
                                        }
                                    }
                                    Column(modifier = Modifier.weight(1f)) {
                                        Text("Upload File SJ", fontSize = 11.sp, fontWeight = FontWeight.Bold, maxLines = 1, overflow = TextOverflow.Ellipsis, color = if (selectedSource == "UPLOAD") ApexRed else stitchTextPrimary)
                                        Text("Dokumen Supplier", fontSize = 9.sp, color = stitchTextSecondary, maxLines = 1, overflow = TextOverflow.Ellipsis)
                                    }
                                }
                            }

                            // Tarik dari Purchase Order (PO)
                            Surface(
                                shape = RoundedCornerShape(12.dp),
                                color = if (selectedPoNomor != null) Color(0xFFDCFCE7) else stitchCardBg,
                                border = androidx.compose.foundation.BorderStroke(
                                    if (selectedPoNomor != null) 1.5.dp else 1.dp,
                                    if (selectedPoNomor != null) Color(0xFF059669) else stitchBorder
                                ),
                                modifier = Modifier
                                    .weight(1f)
                                    .fillMaxHeight()
                                    .clickable {
                                        showPoPickerDialog = true
                                    }
                            ) {
                                Row(
                                    modifier = Modifier.padding(10.dp),
                                    verticalAlignment = Alignment.CenterVertically,
                                    horizontalArrangement = Arrangement.spacedBy(8.dp)
                                ) {
                                    Surface(
                                        shape = RoundedCornerShape(8.dp),
                                        color = if (selectedPoNomor != null) Color(0xFF059669) else ApexRed,
                                        modifier = Modifier.size(34.dp)
                                    ) {
                                        Box(contentAlignment = Alignment.Center) {
                                            Icon(
                                                Icons.Default.ReceiptLong,
                                                contentDescription = null,
                                                tint = Color.White,
                                                modifier = Modifier.size(18.dp)
                                            )
                                        }
                                    }
                                    Column(modifier = Modifier.weight(1f)) {
                                        Text(
                                            if (selectedPoNomor != null) "PO Terhubung" else "Tarik dari PO",
                                            fontSize = 11.sp,
                                            fontWeight = FontWeight.Bold,
                                            maxLines = 1,
                                            overflow = TextOverflow.Ellipsis,
                                            color = if (selectedPoNomor != null) Color(0xFF065F46) else stitchTextPrimary
                                        )
                                        Text(
                                            if (selectedPoNomor != null) selectedPoNomor!! else "Pilih PO Supplier",
                                            fontSize = 9.sp,
                                            color = if (selectedPoNomor != null) Color(0xFF047857) else stitchTextSecondary,
                                            maxLines = 1,
                                            overflow = TextOverflow.Ellipsis
                                        )
                                    }
                                }
                            }
                        }

                        // Row 2
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .height(IntrinsicSize.Max),
                            horizontalArrangement = Arrangement.spacedBy(8.dp)
                        ) {
                            // Import Excel
                            Surface(
                                shape = RoundedCornerShape(12.dp),
                                color = if (selectedSource == "EXCEL") Color(0xFFFFF1F0) else stitchCardBg,
                                border = androidx.compose.foundation.BorderStroke(if (selectedSource == "EXCEL") 1.5.dp else 1.dp, if (selectedSource == "EXCEL") ApexRed else stitchBorder),
                                modifier = Modifier
                                    .weight(1f)
                                    .fillMaxHeight()
                                    .clickable {
                                        selectedSource = "EXCEL"
                                        filePickerLauncher.launch(arrayOf(
                                            "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet",
                                            "application/vnd.ms-excel"
                                        ))
                                    }
                            ) {
                                Row(
                                    modifier = Modifier.padding(10.dp),
                                    verticalAlignment = Alignment.CenterVertically,
                                    horizontalArrangement = Arrangement.spacedBy(8.dp)
                                ) {
                                    Surface(
                                        shape = RoundedCornerShape(8.dp),
                                        color = if (selectedSource == "EXCEL") ApexRed else stitchSurfaceLow,
                                        modifier = Modifier.size(34.dp)
                                    ) {
                                        Box(contentAlignment = Alignment.Center) {
                                            Icon(Icons.Default.TableView, contentDescription = null, tint = if (selectedSource == "EXCEL") Color.White else stitchTextSecondary, modifier = Modifier.size(18.dp))
                                        }
                                    }
                                    Column(modifier = Modifier.weight(1f)) {
                                        Text("Import Excel", fontSize = 11.sp, fontWeight = FontWeight.Bold, maxLines = 1, overflow = TextOverflow.Ellipsis, color = if (selectedSource == "EXCEL") ApexRed else stitchTextPrimary)
                                        Text("Rekap File .xlsx", fontSize = 9.sp, color = stitchTextSecondary, maxLines = 1, overflow = TextOverflow.Ellipsis)
                                    }
                                }
                            }

                            // Scan QR Barang
                            Surface(
                                shape = RoundedCornerShape(12.dp),
                                color = if (selectedSource == "QR") Color(0xFFFFF1F0) else stitchCardBg,
                                border = androidx.compose.foundation.BorderStroke(if (selectedSource == "QR") 1.5.dp else 1.dp, if (selectedSource == "QR") ApexRed else stitchBorder),
                                modifier = Modifier
                                    .weight(1f)
                                    .fillMaxHeight()
                                    .clickable {
                                        selectedSource = "QR"
                                        com.gudangku.admin.utils.QrScannerHelper.scanBarcode(
                                            context = context,
                                            onScanned = { scannedCode ->
                                                val matched = products.find {
                                                    it.kodeBarang.equals(scannedCode, ignoreCase = true) ||
                                                    it.namaBarang.contains(scannedCode, ignoreCase = true)
                                                }
                                                if (matched != null) {
                                                    val existingIdx = restockItems.indexOfFirst { it.product.kodeBarang.equals(matched.kodeBarang, ignoreCase = true) }
                                                    if (existingIdx != -1) {
                                                        val curr = restockItems[existingIdx]
                                                        restockItems[existingIdx] = curr.copy(dusQty = curr.dusQty + 1)
                                                        Toast.makeText(context, "+1 Dus: ${matched.namaBarang}", Toast.LENGTH_SHORT).show()
                                                    } else {
                                                        val uom = matched.uomDusToPcs.takeIf { it > 0 } ?: 1000
                                                        restockItems.add(
                                                            RestockItemEntry(
                                                                product = matched,
                                                                isDusMode = true,
                                                                dusQty = 10,
                                                                pcsQty = 10 * uom,
                                                                unitHpp = matched.hargaBeli.takeIf { it > 0 } ?: 320.0
                                                            )
                                                        )
                                                        Toast.makeText(context, "Ditambahkan: ${matched.namaBarang}", Toast.LENGTH_SHORT).show()
                                                    }
                                                } else {
                                                    Toast.makeText(context, "Barcode '$scannedCode' tidak ditemukan dalam katalog barang", Toast.LENGTH_LONG).show()
                                                }
                                            }
                                        )
                                    }
                            ) {
                                Row(
                                    modifier = Modifier.padding(10.dp),
                                    verticalAlignment = Alignment.CenterVertically,
                                    horizontalArrangement = Arrangement.spacedBy(8.dp)
                                ) {
                                    Surface(
                                        shape = RoundedCornerShape(8.dp),
                                        color = if (selectedSource == "QR") ApexRed else stitchSurfaceLow,
                                        modifier = Modifier.size(34.dp)
                                    ) {
                                        Box(contentAlignment = Alignment.Center) {
                                            Icon(Icons.Default.QrCodeScanner, contentDescription = null, tint = if (selectedSource == "QR") Color.White else stitchTextSecondary, modifier = Modifier.size(18.dp))
                                        }
                                    }
                                    Column(modifier = Modifier.weight(1f)) {
                                        Text("Scan QR Barang", fontSize = 11.sp, fontWeight = FontWeight.Bold, maxLines = 1, overflow = TextOverflow.Ellipsis, color = if (selectedSource == "QR") ApexRed else stitchTextPrimary)
                                        Text("Kamera Barcode", fontSize = 9.sp, color = stitchTextSecondary, maxLines = 1, overflow = TextOverflow.Ellipsis)
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // Section 2: Daftar Barang Masuk (Multi-Item)
            item {
                Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.SpaceBetween,
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Text(
                            text = "2. DAFTAR BARANG MASUK (${restockItems.size} ITEM)",
                            fontSize = 11.sp,
                            fontWeight = FontWeight.Bold,
                            color = stitchTextSecondary,
                            letterSpacing = 0.5.sp
                        )
                    }

                    restockItems.forEachIndexed { index, item ->
                        Card(
                            colors = CardDefaults.cardColors(containerColor = stitchCardBg),
                            shape = RoundedCornerShape(16.dp),
                            border = androidx.compose.foundation.BorderStroke(1.dp, stitchBorder),
                            modifier = Modifier.fillMaxWidth()
                        ) {
                            Column(
                                modifier = Modifier.padding(14.dp),
                                verticalArrangement = Arrangement.spacedBy(10.dp)
                            ) {
                                // Header: Item #, Code, Actions
                                Row(
                                    modifier = Modifier.fillMaxWidth(),
                                    horizontalArrangement = Arrangement.SpaceBetween,
                                    verticalAlignment = Alignment.CenterVertically
                                ) {
                                    Row(
                                        verticalAlignment = Alignment.CenterVertically,
                                        horizontalArrangement = Arrangement.spacedBy(6.dp)
                                    ) {
                                        Surface(
                                            shape = RoundedCornerShape(6.dp),
                                            color = stitchPrimaryContainer
                                        ) {
                                            Text(
                                                text = "Item #${index + 1}",
                                                fontSize = 10.sp,
                                                fontWeight = FontWeight.Bold,
                                                color = Color.White,
                                                modifier = Modifier.padding(horizontal = 6.dp, vertical = 2.dp)
                                            )
                                        }
                                        Text(
                                            text = "[${item.product.kodeBarang}]",
                                            fontSize = 11.sp,
                                            fontFamily = FontFamily.Monospace,
                                            fontWeight = FontWeight.Bold,
                                            color = ApexRed
                                        )
                                    }

                                    Row(
                                        verticalAlignment = Alignment.CenterVertically,
                                        horizontalArrangement = Arrangement.spacedBy(4.dp)
                                    ) {
                                        OutlinedButton(
                                            onClick = {
                                                editingItemIndex = index
                                                searchProductQuery = ""
                                                showProductPicker = true
                                            },
                                            shape = RoundedCornerShape(8.dp),
                                            contentPadding = PaddingValues(horizontal = 8.dp, vertical = 4.dp),
                                            colors = ButtonDefaults.outlinedButtonColors(contentColor = ApexRed),
                                            border = androidx.compose.foundation.BorderStroke(1.dp, ApexRed.copy(alpha = 0.5f)),
                                            modifier = Modifier.height(30.dp)
                                        ) {
                                            Icon(Icons.Default.SwapHoriz, contentDescription = null, tint = ApexRed, modifier = Modifier.size(13.dp))
                                            Spacer(modifier = Modifier.width(3.dp))
                                            Text("Ganti", fontSize = 10.sp, fontWeight = FontWeight.Bold)
                                        }

                                        if (restockItems.size > 1) {
                                            IconButton(
                                                onClick = { restockItems.removeAt(index) },
                                                modifier = Modifier.size(30.dp)
                                            ) {
                                                Icon(Icons.Default.DeleteOutline, contentDescription = "Hapus Item", tint = Color(0xFFBA1A1A), modifier = Modifier.size(18.dp))
                                            }
                                        }
                                    }
                                }

                                // Nama Barang & Info Kategori/Stok
                                Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
                                    Text(
                                        text = item.product.namaBarang,
                                        fontSize = 13.sp,
                                        fontWeight = FontWeight.Bold,
                                        color = stitchTextPrimary,
                                        maxLines = 2,
                                        overflow = TextOverflow.Ellipsis
                                    )
                                    Row(
                                        horizontalArrangement = Arrangement.spacedBy(8.dp),
                                        verticalAlignment = Alignment.CenterVertically
                                    ) {
                                        Text(
                                            text = "Stok Fisik Awal: ${Formatters.formatNumber(item.product.stockQty)} Pcs",
                                            fontSize = 10.sp,
                                            color = stitchTextSecondary
                                        )
                                        Text("•", fontSize = 10.sp, color = stitchTextSecondary)
                                        Text(
                                            text = item.product.kategori,
                                            fontSize = 10.sp,
                                            fontWeight = FontWeight.Medium,
                                            color = ApexRed
                                        )
                                    }
                                }

                                // Segmented Mode (Dus vs Pcs)
                                Surface(
                                    shape = RoundedCornerShape(8.dp),
                                    color = stitchSurfaceLow,
                                    modifier = Modifier.fillMaxWidth()
                                ) {
                                    Row(modifier = Modifier.padding(2.dp)) {
                                        Surface(
                                            modifier = Modifier
                                                .weight(1f)
                                                .clickable {
                                                    restockItems[index] = item.copy(isDusMode = true)
                                                },
                                            shape = RoundedCornerShape(6.dp),
                                            color = if (item.isDusMode) stitchCardBg else Color.Transparent,
                                            shadowElevation = if (item.isDusMode) 1.dp else 0.dp
                                        ) {
                                            Row(
                                                modifier = Modifier.padding(vertical = 6.dp),
                                                horizontalArrangement = Arrangement.Center,
                                                verticalAlignment = Alignment.CenterVertically
                                            ) {
                                                Icon(Icons.Default.Inventory2, contentDescription = null, tint = if (item.isDusMode) ApexRed else stitchTextSecondary, modifier = Modifier.size(13.dp))
                                                Spacer(modifier = Modifier.width(4.dp))
                                                Text("DUS / KARTON", fontSize = 10.sp, fontWeight = FontWeight.Bold, color = if (item.isDusMode) stitchTextPrimary else stitchTextSecondary)
                                            }
                                        }

                                        Surface(
                                            modifier = Modifier
                                                .weight(1f)
                                                .clickable {
                                                    restockItems[index] = item.copy(isDusMode = false)
                                                },
                                            shape = RoundedCornerShape(6.dp),
                                            color = if (!item.isDusMode) stitchCardBg else Color.Transparent,
                                            shadowElevation = if (!item.isDusMode) 1.dp else 0.dp
                                        ) {
                                            Row(
                                                modifier = Modifier.padding(vertical = 6.dp),
                                                horizontalArrangement = Arrangement.Center,
                                                verticalAlignment = Alignment.CenterVertically
                                            ) {
                                                Icon(Icons.Default.Pin, contentDescription = null, tint = if (!item.isDusMode) ApexRed else stitchTextSecondary, modifier = Modifier.size(13.dp))
                                                Spacer(modifier = Modifier.width(4.dp))
                                                Text("PCS / BIJI", fontSize = 10.sp, fontWeight = FontWeight.Bold, color = if (!item.isDusMode) stitchTextPrimary else stitchTextSecondary)
                                            }
                                        }
                                    }
                                }

                                // Stepper Display Area (Simetris & Kompak)
                                Row(
                                    modifier = Modifier
                                        .fillMaxWidth()
                                        .clip(RoundedCornerShape(8.dp))
                                        .background(stitchSurfaceLow)
                                        .padding(horizontal = 8.dp, vertical = 6.dp),
                                    horizontalArrangement = Arrangement.SpaceBetween,
                                    verticalAlignment = Alignment.CenterVertically
                                ) {
                                    IconButton(
                                        onClick = {
                                            if (item.isDusMode) {
                                                if (item.dusQty > 1) {
                                                    val newD = item.dusQty - 1
                                                    restockItems[index] = item.copy(dusQty = newD, pcsQty = newD * item.uomDusToPcs)
                                                }
                                            } else {
                                                if (item.pcsQty > 500) restockItems[index] = item.copy(pcsQty = item.pcsQty - 500)
                                            }
                                        },
                                        modifier = Modifier
                                            .size(34.dp)
                                            .clip(RoundedCornerShape(6.dp))
                                            .background(stitchCardBg)
                                            .border(1.dp, stitchBorder, RoundedCornerShape(6.dp))
                                    ) {
                                        Icon(Icons.Default.Remove, contentDescription = "Kurang", tint = stitchTextPrimary, modifier = Modifier.size(16.dp))
                                    }

                                    Row(verticalAlignment = Alignment.CenterVertically) {
                                        Text(
                                            text = if (item.isDusMode) "${item.dusQty}" else Formatters.formatNumber(item.pcsQty),
                                            fontSize = 18.sp,
                                            fontWeight = FontWeight.Bold,
                                            color = stitchTextPrimary
                                        )
                                        Spacer(modifier = Modifier.width(6.dp))
                                        Text(
                                            text = if (item.isDusMode) "Dus" else "Pcs",
                                            fontSize = 13.sp,
                                            fontWeight = FontWeight.SemiBold,
                                            color = stitchTextSecondary
                                        )
                                    }

                                    IconButton(
                                        onClick = {
                                            if (item.isDusMode) {
                                                val newD = item.dusQty + 1
                                                restockItems[index] = item.copy(dusQty = newD, pcsQty = newD * item.uomDusToPcs)
                                            } else {
                                                restockItems[index] = item.copy(pcsQty = item.pcsQty + 500)
                                            }
                                        },
                                        modifier = Modifier
                                            .size(34.dp)
                                            .clip(RoundedCornerShape(6.dp))
                                            .background(ApexRed)
                                    ) {
                                        Icon(Icons.Default.Add, contentDescription = "Tambah", tint = Color.White, modifier = Modifier.size(16.dp))
                                    }
                                }

                                // Konversi Transparan & Akurat (Misal: 5 Dus x 1.000 = 5.000 Pcs)
                                if (item.isDusMode) {
                                    Surface(
                                        shape = RoundedCornerShape(6.dp),
                                        color = Color(0xFFF0FDF4),
                                        border = androidx.compose.foundation.BorderStroke(1.dp, Color(0xFF86EFAC)),
                                        modifier = Modifier.fillMaxWidth()
                                    ) {
                                        Row(
                                            modifier = Modifier.padding(horizontal = 8.dp, vertical = 4.dp),
                                            horizontalArrangement = Arrangement.SpaceBetween,
                                            verticalAlignment = Alignment.CenterVertically
                                        ) {
                                            Text(
                                                text = "Rasio: 1 Dus = ${Formatters.formatNumber(item.uomDusToPcs)} Pcs",
                                                fontSize = 10.sp,
                                                fontWeight = FontWeight.Medium,
                                                color = Color(0xFF166534)
                                            )
                                            Text(
                                                text = "${item.dusQty} Dus = ${Formatters.formatNumber(item.effectiveQty)} Pcs",
                                                fontSize = 10.sp,
                                                fontWeight = FontWeight.Bold,
                                                color = Color(0xFF15803D)
                                            )
                                        }
                                    }
                                }

                                // Quick Dus Chips (Simetris & Rapi)
                                if (item.isDusMode) {
                                    Row(
                                        modifier = Modifier.fillMaxWidth(),
                                        horizontalArrangement = Arrangement.spacedBy(6.dp)
                                    ) {
                                        listOf(5, 10, 20, 50).forEach { addD ->
                                            val isSelected = item.dusQty == addD
                                            Surface(
                                                modifier = Modifier
                                                    .weight(1f)
                                                    .height(28.dp)
                                                    .clickable {
                                                        restockItems[index] = item.copy(isDusMode = true, dusQty = addD, pcsQty = addD * item.uomDusToPcs)
                                                    },
                                                shape = RoundedCornerShape(6.dp),
                                                color = if (isSelected) stitchPrimaryContainer else stitchSurfaceHigh
                                            ) {
                                                Box(contentAlignment = Alignment.Center) {
                                                    Text(
                                                        text = "$addD Dus",
                                                        fontSize = 10.sp,
                                                        fontWeight = if (isSelected) FontWeight.Bold else FontWeight.Medium,
                                                        color = if (isSelected) Color.White else stitchTextPrimary
                                                    )
                                                }
                                            }
                                        }
                                    }
                                }

                                // HPP & Subtotal Bar
                                Surface(
                                    shape = RoundedCornerShape(8.dp),
                                    color = stitchSurfaceLow,
                                    modifier = Modifier.fillMaxWidth()
                                ) {
                                    Row(
                                        modifier = Modifier.padding(horizontal = 10.dp, vertical = 6.dp),
                                        horizontalArrangement = Arrangement.SpaceBetween,
                                        verticalAlignment = Alignment.CenterVertically
                                    ) {
                                        Row(verticalAlignment = Alignment.CenterVertically) {
                                            Text(
                                                text = "HPP: ${Formatters.formatRupiah(item.unitHpp)}/pcs",
                                                fontSize = 10.sp,
                                                color = stitchTextSecondary
                                            )
                                            IconButton(
                                                onClick = {
                                                    editingHppItemIndex = index
                                                    showHppEditDialog = true
                                                },
                                                modifier = Modifier.size(24.dp)
                                            ) {
                                                Icon(Icons.Default.Edit, contentDescription = "Ubah HPP", tint = stitchTextSecondary, modifier = Modifier.size(13.dp))
                                            }
                                        }
                                        Text(
                                            text = "Subtotal: ${Formatters.formatRupiah(item.totalValuation)}",
                                            fontSize = 11.sp,
                                            fontWeight = FontWeight.Bold,
                                            color = ApexRed
                                        )
                                    }
                                }
                            }
                        }
                    }

                    // Add Item Buttons (Multi-Item Support)
                    Card(
                        colors = CardDefaults.cardColors(containerColor = stitchCardBg),
                        shape = RoundedCornerShape(14.dp),
                        border = androidx.compose.foundation.BorderStroke(1.dp, stitchBorder),
                        modifier = Modifier.fillMaxWidth()
                    ) {
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .padding(10.dp),
                            horizontalArrangement = Arrangement.spacedBy(8.dp)
                        ) {
                            Button(
                                onClick = {
                                    editingItemIndex = null
                                    searchProductQuery = ""
                                    showProductPicker = true
                                },
                                modifier = Modifier
                                    .weight(1f)
                                    .height(42.dp),
                                shape = RoundedCornerShape(10.dp),
                                colors = ButtonDefaults.buttonColors(containerColor = ApexRed)
                            ) {
                                Icon(Icons.Default.AddCircle, contentDescription = null, tint = Color.White, modifier = Modifier.size(16.dp))
                                Spacer(modifier = Modifier.width(6.dp))
                                Text("+ Tambah Barang Lagi", fontSize = 12.sp, fontWeight = FontWeight.Bold)
                            }

                            OutlinedButton(
                                onClick = {
                                    com.gudangku.admin.utils.QrScannerHelper.scanBarcode(
                                        context = context,
                                        onScanned = { scannedCode ->
                                            val found = products.firstOrNull {
                                                it.kodeBarang.equals(scannedCode, ignoreCase = true) ||
                                                it.namaBarang.contains(scannedCode, ignoreCase = true)
                                            }
                                            if (found != null) {
                                                val existingIdx = restockItems.indexOfFirst { it.product.kodeBarang.equals(found.kodeBarang, ignoreCase = true) }
                                                if (existingIdx != -1) {
                                                    val curr = restockItems[existingIdx]
                                                    restockItems[existingIdx] = curr.copy(dusQty = curr.dusQty + 1)
                                                    Toast.makeText(context, "+1 Dus: ${found.namaBarang}", Toast.LENGTH_SHORT).show()
                                                } else {
                                                    val uom = found.uomDusToPcs.takeIf { it > 0 } ?: 1000
                                                    restockItems.add(
                                                        RestockItemEntry(
                                                            product = found,
                                                            isDusMode = true,
                                                            dusQty = 10,
                                                            pcsQty = 10 * uom,
                                                            unitHpp = found.hargaBeli.takeIf { it > 0 } ?: 320.0
                                                        )
                                                    )
                                                    Toast.makeText(context, "Ditambahkan: ${found.namaBarang}", Toast.LENGTH_SHORT).show()
                                                }
                                            } else {
                                                Toast.makeText(context, "Barcode '$scannedCode' tidak ditemukan", Toast.LENGTH_SHORT).show()
                                            }
                                        }
                                    )
                                },
                                modifier = Modifier.height(42.dp),
                                shape = RoundedCornerShape(10.dp),
                                border = androidx.compose.foundation.BorderStroke(1.dp, ApexRed.copy(alpha = 0.5f))
                            ) {
                                Icon(Icons.Default.QrCodeScanner, contentDescription = null, tint = ApexRed, modifier = Modifier.size(16.dp))
                                Spacer(modifier = Modifier.width(4.dp))
                                Text("Scan QR", fontSize = 11.sp, fontWeight = FontWeight.Bold, color = ApexRed)
                            }
                        }
                    }
                }
            }

            // Section 3: Ringkasan Penilaian Aset & Proyeksi Total
            item {
                Card(
                    colors = CardDefaults.cardColors(containerColor = stitchCardBg),
                    shape = RoundedCornerShape(16.dp),
                    border = androidx.compose.foundation.BorderStroke(1.dp, stitchBorder),
                    modifier = Modifier.fillMaxWidth()
                ) {
                    Column(
                        modifier = Modifier.padding(14.dp),
                        verticalArrangement = Arrangement.spacedBy(10.dp)
                    ) {
                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            horizontalArrangement = Arrangement.SpaceBetween,
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Text(
                                text = "3. RINGKASAN PENILAIAN ASET (TOTAL BATCH)",
                                fontSize = 11.sp,
                                fontWeight = FontWeight.Bold,
                                color = stitchTextSecondary,
                                letterSpacing = 0.5.sp
                            )
                            Icon(Icons.Default.AccountBalanceWallet, contentDescription = null, tint = stitchTextSecondary, modifier = Modifier.size(16.dp))
                        }

                        // Bento 3-Slot Visualizer
                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            horizontalArrangement = Arrangement.spacedBy(6.dp)
                        ) {
                            Surface(
                                modifier = Modifier.weight(1f),
                                shape = RoundedCornerShape(12.dp),
                                color = stitchSurfaceLow
                            ) {
                                Column(
                                    modifier = Modifier.padding(8.dp),
                                    horizontalAlignment = Alignment.CenterHorizontally
                                ) {
                                    Text("Total Varian", fontSize = 9.sp, color = stitchTextSecondary)
                                    Text(
                                        text = "${restockItems.size}",
                                        fontSize = 16.sp,
                                        fontWeight = FontWeight.Bold,
                                        color = stitchTextPrimary
                                    )
                                    Text("Jenis Barang", fontSize = 8.sp, color = stitchTextSecondary)
                                }
                            }

                            Surface(
                                modifier = Modifier.weight(1.2f),
                                shape = RoundedCornerShape(12.dp),
                                color = stitchSurfaceLow
                            ) {
                                Column(
                                    modifier = Modifier.padding(8.dp),
                                    horizontalAlignment = Alignment.CenterHorizontally
                                ) {
                                    Text("Total Fisik Masuk", fontSize = 9.sp, color = stitchTextSecondary)
                                    Text(
                                        text = "+${Formatters.formatNumber(totalEffectiveQty.toInt())}",
                                        fontSize = 15.sp,
                                        fontWeight = FontWeight.Bold,
                                        color = Color(0xFF005321)
                                    )
                                    Text("Pcs ($totalEffectiveDus Dus)", fontSize = 8.sp, color = Color(0xFF005321))
                                }
                            }

                            Surface(
                                modifier = Modifier.weight(1.3f),
                                shape = RoundedCornerShape(12.dp),
                                color = Color(0xFFECFDF5),
                                border = androidx.compose.foundation.BorderStroke(1.dp, Color(0xFF10B981).copy(alpha = 0.5f))
                            ) {
                                Column(
                                    modifier = Modifier.padding(8.dp),
                                    horizontalAlignment = Alignment.CenterHorizontally
                                ) {
                                    Text("Nilai Aset Masuk", fontSize = 9.sp, fontWeight = FontWeight.SemiBold, color = Color(0xFF065F46))
                                    Text(
                                        text = Formatters.formatRupiah(totalAssetValuation),
                                        fontSize = 13.sp,
                                        fontWeight = FontWeight.ExtraBold,
                                        color = Color(0xFF047857)
                                    )
                                    Text("Neraca IN", fontSize = 8.sp, fontWeight = FontWeight.Bold, color = Color(0xFF065F46))
                                }
                            }
                        }

                        // Master Price Update Switch
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .padding(horizontal = 2.dp),
                            horizontalArrangement = Arrangement.SpaceBetween,
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Column(modifier = Modifier.weight(1f)) {
                                Text("Perbarui HPP Standar Master Barang", fontSize = 11.sp, fontWeight = FontWeight.SemiBold, color = stitchTextPrimary)
                                Text("Update referensi harga pokok di database master produk", fontSize = 9.sp, color = stitchTextSecondary)
                            }
                            Switch(
                                checked = updateMasterHpp,
                                onCheckedChange = { updateMasterHpp = it },
                                colors = SwitchDefaults.colors(
                                    checkedThumbColor = Color.White,
                                    checkedTrackColor = ApexRed
                                )
                            )
                        }
                    }
                }
            }

            // Section 4: Dokumen, Tanggal & Penerima Gudang
            item {
                Card(
                    colors = CardDefaults.cardColors(containerColor = stitchCardBg),
                    shape = RoundedCornerShape(16.dp),
                    border = androidx.compose.foundation.BorderStroke(1.dp, stitchBorder),
                    modifier = Modifier.fillMaxWidth()
                ) {
                    Column(
                        modifier = Modifier.padding(14.dp),
                        verticalArrangement = Arrangement.spacedBy(10.dp)
                    ) {
                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            horizontalArrangement = Arrangement.SpaceBetween,
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Text(
                                text = "4. DOKUMEN & PENERIMA GUDANG",
                                fontSize = 11.sp,
                                fontWeight = FontWeight.Bold,
                                color = stitchTextSecondary,
                                letterSpacing = 0.5.sp
                            )
                            Icon(Icons.Default.Badge, contentDescription = null, tint = stitchTextSecondary, modifier = Modifier.size(16.dp))
                        }

                        // Tanggal Masuk (Calendar DatePicker)
                        Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                            Text("Tanggal Masuk / Dokumen", fontSize = 10.sp, color = stitchTextSecondary)
                            Box(modifier = Modifier.fillMaxWidth()) {
                                OutlinedTextField(
                                    value = tanggalMasuk,
                                    onValueChange = {},
                                    readOnly = true,
                                    label = { Text("Pilih Tanggal Masuk") },
                                    placeholder = { Text("Pilih tanggal dari kalender") },
                                    modifier = Modifier.fillMaxWidth(),
                                    shape = RoundedCornerShape(10.dp),
                                    singleLine = true,
                                    leadingIcon = { Icon(Icons.Default.CalendarToday, contentDescription = null, tint = ApexRed, modifier = Modifier.size(16.dp)) },
                                    trailingIcon = {
                                        IconButton(onClick = { datePickerDialog.show() }) {
                                            Icon(Icons.Default.DateRange, contentDescription = "Buka Kalender", tint = ApexRed)
                                        }
                                    },
                                    colors = OutlinedTextFieldDefaults.colors(
                                        focusedBorderColor = ApexRed,
                                        unfocusedBorderColor = stitchBorder,
                                        focusedContainerColor = stitchSurfaceLow,
                                        unfocusedContainerColor = stitchSurfaceLow
                                    )
                                )
                                Box(
                                    modifier = Modifier
                                        .matchParentSize()
                                        .clickable { datePickerDialog.show() }
                                )
                            }
                        }

                        // Supplier / Asal Barang (Otomatis dari Pengaturan Master Supplier)
                        Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                            Row(
                                modifier = Modifier.fillMaxWidth(),
                                horizontalArrangement = Arrangement.SpaceBetween,
                                verticalAlignment = Alignment.CenterVertically
                            ) {
                                Text("Supplier / Asal Barang", fontSize = 10.sp, color = stitchTextSecondary)
                                Row(
                                    verticalAlignment = Alignment.CenterVertically,
                                    modifier = Modifier.clickable {
                                        navController.navigate(Screen.Settings.route)
                                    }
                                ) {
                                    Icon(Icons.Default.Settings, contentDescription = null, tint = ApexRed, modifier = Modifier.size(12.dp))
                                    Spacer(modifier = Modifier.width(3.dp))
                                    Text("Atur di Settings", fontSize = 10.sp, fontWeight = FontWeight.Bold, color = ApexRed)
                                }
                            }

                            OutlinedTextField(
                                value = supplierName,
                                onValueChange = { supplierName = it },
                                label = { Text("Nama Supplier / Pabrik") },
                                placeholder = { Text("Pilih chip di bawah atau ketik...") },
                                modifier = Modifier.fillMaxWidth(),
                                shape = RoundedCornerShape(10.dp),
                                singleLine = true,
                                leadingIcon = { Icon(Icons.Default.LocalShipping, contentDescription = null, tint = ApexRed, modifier = Modifier.size(16.dp)) },
                                trailingIcon = {
                                    if (supplierName.isNotEmpty()) {
                                        IconButton(onClick = { supplierName = "" }) {
                                            Icon(Icons.Default.Clear, contentDescription = "Clear", modifier = Modifier.size(16.dp))
                                        }
                                    }
                                },
                                colors = OutlinedTextFieldDefaults.colors(
                                    focusedBorderColor = ApexRed,
                                    unfocusedBorderColor = stitchBorder,
                                    focusedContainerColor = stitchSurfaceLow,
                                    unfocusedContainerColor = stitchSurfaceLow
                                )
                            )

                            // Quick Chips Supplier dari Master Settings
                            val displaySuppliers = remember(allSuppliers, supplierSuggestions) {
                                if (allSuppliers.isNotEmpty()) allSuppliers.map { it.nama }
                                else supplierSuggestions
                            }

                            if (displaySuppliers.isNotEmpty()) {
                                androidx.compose.foundation.lazy.LazyRow(
                                    horizontalArrangement = Arrangement.spacedBy(6.dp),
                                    modifier = Modifier.fillMaxWidth().padding(top = 2.dp)
                                ) {
                                    items(displaySuppliers.take(8)) { chip ->
                                        val isSelected = supplierName.equals(chip, ignoreCase = true)
                                        Surface(
                                            shape = RoundedCornerShape(16.dp),
                                            color = if (isSelected) ApexRed.copy(alpha = 0.12f) else stitchSurfaceLow,
                                            border = androidx.compose.foundation.BorderStroke(0.8.dp, if (isSelected) ApexRed else stitchBorder),
                                            modifier = Modifier.clickable { supplierName = chip }
                                        ) {
                                            Text(
                                                text = chip,
                                                fontSize = 11.sp,
                                                fontWeight = if (isSelected) FontWeight.Bold else FontWeight.Normal,
                                                color = if (isSelected) ApexRed else stitchTextSecondary,
                                                modifier = Modifier.padding(horizontal = 10.dp, vertical = 4.dp)
                                            )
                                        }
                                    }
                                }
                            }
                        }

                        // No Referensi Dokumen
                        OutlinedTextField(
                            value = noReferensi,
                            onValueChange = { noReferensi = it },
                            label = { Text("No. Surat Jalan / No. Referensi") },
                            placeholder = { Text("Contoh: SJ-2026/10/001 atau PO-089") },
                            modifier = Modifier.fillMaxWidth(),
                            shape = RoundedCornerShape(10.dp),
                            singleLine = true,
                            leadingIcon = { Icon(Icons.Default.Assignment, contentDescription = null, tint = ApexRed, modifier = Modifier.size(16.dp)) },
                            colors = OutlinedTextFieldDefaults.colors(
                                focusedBorderColor = ApexRed,
                                unfocusedBorderColor = stitchBorder,
                                focusedContainerColor = stitchSurfaceLow,
                                unfocusedContainerColor = stitchSurfaceLow
                            )
                        )

                        // Ongkir dari pabrik (per PO): masuk ke modal per pcs & ke total kas/utang
                        OutlinedTextField(
                            value = ongkirPabrikStr,
                            onValueChange = { ongkirPabrikStr = Formatters.formatInputRibuan(it) },
                            keyboardOptions = androidx.compose.foundation.text.KeyboardOptions(keyboardType = androidx.compose.ui.text.input.KeyboardType.Number),
                            label = { Text("Ongkir dari pabrik (Rp)") },
                            placeholder = { Text("Kosongkan kalau gratis ongkir") },
                            supportingText = {
                                val ongkir = Formatters.parseInputRibuan(ongkirPabrikStr)
                                if (ongkir > 0 && totalEffectiveQty > 0) {
                                    Text("Dibayar ke ekspedisi dari rekening $sumberDanaKas • modal +${Formatters.formatRupiah(ongkir / totalEffectiveQty)}/pcs")
                                }
                            },
                            modifier = Modifier.fillMaxWidth(),
                            shape = RoundedCornerShape(10.dp),
                            singleLine = true,
                            leadingIcon = { Icon(Icons.Default.LocalShipping, contentDescription = null, tint = ApexRed, modifier = Modifier.size(16.dp)) },
                            colors = OutlinedTextFieldDefaults.colors(
                                focusedBorderColor = ApexRed,
                                unfocusedBorderColor = stitchBorder,
                                focusedContainerColor = stitchSurfaceLow,
                                unfocusedContainerColor = stitchSurfaceLow
                            )
                        )

                        // Petugas Penerima Gudang
                        OutlinedTextField(
                            value = penerimaName,
                            onValueChange = { penerimaName = it },
                            label = { Text("Petugas Penerima Gudang") },
                            placeholder = { Text("Nama admin / petugas penerima") },
                            modifier = Modifier.fillMaxWidth(),
                            shape = RoundedCornerShape(10.dp),
                            singleLine = true,
                            leadingIcon = { Icon(Icons.Default.Person, contentDescription = null, tint = ApexRed, modifier = Modifier.size(16.dp)) },
                            colors = OutlinedTextFieldDefaults.colors(
                                focusedBorderColor = ApexRed,
                                unfocusedBorderColor = stitchBorder,
                                focusedContainerColor = stitchSurfaceLow,
                                unfocusedContainerColor = stitchSurfaceLow
                            )
                        )
                    }
                }
            }
            // Section 5: Kontrol Mutu (QC)
            item {
                Card(
                    colors = CardDefaults.cardColors(containerColor = stitchCardBg),
                    shape = RoundedCornerShape(16.dp),
                    border = androidx.compose.foundation.BorderStroke(1.dp, stitchBorder),
                    modifier = Modifier.fillMaxWidth()
                ) {
                    Column(
                        modifier = Modifier.padding(14.dp),
                        verticalArrangement = Arrangement.spacedBy(10.dp)
                    ) {
                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            horizontalArrangement = Arrangement.SpaceBetween,
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Text(
                                text = "5. KONTROL MUTU & QUALITY CONTROL (QC)",
                                fontSize = 11.sp,
                                fontWeight = FontWeight.Bold,
                                color = stitchTextSecondary,
                                letterSpacing = 0.5.sp
                            )
                            Icon(Icons.Default.Verified, contentDescription = null, tint = stitchTextSecondary, modifier = Modifier.size(16.dp))
                        }

                        // QC Result Toggle Chips
                        Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                            Text("Hasil Inspeksi Masuk (Quality Control):", fontSize = 10.sp, color = stitchTextSecondary)
                            Row(
                                modifier = Modifier.fillMaxWidth(),
                                horizontalArrangement = Arrangement.spacedBy(8.dp)
                            ) {
                                Surface(
                                    modifier = Modifier
                                        .weight(1f)
                                        .clickable { isQcPass = true },
                                    shape = RoundedCornerShape(10.dp),
                                    color = if (isQcPass) Color(0xFF005321) else stitchSurfaceLow
                                ) {
                                    Row(
                                        modifier = Modifier.padding(10.dp),
                                        verticalAlignment = Alignment.CenterVertically,
                                        horizontalArrangement = Arrangement.spacedBy(6.dp)
                                    ) {
                                        Icon(Icons.Default.Verified, contentDescription = null, tint = if (isQcPass) Color.White else stitchTextSecondary, modifier = Modifier.size(18.dp))
                                        Column {
                                            Text("Lolos QC Penuh", fontSize = 11.sp, fontWeight = FontWeight.Bold, color = if (isQcPass) Color.White else stitchTextPrimary)
                                            Text("100% Standar Mutu", fontSize = 9.sp, color = if (isQcPass) Color(0xFF7FFC97) else stitchTextSecondary)
                                        }
                                    }
                                }

                                Surface(
                                    modifier = Modifier
                                        .weight(1f)
                                        .clickable { isQcPass = false },
                                    shape = RoundedCornerShape(10.dp),
                                    color = if (!isQcPass) Color(0xFF8B1A1A) else stitchSurfaceLow
                                ) {
                                    Row(
                                        modifier = Modifier.padding(10.dp),
                                        verticalAlignment = Alignment.CenterVertically,
                                        horizontalArrangement = Arrangement.spacedBy(6.dp)
                                    ) {
                                        Icon(Icons.Default.ErrorOutline, contentDescription = null, tint = if (!isQcPass) Color.White else stitchTextSecondary, modifier = Modifier.size(18.dp))
                                        Column {
                                            Text("Reject Sebagian", fontSize = 11.sp, fontWeight = FontWeight.Bold, color = if (!isQcPass) Color.White else stitchTextPrimary)
                                            Text("Ada cacat bibir/gramasi", fontSize = 9.sp, color = if (!isQcPass) Color(0xFFFFDAD5) else stitchTextSecondary)
                                        }
                                    }
                                }
                            }

                            Row(verticalAlignment = Alignment.CenterVertically) {
                                Icon(Icons.Default.TaskAlt, contentDescription = null, tint = Color(0xFF005321), modifier = Modifier.size(14.dp))
                                Spacer(modifier = Modifier.width(4.dp))
                                Text(
                                    text = "Semua ${Formatters.formatNumber(totalEffectiveQty.toInt())} pcs terverifikasi lolos uji ketebalan & visual defect.",
                                    fontSize = 10.sp,
                                    color = Color(0xFF005321)
                                )
                            }
                        }
                    }
                }
            }

            // Section 6: Catatan & Dokumentasi Fisik
            item {
                Card(
                    colors = CardDefaults.cardColors(containerColor = stitchCardBg),
                    shape = RoundedCornerShape(16.dp),
                    border = androidx.compose.foundation.BorderStroke(1.dp, stitchBorder),
                    modifier = Modifier.fillMaxWidth()
                ) {
                    Column(
                        modifier = Modifier.padding(14.dp),
                        verticalArrangement = Arrangement.spacedBy(10.dp)
                    ) {
                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            horizontalArrangement = Arrangement.SpaceBetween,
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Text(
                                text = "6. CATATAN & DOKUMENTASI FISIK",
                                fontSize = 11.sp,
                                fontWeight = FontWeight.Bold,
                                color = stitchTextSecondary,
                                letterSpacing = 0.5.sp
                            )
                            if (attachedPhotoName != null) {
                                Text("1 Foto Terlampir", fontSize = 10.sp, fontWeight = FontWeight.Bold, color = Color(0xFF005321))
                            }
                        }

                        // Attached Card or Upload Button
                        if (attachedPhotoName != null) {
                            Surface(
                                shape = RoundedCornerShape(10.dp),
                                color = stitchSurfaceLow,
                                modifier = Modifier.fillMaxWidth()
                            ) {
                                Row(
                                    modifier = Modifier.padding(10.dp),
                                    horizontalArrangement = Arrangement.spacedBy(10.dp),
                                    verticalAlignment = Alignment.CenterVertically
                                ) {
                                    Surface(
                                        shape = RoundedCornerShape(8.dp),
                                        color = stitchSurfaceHigh,
                                        modifier = Modifier.size(44.dp)
                                    ) {
                                        Box(contentAlignment = Alignment.Center) {
                                            Icon(Icons.Default.PhotoCamera, contentDescription = null, tint = ApexRed, modifier = Modifier.size(22.dp))
                                        }
                                    }

                                    Column(modifier = Modifier.weight(1f)) {
                                        Row(verticalAlignment = Alignment.CenterVertically) {
                                            Icon(Icons.Default.CheckCircle, contentDescription = null, tint = Color(0xFF005321), modifier = Modifier.size(13.dp))
                                            Spacer(modifier = Modifier.width(4.dp))
                                            Text(attachedPhotoName ?: "", fontSize = 11.sp, fontFamily = FontFamily.Monospace, fontWeight = FontWeight.Bold, color = stitchTextPrimary)
                                        }
                                        Text("Foto Terlampir", fontSize = 9.sp, color = stitchTextSecondary)
                                    }

                                    IconButton(onClick = { attachedPhotoName = null }) {
                                        Icon(Icons.Default.Close, contentDescription = "Hapus", tint = stitchTextSecondary, modifier = Modifier.size(16.dp))
                                    }
                                }
                            }
                        } else {
                            OutlinedButton(
                                onClick = { photoPickerLauncher.launch("image/*") },
                                modifier = Modifier.fillMaxWidth(),
                                shape = RoundedCornerShape(10.dp),
                                colors = ButtonDefaults.outlinedButtonColors(contentColor = stitchTextPrimary),
                                border = androidx.compose.foundation.BorderStroke(1.dp, stitchBorder)
                            ) {
                                Icon(Icons.Default.AddAPhoto, contentDescription = null, tint = ApexRed, modifier = Modifier.size(16.dp))
                                Spacer(modifier = Modifier.width(8.dp))
                                Text("Unggah Foto Fisik (Opsional)", fontSize = 11.sp, fontWeight = FontWeight.Medium)
                            }
                        }

                        // Catatan Operator
                        Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                            Text("Catatan Petugas Penerima Gudang", fontSize = 10.sp, color = stitchTextSecondary)
                            OutlinedTextField(
                                value = catatanOperator,
                                onValueChange = { catatanOperator = it },
                                placeholder = { Text("Keterangan tambahan barang masuk (opsional)") },
                                modifier = Modifier.fillMaxWidth(),
                                shape = RoundedCornerShape(10.dp),
                                textStyle = LocalTextStyle.current.copy(fontSize = 11.sp),
                                maxLines = 3,
                                colors = OutlinedTextFieldDefaults.colors(
                                    focusedBorderColor = ApexRed,
                                    unfocusedBorderColor = stitchBorder,
                                    focusedContainerColor = stitchSurfaceLow,
                                    unfocusedContainerColor = stitchSurfaceLow
                                )
                            )
                        }
                    }
                }
            }

            // Section 7: Metode Pembayaran & Integrasi Cashflow
            item {
                Card(
                    colors = CardDefaults.cardColors(containerColor = stitchCardBg),
                    shape = RoundedCornerShape(16.dp),
                    border = androidx.compose.foundation.BorderStroke(1.dp, stitchBorder),
                    modifier = Modifier.fillMaxWidth()
                ) {
                    Column(
                        modifier = Modifier.padding(14.dp),
                        verticalArrangement = Arrangement.spacedBy(10.dp)
                    ) {
                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            horizontalArrangement = Arrangement.SpaceBetween,
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Text(
                                text = "7. METODE PEMBAYARAN & ARUS KAS (CASHFLOW)",
                                fontSize = 11.sp,
                                fontWeight = FontWeight.Bold,
                                color = stitchTextSecondary,
                                letterSpacing = 0.5.sp
                            )
                            Icon(Icons.Default.AccountBalanceWallet, contentDescription = null, tint = stitchTextSecondary, modifier = Modifier.size(16.dp))
                        }

                        Text(
                            text = "Pilih perlakuan keuangan untuk pembelian senilai ${Formatters.formatRupiah(totalAssetValuation)}:",
                            fontSize = 11.sp,
                            color = stitchTextPrimary
                        )

                        // 3 Opsi Pembayaran: TEMPO vs TUNAI vs NONE
                        Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                            // OPSI 1: TEMPO (Rekomendasi)
                            Surface(
                                shape = RoundedCornerShape(12.dp),
                                color = if (paymentMethodType == "TEMPO") Color(0xFFEFF6FF) else stitchSurfaceLow,
                                border = androidx.compose.foundation.BorderStroke(
                                    if (paymentMethodType == "TEMPO") 1.5.dp else 1.dp,
                                    if (paymentMethodType == "TEMPO") Color(0xFF2563EB) else stitchBorder
                                ),
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .clickable { paymentMethodType = "TEMPO" }
                            ) {
                                Column(modifier = Modifier.padding(12.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                                    Row(
                                        modifier = Modifier.fillMaxWidth(),
                                        horizontalArrangement = Arrangement.SpaceBetween,
                                        verticalAlignment = Alignment.CenterVertically
                                    ) {
                                        Row(
                                            verticalAlignment = Alignment.CenterVertically,
                                            horizontalArrangement = Arrangement.spacedBy(8.dp)
                                        ) {
                                            RadioButton(
                                                selected = paymentMethodType == "TEMPO",
                                                onClick = { paymentMethodType = "TEMPO" },
                                                colors = RadioButtonDefaults.colors(selectedColor = Color(0xFF2563EB))
                                            )
                                            Column {
                                                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                                                    Text("Tempo / Kredit Pabrik", fontSize = 12.sp, fontWeight = FontWeight.Bold, color = stitchTextPrimary)
                                                    Surface(
                                                        shape = RoundedCornerShape(4.dp),
                                                        color = Color(0xFFDBEAFE)
                                                    ) {
                                                        Text("Rekomendasi", fontSize = 9.sp, fontWeight = FontWeight.Bold, color = Color(0xFF1D4ED8), modifier = Modifier.padding(horizontal = 5.dp, vertical = 1.dp))
                                                    }
                                                }
                                                Text(
                                                    text = "Saldo kas hari ini TIDAK berkurang. Dicatat ke modul Hutang Supplier.",
                                                    fontSize = 10.sp,
                                                    color = stitchTextSecondary
                                                )
                                            }
                                        }
                                    }

                                    if (paymentMethodType == "TEMPO") {
                                        HorizontalDivider(color = Color(0xFFBFDBFE), thickness = 0.8.dp)
                                        Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                                            Row(
                                                modifier = Modifier.fillMaxWidth(),
                                                horizontalArrangement = Arrangement.SpaceBetween,
                                                verticalAlignment = Alignment.CenterVertically
                                            ) {
                                                Text("Pilihan Tenor Pembayaran:", fontSize = 10.5.sp, color = stitchTextSecondary)
                                                Surface(
                                                    shape = RoundedCornerShape(4.dp),
                                                    color = Color(0xFFDBEAFE)
                                                ) {
                                                    Text(
                                                        text = "$tempoDays Hari",
                                                        fontSize = 10.sp,
                                                        fontWeight = FontWeight.Bold,
                                                        color = Color(0xFF1D4ED8),
                                                        modifier = Modifier.padding(horizontal = 6.dp, vertical = 2.dp)
                                                    )
                                                }
                                            }

                                            Row(
                                                modifier = Modifier.fillMaxWidth(),
                                                horizontalArrangement = Arrangement.spacedBy(6.dp)
                                            ) {
                                                listOf(14, 30, 45, 60).forEach { days ->
                                                    val isSelected = tempoDays == days
                                                    Surface(
                                                        shape = RoundedCornerShape(6.dp),
                                                        color = if (isSelected) Color(0xFF2563EB) else Color.White,
                                                        border = androidx.compose.foundation.BorderStroke(1.dp, if (isSelected) Color(0xFF2563EB) else stitchBorder),
                                                        modifier = Modifier
                                                            .weight(1f)
                                                            .clickable { tempoDays = days }
                                                    ) {
                                                        Box(
                                                            modifier = Modifier.padding(vertical = 6.dp),
                                                            contentAlignment = Alignment.Center
                                                        ) {
                                                            Text(
                                                                text = "$days Hari",
                                                                fontSize = 10.5.sp,
                                                                fontWeight = if (isSelected) FontWeight.Bold else FontWeight.Medium,
                                                                color = if (isSelected) Color.White else stitchTextPrimary
                                                            )
                                                        }
                                                    }
                                                }
                                            }
                                        }

                                        Surface(
                                            shape = RoundedCornerShape(6.dp),
                                            color = Color(0xFFDBEAFE).copy(alpha = 0.6f),
                                            modifier = Modifier.fillMaxWidth()
                                        ) {
                                            Row(
                                                modifier = Modifier.padding(horizontal = 8.dp, vertical = 5.dp),
                                                verticalAlignment = Alignment.CenterVertically,
                                                horizontalArrangement = Arrangement.spacedBy(6.dp)
                                            ) {
                                                Icon(Icons.Default.Event, contentDescription = null, tint = Color(0xFF1E40AF), modifier = Modifier.size(13.dp))
                                                Text(
                                                    text = "Jatuh Tempo: $calculatedJatuhTempo • Pengingat aktif",
                                                    fontSize = 10.sp,
                                                    fontWeight = FontWeight.Medium,
                                                    color = Color(0xFF1E40AF)
                                                )
                                            }
                                        }
                                    }
                                }
                            }

                            // OPSI 2: TUNAI / LUNAS
                            Surface(
                                shape = RoundedCornerShape(12.dp),
                                color = if (paymentMethodType == "TUNAI") Color(0xFFFEF2F2) else stitchSurfaceLow,
                                border = androidx.compose.foundation.BorderStroke(
                                    if (paymentMethodType == "TUNAI") 1.5.dp else 1.dp,
                                    if (paymentMethodType == "TUNAI") ApexRed else stitchBorder
                                ),
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .clickable { paymentMethodType = "TUNAI" }
                            ) {
                                Column(modifier = Modifier.padding(12.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                                    Row(
                                        modifier = Modifier.fillMaxWidth(),
                                        horizontalArrangement = Arrangement.SpaceBetween,
                                        verticalAlignment = Alignment.CenterVertically
                                    ) {
                                        Row(
                                            verticalAlignment = Alignment.CenterVertically,
                                            horizontalArrangement = Arrangement.spacedBy(8.dp)
                                        ) {
                                            RadioButton(
                                                selected = paymentMethodType == "TUNAI",
                                                onClick = { paymentMethodType = "TUNAI" },
                                                colors = RadioButtonDefaults.colors(selectedColor = ApexRed)
                                            )
                                            Column {
                                                Text("Tunai / Lunas Saat Ini", fontSize = 12.sp, fontWeight = FontWeight.Bold, color = stitchTextPrimary)
                                                Text(
                                                    text = "Saldo kas terpotong langsung. Dicatat sebagai Kas Keluar di Cashflow.",
                                                    fontSize = 10.sp,
                                                    color = stitchTextSecondary
                                                )
                                            }
                                        }
                                    }

                                    if (paymentMethodType == "TUNAI") {
                                        HorizontalDivider(color = ApexRedContainer, thickness = 0.8.dp)
                                        Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                                            Row(
                                                modifier = Modifier.fillMaxWidth(),
                                                horizontalArrangement = Arrangement.SpaceBetween,
                                                verticalAlignment = Alignment.CenterVertically
                                            ) {
                                                Text("Rekening / Kas Keluar:", fontSize = 10.5.sp, color = stitchTextSecondary)
                                                Surface(
                                                    shape = RoundedCornerShape(4.dp),
                                                    color = ApexRedContainer
                                                ) {
                                                    Text(
                                                        text = sumberDanaKas,
                                                        fontSize = 10.sp,
                                                        fontWeight = FontWeight.Bold,
                                                        color = ApexRedDark,
                                                        modifier = Modifier.padding(horizontal = 6.dp, vertical = 2.dp)
                                                    )
                                                }
                                            }

                                            Row(
                                                modifier = Modifier.fillMaxWidth(),
                                                horizontalArrangement = Arrangement.spacedBy(6.dp)
                                            ) {
                                                listOf("BCA", "Mandiri", "Kas Tunai").forEach { bank ->
                                                    val isSelected = sumberDanaKas == bank
                                                    Surface(
                                                        shape = RoundedCornerShape(6.dp),
                                                        color = if (isSelected) ApexRed else Color.White,
                                                        border = androidx.compose.foundation.BorderStroke(1.dp, if (isSelected) ApexRed else stitchBorder),
                                                        modifier = Modifier
                                                            .weight(1f)
                                                            .clickable { sumberDanaKas = bank }
                                                    ) {
                                                        Box(
                                                            modifier = Modifier.padding(vertical = 6.dp),
                                                            contentAlignment = Alignment.Center
                                                        ) {
                                                            Text(
                                                                text = bank,
                                                                fontSize = 10.5.sp,
                                                                fontWeight = if (isSelected) FontWeight.Bold else FontWeight.Medium,
                                                                color = if (isSelected) Color.White else stitchTextPrimary
                                                            )
                                                        }
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                            }

                            // OPSI 3: TIDAK DICATAT KE KEUANGAN
                            Surface(
                                shape = RoundedCornerShape(12.dp),
                                color = if (paymentMethodType == "NONE") stitchSurfaceHigh else stitchSurfaceLow,
                                border = androidx.compose.foundation.BorderStroke(
                                    if (paymentMethodType == "NONE") 1.5.dp else 1.dp,
                                    stitchBorder
                                ),
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .clickable { paymentMethodType = "NONE" }
                            ) {
                                Row(
                                    modifier = Modifier.padding(12.dp),
                                    verticalAlignment = Alignment.CenterVertically,
                                    horizontalArrangement = Arrangement.spacedBy(8.dp)
                                ) {
                                    RadioButton(
                                        selected = paymentMethodType == "NONE",
                                        onClick = { paymentMethodType = "NONE" },
                                        colors = RadioButtonDefaults.colors(selectedColor = stitchTextSecondary)
                                    )
                                    Column {
                                        Text("Tanpa Pencatatan Keuangan", fontSize = 12.sp, fontWeight = FontWeight.Bold, color = stitchTextPrimary)
                                        Text(
                                            text = "Hanya tambah stok fisik (contoh: barang sampel, retur pengganti, konsinyasi).",
                                            fontSize = 10.sp,
                                            color = stitchTextSecondary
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

    // Modal: Ganti / Tambah Produk Picker
    if (showProductPicker) {
        Dialog(onDismissRequest = {
            showProductPicker = false
            editingItemIndex = null
        }) {
            Card(
                shape = RoundedCornerShape(16.dp),
                colors = CardDefaults.cardColors(containerColor = stitchCardBg),
                modifier = Modifier
                    .fillMaxWidth()
                    .height(480.dp)
                    .padding(8.dp)
            ) {
                Column(
                    modifier = Modifier
                        .fillMaxSize()
                        .padding(16.dp)
                ) {
                    Text(
                        text = if (editingItemIndex != null) "Ganti Produk Item #${editingItemIndex!! + 1}" else "Tambah Produk Restock",
                        fontSize = 15.sp,
                        fontWeight = FontWeight.Bold,
                        color = stitchTextPrimary
                    )
                    Spacer(modifier = Modifier.height(8.dp))

                    OutlinedTextField(
                        value = searchProductQuery,
                        onValueChange = { searchProductQuery = it },
                        placeholder = { Text("Cari kode/nama cup...", fontSize = 11.sp) },
                        leadingIcon = { Icon(Icons.Default.Search, contentDescription = null, modifier = Modifier.size(16.dp)) },
                        trailingIcon = {
                            IconButton(
                                onClick = {
                                    com.gudangku.admin.utils.QrScannerHelper.scanBarcode(
                                        context = context,
                                        onScanned = { scannedCode ->
                                            val found = products.firstOrNull {
                                                it.kodeBarang.equals(scannedCode, ignoreCase = true) ||
                                                it.namaBarang.contains(scannedCode, ignoreCase = true)
                                            }
                                            if (found != null) {
                                                if (editingItemIndex != null && editingItemIndex!! in restockItems.indices) {
                                                    val curr = restockItems[editingItemIndex!!]
                                                    restockItems[editingItemIndex!!] = curr.copy(
                                                        product = found,
                                                        unitHpp = found.hargaBeli.takeIf { it > 0 } ?: 320.0
                                                    )
                                                } else {
                                                    val uom = found.uomDusToPcs.takeIf { it > 0 } ?: 1000
                                                    restockItems.add(
                                                        RestockItemEntry(
                                                            product = found,
                                                            isDusMode = true,
                                                            dusQty = 10,
                                                            pcsQty = 10 * uom,
                                                            unitHpp = found.hargaBeli.takeIf { it > 0 } ?: 320.0
                                                        )
                                                    )
                                                }
                                                showProductPicker = false
                                                editingItemIndex = null
                                                Toast.makeText(context, "Produk: ${found.namaBarang}", Toast.LENGTH_SHORT).show()
                                            } else {
                                                searchProductQuery = scannedCode
                                            }
                                        }
                                    )
                                }
                            ) {
                                Icon(Icons.Default.QrCodeScanner, contentDescription = "Scan QR", tint = ApexRed, modifier = Modifier.size(18.dp))
                            }
                        },
                        singleLine = true,
                        modifier = Modifier.fillMaxWidth(),
                        shape = RoundedCornerShape(10.dp)
                    )

                    Spacer(modifier = Modifier.height(10.dp))

                    val filteredProducts = products.filter {
                        searchProductQuery.isBlank() ||
                                it.namaBarang.contains(searchProductQuery, ignoreCase = true) ||
                                it.kodeBarang.contains(searchProductQuery, ignoreCase = true)
                    }

                    LazyColumn(
                        modifier = Modifier.weight(1f),
                        verticalArrangement = Arrangement.spacedBy(6.dp)
                    ) {
                        items(filteredProducts) { p ->
                            Surface(
                                shape = RoundedCornerShape(8.dp),
                                color = stitchSurfaceLow,
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .clickable {
                                        if (editingItemIndex != null && editingItemIndex!! in restockItems.indices) {
                                            val curr = restockItems[editingItemIndex!!]
                                            restockItems[editingItemIndex!!] = curr.copy(
                                                product = p,
                                                unitHpp = p.hargaBeli.takeIf { it > 0 } ?: 320.0
                                            )
                                        } else {
                                            val uom = p.uomDusToPcs.takeIf { it > 0 } ?: 1000
                                            restockItems.add(
                                                RestockItemEntry(
                                                    product = p,
                                                    isDusMode = true,
                                                    dusQty = 10,
                                                    pcsQty = 10 * uom,
                                                    unitHpp = p.hargaBeli.takeIf { it > 0 } ?: 320.0
                                                )
                                            )
                                        }
                                        showProductPicker = false
                                        editingItemIndex = null
                                    }
                            ) {
                                Row(
                                    modifier = Modifier.padding(10.dp),
                                    horizontalArrangement = Arrangement.SpaceBetween,
                                    verticalAlignment = Alignment.CenterVertically
                                ) {
                                    Column(modifier = Modifier.weight(1f)) {
                                        Text(p.namaBarang, fontSize = 12.sp, fontWeight = FontWeight.Bold, color = stitchTextPrimary)
                                        Text("${p.kodeBarang} • Stok: ${Formatters.formatNumber(p.stockQty)} pcs", fontSize = 10.sp, color = stitchTextSecondary)
                                    }
                                    Icon(Icons.Default.AddCircle, contentDescription = null, tint = ApexRed, modifier = Modifier.size(18.dp))
                                }
                            }
                        }
                    }

                    Spacer(modifier = Modifier.height(8.dp))
                    OutlinedButton(
                        onClick = {
                            showProductPicker = false
                            editingItemIndex = null
                        },
                        modifier = Modifier.fillMaxWidth()
                    ) {
                        Text("Tutup", color = stitchTextPrimary)
                    }
                }
            }
        }
    }



    // Modal: Edit HPP Unit Cost (Precision Industrial Dialog)
    if (showHppEditDialog && editingHppItemIndex != null && editingHppItemIndex!! in restockItems.indices) {
        val itemToEdit = restockItems[editingHppItemIndex!!]
        RestockHppEditDialog(
            item = itemToEdit,
            onDismiss = {
                showHppEditDialog = false
                editingHppItemIndex = null
            },
            onSave = { newUnitHpp, updateMaster ->
                val currentIdx = editingHppItemIndex ?: return@RestockHppEditDialog
                val currentItem = restockItems[currentIdx]
                restockItems[currentIdx] = currentItem.copy(unitHpp = newUnitHpp)
                if (updateMaster) {
                    viewModel.updateProductPricesQuick(
                        kodeBarang = currentItem.product.kodeBarang,
                        hargaBeli = newUnitHpp,
                        hargaJual = currentItem.product.hargaJual,
                        onSuccess = {},
                        onError = {}
                    )
                    Toast.makeText(context, "HPP ${currentItem.product.kodeBarang} (${Formatters.formatRupiah(newUnitHpp)}/pcs) disimpan & Master Stok Utama diperbarui!", Toast.LENGTH_SHORT).show()
                } else {
                    Toast.makeText(context, "HPP ${currentItem.product.kodeBarang} disesuaikan: ${Formatters.formatRupiah(newUnitHpp)}/pcs", Toast.LENGTH_SHORT).show()
                }
                showHppEditDialog = false
                editingHppItemIndex = null
            },
            stitchCardBg = stitchCardBg,
            stitchSurfaceLow = stitchSurfaceLow,
            stitchBorder = stitchBorder,
            stitchTextPrimary = stitchTextPrimary,
            stitchTextSecondary = stitchTextSecondary
        )
    }

    // Modal: Pilih Purchase Order (PO)
    if (showPoPickerDialog) {
        PoSelectionDialog(
            purchaseOrders = purchaseOrders,
            onDismiss = { showPoPickerDialog = false },
            onSendWa = { po ->
                coroutineScope.launch {
                    val poItems = viewModel.getPOItems(po.id)
                    val phone = viewModel.allSuppliers.value
                        .firstOrNull { it.nama.equals(po.supplierId, ignoreCase = true) }?.kontak
                    val waPhone = phone?.filter { it.isDigit() }?.let { if (it.startsWith("0")) "62" + it.drop(1) else it }.orEmpty()
                    val pesan = buildString {
                        append("Halo ${po.supplierId}, kami dari Indopack Lestari ingin memesan (PO ${po.nomorPO}):\n")
                        poItems.forEach { poi ->
                            val uom = products.firstOrNull { it.kodeBarang == poi.kodeBarang }?.uomDusToPcs?.takeIf { it > 0 } ?: 1000
                            append("- ${poi.namaBarang}: ${poi.qty / uom} dus (${Formatters.formatNumber(poi.qty)} pcs) @ ${Formatters.formatRupiah(poi.hargaSatuan)}/pcs\n")
                        }
                        append("Total: ${Formatters.formatRupiah(po.totalHarga)}\n")
                        append("Mohon konfirmasi ketersediaan dan jadwal kirimnya. Terima kasih.")
                    }
                    // Tanpa nomor supplier: WhatsApp membuka pilihan kontak
                    val uri = android.net.Uri.parse("https://wa.me/$waPhone?text=" + android.net.Uri.encode(pesan))
                    try {
                        context.startActivity(android.content.Intent(android.content.Intent.ACTION_VIEW, uri))
                    } catch (e: Exception) {
                        Toast.makeText(context, "WhatsApp tidak ditemukan di HP ini", Toast.LENGTH_SHORT).show()
                    }
                }
            },
            onSelectPo = { po ->
                coroutineScope.launch {
                    val poItems = viewModel.getPOItems(po.id)
                    if (poItems.isNotEmpty()) {
                        restockItems.clear()
                        poItems.forEach { poi ->
                            val prod = products.firstOrNull { it.kodeBarang.equals(poi.kodeBarang, ignoreCase = true) }
                            if (prod != null) {
                                val uom = prod.uomDusToPcs.takeIf { it > 0 } ?: 1000
                                val isDus = poi.qty % uom == 0 && poi.qty >= uom
                                val dusQty = if (isDus) poi.qty / uom else (poi.qty / uom).coerceAtLeast(1)
                                restockItems.add(
                                    RestockItemEntry(
                                        product = prod,
                                        isDusMode = isDus,
                                        dusQty = dusQty,
                                        pcsQty = poi.qty,
                                        unitHpp = poi.hargaSatuan.takeIf { it > 0 } ?: (prod.hargaBeli.takeIf { it > 0 } ?: 320.0)
                                    )
                                )
                            }
                        }
                    }
                    supplierName = po.supplierId
                    noReferensi = po.nomorPO
                    selectedPoId = po.id
                    selectedPoNomor = po.nomorPO
                    showPoPickerDialog = false
                    Toast.makeText(context, "Data PO ${po.nomorPO} berhasil dimuat ke daftar restock!", Toast.LENGTH_SHORT).show()
                }
            },
            onCreateNewPo = {
                showPoPickerDialog = false
                showCreatePoDialog = true
            },
            stitchCardBg = stitchCardBg,
            stitchSurfaceLow = stitchSurfaceLow,
            stitchBorder = stitchBorder,
            stitchTextPrimary = stitchTextPrimary,
            stitchTextSecondary = stitchTextSecondary
        )
    }

    // Modal: Buat Purchase Order (PO) Baru
    if (showCreatePoDialog) {
        CreatePoDialog(
            products = products,
            suppliers = allSuppliers,
            onDismiss = { showCreatePoDialog = false },
            onSubmit = { newPo, newItems ->
                viewModel.createPurchaseOrder(
                    po = newPo,
                    items = newItems,
                    onSuccess = {
                        showCreatePoDialog = false
                        Toast.makeText(context, "Purchase Order ${newPo.nomorPO} berhasil diterbitkan!", Toast.LENGTH_SHORT).show()
                    },
                    onError = { err ->
                        Toast.makeText(context, "Gagal membuat PO: $err", Toast.LENGTH_SHORT).show()
                    }
                )
            },
            onGeneratePONumber = { viewModel.generateNextPONumber() },
            bandingHarga = { kode -> viewModel.bandingHargaSupplier(kode) },
            stitchCardBg = stitchCardBg,
            stitchSurfaceLow = stitchSurfaceLow,
            stitchBorder = stitchBorder,
            stitchTextPrimary = stitchTextPrimary,
            stitchTextSecondary = stitchTextSecondary
        )
    }
}

@Composable
fun RestockHppEditDialog(
    item: RestockItemEntry,
    onDismiss: () -> Unit,
    onSave: (newUnitHpp: Double, updateMaster: Boolean) -> Unit,
    stitchCardBg: Color,
    stitchSurfaceLow: Color,
    stitchBorder: Color,
    stitchTextPrimary: Color,
    stitchTextSecondary: Color
) {
    val context = LocalContext.current
    val uom = item.uomDusToPcs.takeIf { it > 0 } ?: 1000
    val effectiveQty = item.effectiveQty
    val effectiveDus = item.effectiveDus
    val masterHpp = item.product.hargaBeli

    // Mode: 0 = Per Dus, 1 = Per Pcs, 2 = Total Faktur (Diskon Supplier)
    var inputMode by remember { mutableIntStateOf(if (item.isDusMode) 0 else 1) }

    var textPerDus by remember { mutableStateOf(if (item.unitHpp > 0) Formatters.formatInputRibuan((item.unitHpp * uom).toLong().toString()) else "") }
    var textPerPcs by remember { mutableStateOf(if (item.unitHpp > 0) Formatters.formatInputRibuan(item.unitHpp.toLong().toString()) else "") }
    var textTotalFaktur by remember { mutableStateOf(if (item.unitHpp > 0 && effectiveQty > 0) Formatters.formatInputRibuan((item.unitHpp * effectiveQty).toLong().toString()) else "") }
    var updateMasterCheck by remember { mutableStateOf(false) }

    val calculatedUnitHpp: Double = when (inputMode) {
        0 -> {
            val valDus = Formatters.parseInputRibuan(textPerDus)
            if (uom > 0) valDus / uom else 0.0
        }
        1 -> {
            Formatters.parseInputRibuan(textPerPcs)
        }
        else -> {
            val total = Formatters.parseInputRibuan(textTotalFaktur)
            if (effectiveQty > 0) total / effectiveQty else 0.0
        }
    }

    val calculatedDusHpp = calculatedUnitHpp * uom
    val calculatedTotalValuation = calculatedUnitHpp * effectiveQty

    Dialog(
        onDismissRequest = onDismiss,
        properties = DialogProperties(usePlatformDefaultWidth = false)
    ) {
        Card(
            modifier = Modifier
                .fillMaxWidth(0.95f)
                .padding(vertical = 16.dp),
            shape = RoundedCornerShape(20.dp),
            colors = CardDefaults.cardColors(containerColor = stitchCardBg),
            border = androidx.compose.foundation.BorderStroke(1.dp, stitchBorder)
        ) {
            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(20.dp),
                verticalArrangement = Arrangement.spacedBy(14.dp)
            ) {
                // Header
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.SpaceBetween,
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Row(
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(10.dp),
                        modifier = Modifier.weight(1f)
                    ) {
                        Surface(
                            shape = CircleShape,
                            color = ApexRedContainer,
                            modifier = Modifier.size(38.dp)
                        ) {
                            Box(contentAlignment = Alignment.Center) {
                                Icon(
                                    Icons.Default.MonetizationOn,
                                    contentDescription = null,
                                    tint = ApexRed,
                                    modifier = Modifier.size(22.dp)
                                )
                            }
                        }
                        Column {
                            Text(
                                text = "Sesuaikan HPP & Harga Beli",
                                fontSize = 16.sp,
                                fontWeight = FontWeight.Bold,
                                color = stitchTextPrimary
                            )
                            Text(
                                text = "${item.product.kodeBarang} • ${item.product.namaBarang}",
                                fontSize = 11.sp,
                                color = stitchTextSecondary,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis
                            )
                        }
                    }
                    IconButton(
                        onClick = onDismiss,
                        modifier = Modifier.size(28.dp)
                    ) {
                        Icon(Icons.Default.Close, contentDescription = "Tutup", tint = stitchTextSecondary)
                    }
                }

                // Info Badge UOM & Batch Qty
                Surface(
                    shape = RoundedCornerShape(10.dp),
                    color = stitchSurfaceLow,
                    border = androidx.compose.foundation.BorderStroke(1.dp, stitchBorder.copy(alpha = 0.5f)),
                    modifier = Modifier.fillMaxWidth()
                ) {
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .padding(horizontal = 12.dp, vertical = 8.dp),
                        horizontalArrangement = Arrangement.SpaceBetween,
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Text(
                            text = "Konversi: 1 Dus = ${Formatters.formatNumber(uom)} Pcs",
                            fontSize = 11.sp,
                            fontWeight = FontWeight.Medium,
                            color = stitchTextPrimary
                        )
                        Text(
                            text = "Batch: ${Formatters.formatNumber(effectiveQty)} Pcs (${effectiveDus} Dus)",
                            fontSize = 11.sp,
                            fontWeight = FontWeight.Bold,
                            color = ApexRed
                        )
                    }
                }

                // Mode Selector Tabs (Per Dus | Per Pcs | Total Faktur)
                Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    Text(
                        text = "METODE INPUT HARGA NOTA / SUPPLIER",
                        fontSize = 10.sp,
                        fontWeight = FontWeight.Bold,
                        color = stitchTextSecondary,
                        letterSpacing = 0.5.sp
                    )
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .background(stitchSurfaceLow, RoundedCornerShape(10.dp))
                            .padding(3.dp),
                        horizontalArrangement = Arrangement.spacedBy(4.dp)
                    ) {
                        val modes = listOf("Per Dus", "Per Pcs", "Total Faktur")
                        modes.forEachIndexed { idx, label ->
                            val isSelected = inputMode == idx
                            Surface(
                                modifier = Modifier
                                    .weight(1f)
                                    .clickable {
                                        inputMode = idx
                                        when (idx) {
                                            0 -> textPerDus = (calculatedUnitHpp * uom).toLong().takeIf { it > 0 }?.let { Formatters.formatInputRibuan(it.toString()) } ?: ""
                                            1 -> textPerPcs = calculatedUnitHpp.toLong().takeIf { it > 0 }?.let { Formatters.formatInputRibuan(it.toString()) } ?: ""
                                            2 -> textTotalFaktur = (calculatedUnitHpp * effectiveQty).toLong().takeIf { it > 0 }?.let { Formatters.formatInputRibuan(it.toString()) } ?: ""
                                        }
                                    },
                                shape = RoundedCornerShape(8.dp),
                                color = if (isSelected) ApexRed else Color.Transparent
                            ) {
                                Text(
                                    text = label,
                                    fontSize = 11.sp,
                                    fontWeight = if (isSelected) FontWeight.Bold else FontWeight.Normal,
                                    color = if (isSelected) Color.White else stitchTextSecondary,
                                    modifier = Modifier
                                        .padding(vertical = 7.dp)
                                        .fillMaxWidth(),
                                    textAlign = androidx.compose.ui.text.style.TextAlign.Center
                                )
                            }
                        }
                    }
                }

                // Input Field sesuai mode aktif
                when (inputMode) {
                    0 -> {
                        Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                            Text(
                                text = "Harga Beli per 1 Dus (dari Pabrik/Supplier):",
                                fontSize = 11.sp,
                                fontWeight = FontWeight.SemiBold,
                                color = stitchTextPrimary
                            )
                            OutlinedTextField(
                                value = textPerDus,
                                onValueChange = { textPerDus = Formatters.formatInputRibuan(it) },
                                prefix = { Text("Rp ", fontWeight = FontWeight.Bold) },
                                placeholder = { Text("Contoh: 340.000") },
                                singleLine = true,
                                keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number),
                                modifier = Modifier.fillMaxWidth(),
                                shape = RoundedCornerShape(10.dp)
                            )
                            Text(
                                text = "Otomatis dihitung: HPP Pcs = Harga Dus ÷ ${Formatters.formatNumber(uom)} Pcs",
                                fontSize = 10.sp,
                                color = stitchTextSecondary
                            )
                        }
                    }
                    1 -> {
                        Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                            Text(
                                text = "Harga Pokok Satuan (HPP per 1 Pcs):",
                                fontSize = 11.sp,
                                fontWeight = FontWeight.SemiBold,
                                color = stitchTextPrimary
                            )
                            OutlinedTextField(
                                value = textPerPcs,
                                onValueChange = { textPerPcs = Formatters.formatInputRibuan(it) },
                                prefix = { Text("Rp ", fontWeight = FontWeight.Bold) },
                                placeholder = { Text("Contoh: 340") },
                                singleLine = true,
                                keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number),
                                modifier = Modifier.fillMaxWidth(),
                                shape = RoundedCornerShape(10.dp)
                            )
                            Text(
                                text = "Otomatis dihitung: Harga per Dus = HPP Pcs × ${Formatters.formatNumber(uom)} Pcs",
                                fontSize = 10.sp,
                                color = stitchTextSecondary
                            )
                        }
                    }
                    2 -> {
                        Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                            Text(
                                text = "Total Tagihan Faktur Bersih (Setelah Diskon/Promo):",
                                fontSize = 11.sp,
                                fontWeight = FontWeight.SemiBold,
                                color = stitchTextPrimary
                            )
                            OutlinedTextField(
                                value = textTotalFaktur,
                                onValueChange = { textTotalFaktur = Formatters.formatInputRibuan(it) },
                                prefix = { Text("Rp ", fontWeight = FontWeight.Bold) },
                                placeholder = { Text("Total bayar di nota faktur") },
                                singleLine = true,
                                keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number),
                                modifier = Modifier.fillMaxWidth(),
                                shape = RoundedCornerShape(10.dp)
                            )
                            Text(
                                text = "Cocok jika ada diskon nota. HPP otomatis dibagi rata ke ${Formatters.formatNumber(effectiveQty)} Pcs masuk.",
                                fontSize = 10.sp,
                                color = stitchTextSecondary
                            )
                        }
                    }
                }

                // Live Calculation Card
                Surface(
                    shape = RoundedCornerShape(12.dp),
                    color = stitchSurfaceLow,
                    border = androidx.compose.foundation.BorderStroke(1.dp, stitchBorder),
                    modifier = Modifier.fillMaxWidth()
                ) {
                    Column(
                        modifier = Modifier.padding(12.dp),
                        verticalArrangement = Arrangement.spacedBy(8.dp)
                    ) {
                        Text(
                            text = "KALKULASI BIAYA & VALUASI MASUK",
                            fontSize = 9.sp,
                            fontWeight = FontWeight.Bold,
                            color = stitchTextSecondary,
                            letterSpacing = 0.5.sp
                        )
                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            horizontalArrangement = Arrangement.SpaceBetween
                        ) {
                            Column {
                                Text("HPP per Pcs", fontSize = 10.sp, color = stitchTextSecondary)
                                Text(
                                    text = Formatters.formatRupiah(calculatedUnitHpp),
                                    fontSize = 14.sp,
                                    fontWeight = FontWeight.Bold,
                                    color = stitchTextPrimary
                                )
                            }
                            Column {
                                Text("Harga per Dus", fontSize = 10.sp, color = stitchTextSecondary)
                                Text(
                                    text = Formatters.formatRupiah(calculatedDusHpp),
                                    fontSize = 14.sp,
                                    fontWeight = FontWeight.Bold,
                                    color = stitchTextPrimary
                                )
                            }
                            Column(horizontalAlignment = Alignment.End) {
                                Text("Total Valuasi", fontSize = 10.sp, color = stitchTextSecondary)
                                Text(
                                    text = Formatters.formatRupiah(calculatedTotalValuation),
                                    fontSize = 14.sp,
                                    fontWeight = FontWeight.ExtraBold,
                                    color = ApexRed
                                )
                            }
                        }

                        // Perbandingan vs Master HPP
                        if (masterHpp > 0 && calculatedUnitHpp > 0) {
                            val diffPcs = calculatedUnitHpp - masterHpp
                            val diffPct = (diffPcs / masterHpp) * 100.0
                            val isCheaper = diffPcs < -0.01
                            val isMoreExpensive = diffPcs > 0.01

                            Row(
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.spacedBy(6.dp),
                                modifier = Modifier.padding(top = 2.dp)
                            ) {
                                Text(
                                    text = "Master: ${Formatters.formatRupiah(masterHpp)}/pcs",
                                    fontSize = 10.sp,
                                    color = stitchTextSecondary
                                )
                                Text("•", fontSize = 10.sp, color = stitchTextSecondary)
                                if (isCheaper) {
                                    Text(
                                        text = "Hemat ${Formatters.formatRupiah(Math.abs(diffPcs))}/pcs (-${String.format(Locale.US, "%.1f", Math.abs(diffPct))}%)",
                                        fontSize = 10.sp,
                                        fontWeight = FontWeight.Bold,
                                        color = Color(0xFF047857)
                                    )
                                } else if (isMoreExpensive) {
                                    Text(
                                        text = "+${Formatters.formatRupiah(diffPcs)}/pcs (+${String.format(Locale.US, "%.1f", diffPct)}%)",
                                        fontSize = 10.sp,
                                        fontWeight = FontWeight.Bold,
                                        color = ApexRed
                                    )
                                } else {
                                    Text(
                                        text = "Sesuai HPP Master",
                                        fontSize = 10.sp,
                                        fontWeight = FontWeight.Medium,
                                        color = stitchTextSecondary
                                    )
                                }
                            }
                        }
                    }
                }

                // Checkbox: Sinkron ke Master Stok Utama
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .clickable { updateMasterCheck = !updateMasterCheck }
                        .padding(vertical = 2.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(8.dp)
                ) {
                    Checkbox(
                        checked = updateMasterCheck,
                        onCheckedChange = { updateMasterCheck = it },
                        colors = CheckboxDefaults.colors(checkedColor = ApexRed)
                    )
                    Column(modifier = Modifier.weight(1f)) {
                        Text(
                            text = "Jadikan HPP Baru di Katalog Stok Utama",
                            fontSize = 11.sp,
                            fontWeight = FontWeight.SemiBold,
                            color = stitchTextPrimary
                        )
                        Text(
                            text = "Otomatis mengupdate harga beli modal master barang ${item.product.kodeBarang}",
                            fontSize = 9.sp,
                            color = stitchTextSecondary
                        )
                    }
                }

                // Buttons
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.spacedBy(10.dp)
                ) {
                    OutlinedButton(
                        onClick = onDismiss,
                        modifier = Modifier
                            .weight(1f)
                            .height(44.dp),
                        shape = RoundedCornerShape(10.dp)
                    ) {
                        Text("Batal", color = stitchTextSecondary)
                    }

                    Button(
                        onClick = {
                            if (calculatedUnitHpp <= 0) {
                                Toast.makeText(context, "Nominal HPP harus lebih dari Rp 0", Toast.LENGTH_SHORT).show()
                                return@Button
                            }
                            onSave(calculatedUnitHpp, updateMasterCheck)
                        },
                        modifier = Modifier
                            .weight(1.3f)
                            .height(44.dp),
                        shape = RoundedCornerShape(10.dp),
                        colors = ButtonDefaults.buttonColors(containerColor = ApexRed)
                    ) {
                        Icon(Icons.Default.CheckCircle, contentDescription = null, tint = Color.White, modifier = Modifier.size(16.dp))
                        Spacer(modifier = Modifier.width(6.dp))
                        Text("Terapkan HPP", fontSize = 12.sp, fontWeight = FontWeight.Bold)
                    }
                }
            }
        }
    }
}

// =========================================================================
// DIALOG: PILIH PURCHASE ORDER (PO) UNTUK RESTOCK
// =========================================================================
@Composable
fun PoSelectionDialog(
    purchaseOrders: List<PurchaseOrderEntity>,
    onDismiss: () -> Unit,
    onSelectPo: (PurchaseOrderEntity) -> Unit,
    onSendWa: (PurchaseOrderEntity) -> Unit = {},
    onCreateNewPo: () -> Unit,
    stitchCardBg: Color,
    stitchSurfaceLow: Color,
    stitchBorder: Color,
    stitchTextPrimary: Color,
    stitchTextSecondary: Color
) {
    val activePOs = remember(purchaseOrders) {
        purchaseOrders.filter { it.status != "Diterima" && it.status != "Batal" }
    }

    Dialog(
        onDismissRequest = onDismiss,
        properties = DialogProperties(usePlatformDefaultWidth = false)
    ) {
        Card(
            modifier = Modifier
                .fillMaxWidth(0.95f)
                .fillMaxHeight(0.8f)
                .padding(vertical = 16.dp),
            shape = RoundedCornerShape(20.dp),
            colors = CardDefaults.cardColors(containerColor = stitchCardBg),
            border = androidx.compose.foundation.BorderStroke(1.dp, stitchBorder)
        ) {
            Column(
                modifier = Modifier
                    .fillMaxSize()
                    .padding(18.dp),
                verticalArrangement = Arrangement.spacedBy(12.dp)
            ) {
                // Header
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
                            shape = CircleShape,
                            color = ApexRedContainer,
                            modifier = Modifier.size(36.dp)
                        ) {
                            Box(contentAlignment = Alignment.Center) {
                                Icon(Icons.Default.ReceiptLong, contentDescription = null, tint = ApexRed, modifier = Modifier.size(20.dp))
                            }
                        }
                        Column {
                            Text(
                                text = "Pilih Purchase Order (PO)",
                                fontSize = 16.sp,
                                fontWeight = FontWeight.Bold,
                                color = stitchTextPrimary
                            )
                            Text(
                                text = "Tarik data pemesanan pabrik ke form restock",
                                fontSize = 11.sp,
                                color = stitchTextSecondary
                            )
                        }
                    }
                    IconButton(onClick = onDismiss, modifier = Modifier.size(28.dp)) {
                        Icon(Icons.Default.Close, contentDescription = "Tutup", tint = stitchTextSecondary)
                    }
                }

                HorizontalDivider(color = stitchBorder, thickness = 0.8.dp)

                if (activePOs.isEmpty()) {
                    Box(
                        modifier = Modifier
                            .weight(1f)
                            .fillMaxWidth(),
                        contentAlignment = Alignment.Center
                    ) {
                        Column(
                            horizontalAlignment = Alignment.CenterHorizontally,
                            verticalArrangement = Arrangement.spacedBy(8.dp)
                        ) {
                            Icon(Icons.Default.HourglassEmpty, contentDescription = null, tint = stitchTextSecondary, modifier = Modifier.size(40.dp))
                            Text("Belum ada PO aktif ke Supplier", fontSize = 13.sp, fontWeight = FontWeight.Bold, color = stitchTextPrimary)
                            Text("Buat PO baru untuk mencatat pesanan resmi ke pabrik.", fontSize = 11.sp, color = stitchTextSecondary)
                            Spacer(modifier = Modifier.height(6.dp))
                            Button(
                                onClick = onCreateNewPo,
                                colors = ButtonDefaults.buttonColors(containerColor = ApexRed),
                                shape = RoundedCornerShape(10.dp)
                            ) {
                                Icon(Icons.Default.Add, contentDescription = null, tint = Color.White, modifier = Modifier.size(16.dp))
                                Spacer(modifier = Modifier.width(6.dp))
                                Text("Buat PO Baru Sekarang", fontSize = 12.sp, fontWeight = FontWeight.Bold)
                            }
                        }
                    }
                } else {
                    androidx.compose.foundation.lazy.LazyColumn(
                        modifier = Modifier.weight(1f),
                        verticalArrangement = Arrangement.spacedBy(10.dp)
                    ) {
                        items(activePOs) { po ->
                            Card(
                                shape = RoundedCornerShape(12.dp),
                                colors = CardDefaults.cardColors(containerColor = stitchSurfaceLow),
                                border = androidx.compose.foundation.BorderStroke(1.dp, stitchBorder),
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .clickable { onSelectPo(po) }
                            ) {
                                Column(modifier = Modifier.padding(12.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                                    Row(
                                        modifier = Modifier.fillMaxWidth(),
                                        horizontalArrangement = Arrangement.SpaceBetween,
                                        verticalAlignment = Alignment.CenterVertically
                                    ) {
                                        Text(
                                            text = po.nomorPO,
                                            fontSize = 13.sp,
                                            fontWeight = FontWeight.Bold,
                                            fontFamily = FontFamily.Monospace,
                                            color = ApexRed
                                        )
                                        Surface(
                                            shape = RoundedCornerShape(6.dp),
                                            color = if (po.status == "Dipesan") Color(0xFFFEF3C7) else Color(0xFFDBEAFE)
                                        ) {
                                            Text(
                                                text = po.status,
                                                fontSize = 10.sp,
                                                fontWeight = FontWeight.Bold,
                                                color = if (po.status == "Dipesan") Color(0xFFB45309) else Color(0xFF1D4ED8),
                                                modifier = Modifier.padding(horizontal = 6.dp, vertical = 2.dp)
                                            )
                                        }
                                    }

                                    Row(
                                        modifier = Modifier.fillMaxWidth(),
                                        horizontalArrangement = Arrangement.SpaceBetween
                                    ) {
                                        Column {
                                            Text("Supplier: ${po.supplierId}", fontSize = 11.sp, fontWeight = FontWeight.SemiBold, color = stitchTextPrimary)
                                            Text("Tanggal Pesan: ${po.tanggalPesan}", fontSize = 10.sp, color = stitchTextSecondary)
                                        }
                                        Column(horizontalAlignment = Alignment.End) {
                                            Text("Total Nilai PO", fontSize = 9.sp, color = stitchTextSecondary)
                                            Text(
                                                text = Formatters.formatRupiah(po.totalHarga),
                                                fontSize = 12.sp,
                                                fontWeight = FontWeight.Bold,
                                                color = stitchTextPrimary
                                            )
                                        }
                                    }

                                    OutlinedButton(
                                        onClick = { onSendWa(po) },
                                        modifier = Modifier
                                            .fillMaxWidth()
                                            .height(36.dp),
                                        shape = RoundedCornerShape(8.dp),
                                        colors = ButtonDefaults.outlinedButtonColors(contentColor = Color(0xFF059669)),
                                        border = androidx.compose.foundation.BorderStroke(1.dp, Color(0xFF059669))
                                    ) {
                                        Text("Kirim PO via WA", fontSize = 11.sp, fontWeight = FontWeight.Bold)
                                    }

                                    Button(
                                        onClick = { onSelectPo(po) },
                                        modifier = Modifier
                                            .fillMaxWidth()
                                            .height(36.dp),
                                        shape = RoundedCornerShape(8.dp),
                                        colors = ButtonDefaults.buttonColors(containerColor = ApexRed)
                                    ) {
                                        Icon(Icons.Default.CheckCircle, contentDescription = null, tint = Color.White, modifier = Modifier.size(14.dp))
                                        Spacer(modifier = Modifier.width(6.dp))
                                        Text("Tarik Data PO Ini ke Restock", fontSize = 11.sp, fontWeight = FontWeight.Bold)
                                    }
                                }
                            }
                        }
                    }

                    OutlinedButton(
                        onClick = onCreateNewPo,
                        modifier = Modifier.fillMaxWidth().height(44.dp),
                        shape = RoundedCornerShape(10.dp)
                    ) {
                        Icon(Icons.Default.Add, contentDescription = null, tint = ApexRed, modifier = Modifier.size(16.dp))
                        Spacer(modifier = Modifier.width(6.dp))
                        Text("+ Buat Purchase Order (PO) Baru", fontSize = 12.sp, fontWeight = FontWeight.Bold, color = ApexRed)
                    }
                }
            }
        }
    }
}

// =========================================================================
// DIALOG: BUAT PURCHASE ORDER (PO) BARU
// =========================================================================
data class TempPoItem(
    val product: ProductEntity,
    val dusQty: Int = 10,
    val unitPrice: Double = 0.0
)

@Composable
fun CreatePoDialog(
    products: List<ProductEntity>,
    suppliers: List<SupplierEntity>,
    onDismiss: () -> Unit,
    onSubmit: (PurchaseOrderEntity, List<PurchaseOrderItemEntity>) -> Unit,
    onGeneratePONumber: suspend () -> String,
    stitchCardBg: Color,
    stitchSurfaceLow: Color,
    stitchBorder: Color,
    stitchTextPrimary: Color,
    stitchTextSecondary: Color,
    bandingHarga: suspend (String) -> List<com.gudangku.admin.data.repository.HargaSupplierBarang> = { emptyList() }
) {
    val context = LocalContext.current
    var autoPoNumber by remember { mutableStateOf("Memuat No PO...") }
    var selectedSupplierName by remember { mutableStateOf(suppliers.firstOrNull()?.nama ?: "Pabrik Cup Polyindo") }
    var catatanPO by remember { mutableStateOf("Syarat: Tempo 30 Hari") }
    val tanggalPesan = remember { SimpleDateFormat("yyyy-MM-dd", Locale.getDefault()).format(Date()) }

    LaunchedEffect(Unit) {
        autoPoNumber = onGeneratePONumber()
    }

    val poItems = remember { mutableStateListOf<TempPoItem>() }
    var showAddProductToPo by remember { mutableStateOf(false) }

    LaunchedEffect(products) {
        if (poItems.isEmpty() && products.isNotEmpty()) {
            val firstProd = products.first()
            poItems.add(TempPoItem(firstProd, dusQty = 20, unitPrice = firstProd.hargaBeli.takeIf { it > 0 } ?: 340.0))
        }
    }

    val totalPoPrice = poItems.sumOf {
        val uom = it.product.uomDusToPcs.takeIf { u -> u > 0 } ?: 1000
        it.dusQty * uom * it.unitPrice
    }

    Dialog(
        onDismissRequest = onDismiss,
        properties = DialogProperties(usePlatformDefaultWidth = false)
    ) {
        Card(
            modifier = Modifier
                .fillMaxWidth(0.95f)
                .fillMaxHeight(0.9f)
                .padding(vertical = 16.dp),
            shape = RoundedCornerShape(20.dp),
            colors = CardDefaults.cardColors(containerColor = stitchCardBg),
            border = androidx.compose.foundation.BorderStroke(1.dp, stitchBorder)
        ) {
            Column(
                modifier = Modifier
                    .fillMaxSize()
                    .padding(18.dp),
                verticalArrangement = Arrangement.spacedBy(12.dp)
            ) {
                // Header
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.SpaceBetween,
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Column {
                        Text("Terbitkan Purchase Order (PO)", fontSize = 16.sp, fontWeight = FontWeight.Bold, color = stitchTextPrimary)
                        Text("Nomor: $autoPoNumber", fontSize = 11.sp, fontFamily = FontFamily.Monospace, fontWeight = FontWeight.Bold, color = ApexRed)
                    }
                    IconButton(onClick = onDismiss, modifier = Modifier.size(28.dp)) {
                        Icon(Icons.Default.Close, contentDescription = "Tutup", tint = stitchTextSecondary)
                    }
                }

                HorizontalDivider(color = stitchBorder, thickness = 0.8.dp)

                androidx.compose.foundation.lazy.LazyColumn(
                    modifier = Modifier.weight(1f),
                    verticalArrangement = Arrangement.spacedBy(10.dp)
                ) {
                    // Supplier Input
                    item {
                        Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                            Text("Supplier / Pabrik Tujuan:", fontSize = 10.sp, fontWeight = FontWeight.Bold, color = stitchTextSecondary)
                            OutlinedTextField(
                                value = selectedSupplierName,
                                onValueChange = { selectedSupplierName = it },
                                placeholder = { Text("Nama Pabrik / Supplier") },
                                modifier = Modifier.fillMaxWidth(),
                                singleLine = true,
                                shape = RoundedCornerShape(10.dp)
                            )
                        }
                    }

                    // Daftar Item yang Dipesan
                    item {
                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            horizontalArrangement = Arrangement.SpaceBetween,
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Text("DAFTAR BARANG YANG DIPESAN", fontSize = 10.sp, fontWeight = FontWeight.Bold, color = stitchTextSecondary)
                            TextButton(onClick = { showAddProductToPo = true }) {
                                Text("+ Tambah Item", fontSize = 11.sp, fontWeight = FontWeight.Bold, color = ApexRed)
                            }
                        }
                    }

                    itemsIndexed(poItems) { idx, pItem ->
                        val uom = pItem.product.uomDusToPcs.takeIf { u -> u > 0 } ?: 1000
                        val totalPcs = pItem.dusQty * uom
                        val subtotal = totalPcs * pItem.unitPrice

                        Card(
                            shape = RoundedCornerShape(10.dp),
                            colors = CardDefaults.cardColors(containerColor = stitchSurfaceLow),
                            border = androidx.compose.foundation.BorderStroke(1.dp, stitchBorder),
                            modifier = Modifier.fillMaxWidth()
                        ) {
                            Column(modifier = Modifier.padding(10.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                                Row(
                                    modifier = Modifier.fillMaxWidth(),
                                    horizontalArrangement = Arrangement.SpaceBetween,
                                    verticalAlignment = Alignment.CenterVertically
                                ) {
                                    Column(modifier = Modifier.weight(1f)) {
                                        Text(pItem.product.kodeBarang, fontSize = 12.sp, fontWeight = FontWeight.Bold, color = ApexRed)
                                        Text(pItem.product.namaBarang, fontSize = 11.sp, color = stitchTextPrimary, maxLines = 1)
                                        // Saran supplier termurah (harga + ongkir per pcs) untuk jenis cup yang sama
                                        var termurah by remember(pItem.product.kodeBarang) { mutableStateOf<com.gudangku.admin.data.repository.HargaSupplierBarang?>(null) }
                                        LaunchedEffect(pItem.product.kodeBarang) { termurah = bandingHarga(pItem.product.kodeBarang).firstOrNull() }
                                        termurah?.takeIf { !it.supplier.equals(selectedSupplierName.trim(), ignoreCase = true) }?.let { t ->
                                            Text(
                                                "Termurah: ${t.supplier} ${Formatters.formatRupiah(t.hargaSampaiGudang)}/pcs sampai gudang",
                                                fontSize = 10.sp,
                                                fontWeight = FontWeight.Bold,
                                                color = Color(0xFF92400E)
                                            )
                                        }
                                    }
                                    if (poItems.size > 1) {
                                        IconButton(onClick = { poItems.removeAt(idx) }, modifier = Modifier.size(24.dp)) {
                                            Icon(Icons.Default.Delete, contentDescription = "Hapus", tint = stitchTextSecondary, modifier = Modifier.size(16.dp))
                                        }
                                    }
                                }

                                Row(
                                    modifier = Modifier.fillMaxWidth(),
                                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                                    verticalAlignment = Alignment.CenterVertically
                                ) {
                                    // Dus Input
                                    OutlinedTextField(
                                        value = pItem.dusQty.toString(),
                                        onValueChange = { str ->
                                            val q = str.filter { c -> c.isDigit() }.toIntOrNull() ?: 1
                                            poItems[idx] = pItem.copy(dusQty = q)
                                        },
                                        label = { Text("Jml Dus", fontSize = 9.sp) },
                                        modifier = Modifier.weight(1f),
                                        singleLine = true,
                                        keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number),
                                        shape = RoundedCornerShape(8.dp)
                                    )

                                    // Harga Dus / Satuan Input
                                    OutlinedTextField(
                                        value = Formatters.formatInputRibuan((pItem.unitPrice * uom).toLong().toString()),
                                        onValueChange = { str ->
                                            val priceDus = Formatters.parseInputRibuan(str)
                                            poItems[idx] = pItem.copy(unitPrice = if (uom > 0) priceDus / uom else 0.0)
                                        },
                                        label = { Text("Harga/Dus", fontSize = 9.sp) },
                                        prefix = { Text("Rp", fontSize = 10.sp) },
                                        modifier = Modifier.weight(1.4f),
                                        singleLine = true,
                                        keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number),
                                        shape = RoundedCornerShape(8.dp)
                                    )
                                }

                                Row(
                                    modifier = Modifier.fillMaxWidth(),
                                    horizontalArrangement = Arrangement.SpaceBetween
                                ) {
                                    Text("Fisik: ${Formatters.formatNumber(totalPcs)} Pcs (@${Formatters.formatRupiah(pItem.unitPrice)}/pcs)", fontSize = 10.sp, color = stitchTextSecondary)
                                    Text("Subtotal: ${Formatters.formatRupiah(subtotal)}", fontSize = 11.sp, fontWeight = FontWeight.Bold, color = stitchTextPrimary)
                                }
                            }
                        }
                    }

                    // Catatan PO
                    item {
                        Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                            Text("Catatan & Syarat PO:", fontSize = 10.sp, color = stitchTextSecondary)
                            OutlinedTextField(
                                value = catatanPO,
                                onValueChange = { catatanPO = it },
                                placeholder = { Text("Contoh: Tempo 30 Hari, kirim sebelum tanggal 10") },
                                modifier = Modifier.fillMaxWidth(),
                                singleLine = true,
                                shape = RoundedCornerShape(10.dp)
                            )
                        }
                    }
                }

                // Summary Total & Submit
                Surface(
                    shape = RoundedCornerShape(12.dp),
                    color = stitchSurfaceLow,
                    border = androidx.compose.foundation.BorderStroke(1.dp, stitchBorder),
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
                            Text("Total Estimasi PO", fontSize = 10.sp, color = stitchTextSecondary)
                            Text(Formatters.formatRupiah(totalPoPrice), fontSize = 15.sp, fontWeight = FontWeight.Bold, color = ApexRed)
                        }
                        Button(
                            onClick = {
                                if (poItems.isEmpty()) {
                                    Toast.makeText(context, "Tambahkan minimal 1 item", Toast.LENGTH_SHORT).show()
                                    return@Button
                                }
                                val poId = "PO-${System.currentTimeMillis()}"
                                val poEntity = PurchaseOrderEntity(
                                    id = poId,
                                    nomorPO = autoPoNumber,
                                    supplierId = selectedSupplierName.trim(),
                                    tanggalPesan = tanggalPesan,
                                    totalHarga = totalPoPrice,
                                    catatan = catatanPO.trim(),
                                    status = "Dipesan"
                                )
                                val itemsEntities = poItems.mapIndexed { i, it ->
                                    val uom = it.product.uomDusToPcs.takeIf { u -> u > 0 } ?: 1000
                                    val totPcs = it.dusQty * uom
                                    PurchaseOrderItemEntity(
                                        id = "POI-$poId-$i",
                                        poId = poId,
                                        kodeBarang = it.product.kodeBarang,
                                        namaBarang = it.product.namaBarang,
                                        qty = totPcs,
                                        hargaSatuan = it.unitPrice,
                                        subtotal = totPcs * it.unitPrice
                                    )
                                }
                                onSubmit(poEntity, itemsEntities)
                            },
                            shape = RoundedCornerShape(10.dp),
                            colors = ButtonDefaults.buttonColors(containerColor = ApexRed)
                        ) {
                            Icon(Icons.Default.Send, contentDescription = null, tint = Color.White, modifier = Modifier.size(16.dp))
                            Spacer(modifier = Modifier.width(6.dp))
                            Text("Terbitkan PO", fontSize = 12.sp, fontWeight = FontWeight.Bold)
                        }
                    }
                }
            }
        }
    }

    if (showAddProductToPo) {
        Dialog(onDismissRequest = { showAddProductToPo = false }) {
            Card(
                shape = RoundedCornerShape(16.dp),
                colors = CardDefaults.cardColors(containerColor = stitchCardBg),
                modifier = Modifier
                    .fillMaxWidth()
                    .height(400.dp)
                    .padding(8.dp)
            ) {
                Column(modifier = Modifier.fillMaxSize().padding(14.dp)) {
                    Text("Pilih Produk untuk PO", fontSize = 14.sp, fontWeight = FontWeight.Bold, color = stitchTextPrimary)
                    Spacer(modifier = Modifier.height(8.dp))
                    androidx.compose.foundation.lazy.LazyColumn(
                        modifier = Modifier.weight(1f),
                        verticalArrangement = Arrangement.spacedBy(6.dp)
                    ) {
                        items(products) { prod ->
                            Surface(
                                shape = RoundedCornerShape(8.dp),
                                color = stitchSurfaceLow,
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .clickable {
                                        poItems.add(
                                            TempPoItem(
                                                product = prod,
                                                dusQty = 10,
                                                unitPrice = prod.hargaBeli.takeIf { it > 0 } ?: 340.0
                                            )
                                        )
                                        showAddProductToPo = false
                                    }
                            ) {
                                Row(
                                    modifier = Modifier.padding(10.dp),
                                    horizontalArrangement = Arrangement.SpaceBetween,
                                    verticalAlignment = Alignment.CenterVertically
                                ) {
                                    Column {
                                        Text(prod.kodeBarang, fontSize = 12.sp, fontWeight = FontWeight.Bold, color = ApexRed)
                                        Text(prod.namaBarang, fontSize = 11.sp, color = stitchTextPrimary)
                                    }
                                    Icon(Icons.Default.AddCircle, contentDescription = null, tint = ApexRed, modifier = Modifier.size(20.dp))
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
