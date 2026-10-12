package com.gudangku.admin.ui.screens.stock

import android.app.Activity
import android.app.DatePickerDialog
import android.content.Context
import android.net.Uri
import android.widget.Toast
import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Locale
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.IntentSenderRequest
import androidx.activity.result.PickVisualMediaRequest
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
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
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import coil.compose.AsyncImage
import com.google.mlkit.vision.documentscanner.GmsDocumentScannerOptions
import com.google.mlkit.vision.documentscanner.GmsDocumentScanning
import com.google.mlkit.vision.documentscanner.GmsDocumentScanningResult
import com.gudangku.admin.data.local.entities.ProductEntity
import com.gudangku.admin.ui.theme.*
import com.gudangku.admin.utils.Formatters
import com.gudangku.admin.utils.OcrSuratJalanHelper
import com.gudangku.admin.utils.OcrSuratJalanLine
import com.gudangku.admin.utils.OcrSuratJalanResult
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.io.File

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun ScanSuratJalanTabContent(
    viewModel: StockViewModel,
    products: List<ProductEntity>,
    cardBg: Color,
    subCardBg: Color,
    borderCol: Color,
    textPrimary: Color,
    textSecondary: Color,
    textTertiary: Color,
    onRestockSuccess: () -> Unit = {}
) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()

    var isOcrProcessing by remember { mutableStateOf(false) }
    var ocrResult by remember { mutableStateOf<OcrSuratJalanResult?>(null) }
    var isRawTextExpanded by remember { mutableStateOf(false) }
    var showImageZoomDialog by remember { mutableStateOf(false) }
    var imageRotation by remember { mutableStateOf(0f) }
    var zoomRotation by remember { mutableStateOf(0f) }

    var noSuratJalan by remember { mutableStateOf("") }
    var supplierName by remember { mutableStateOf("") }
    var tanggalStr by remember { mutableStateOf(Formatters.getCurrentDateStr()) }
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
    var showSupplierDropdown by remember { mutableStateOf(false) }

    val suppliers by viewModel.suppliers.collectAsState()

    var confirmedLines by remember { mutableStateOf<List<OcrSuratJalanLine>>(emptyList()) }
    var activePickingLineId by remember { mutableStateOf<String?>(null) }
    var showLineProductPicker by remember { mutableStateOf(false) }
    var searchQuery by remember { mutableStateOf("") }

    // Helper: process image with ML Kit Text Recognition
    fun processSuratJalanImage(uri: Uri) {
        isOcrProcessing = true
        scope.launch {
            try {
                val result = OcrSuratJalanHelper.parseSuratJalanImage(context, uri, products)
                ocrResult = result
                noSuratJalan = result.nomorSuratJalan ?: ""
                supplierName = result.supplierName ?: ""
                if (!result.tanggal.isNullOrBlank()) {
                    tanggalStr = result.tanggal
                }
                confirmedLines = result.detectedLines
                if (result.detectedLines.isEmpty()) {
                    Toast.makeText(
                        context,
                        "Teks terbaca namun tidak ada baris barang otomatis. Silakan tambah baris manual.",
                        Toast.LENGTH_LONG
                    ).show()
                } else {
                    val ambiguousCount = result.detectedLines.count { it.isAmbiguous }
                    val message = if (ambiguousCount > 0) {
                        "Ditemukan ${result.detectedLines.size} baris ($ambiguousCount perlu dicek kembali)"
                    } else {
                        "Berhasil mendeteksi ${result.detectedLines.size} baris barang dari Surat Jalan"
                    }
                    Toast.makeText(context, message, Toast.LENGTH_SHORT).show()
                }
            } catch (e: Exception) {
                Toast.makeText(context, "Gagal memproses gambar: ${e.message}", Toast.LENGTH_LONG).show()
            } finally {
                isOcrProcessing = false
            }
        }
    }

    // 1. Google Play Services Document Scanner
    val scannerOptions = remember {
        GmsDocumentScannerOptions.Builder()
            .setGalleryImportAllowed(true)
            .setPageLimit(1)
            .setResultFormats(GmsDocumentScannerOptions.RESULT_FORMAT_JPEG)
            .setScannerMode(GmsDocumentScannerOptions.SCANNER_MODE_FULL)
            .build()
    }
    val scannerClient = remember { GmsDocumentScanning.getClient(scannerOptions) }

    val docScannerLauncher = rememberLauncherForActivityResult(
        contract = ActivityResultContracts.StartIntentSenderForResult()
    ) { result ->
        if (result.resultCode == Activity.RESULT_OK) {
            val scanResult = GmsDocumentScanningResult.fromActivityResultIntent(result.data)
            val uri = scanResult?.pages?.firstOrNull()?.imageUri
            if (uri != null) {
                processSuratJalanImage(uri)
            }
        }
    }

    // 2. Fallback / Gallery Photo Picker
    val galleryPickerLauncher = rememberLauncherForActivityResult(
        contract = ActivityResultContracts.PickVisualMedia()
    ) { uri: Uri? ->
        if (uri != null) {
            processSuratJalanImage(uri)
        }
    }

    // 3. Document / File Picker fallback
    val filePickerLauncher = rememberLauncherForActivityResult(
        contract = ActivityResultContracts.GetContent()
    ) { uri: Uri? ->
        if (uri != null) {
            processSuratJalanImage(uri)
        }
    }

    fun launchDocumentScanner() {
        val activity = context as? Activity
        if (activity != null) {
            scannerClient.getStartScanIntent(activity)
                .addOnSuccessListener { intentSender ->
                    docScannerLauncher.launch(
                        IntentSenderRequest.Builder(intentSender).build()
                    )
                }
                .addOnFailureListener { e ->
                    Toast.makeText(
                        context,
                        "Document Scanner tidak tersedia (${e.message}), beralih ke galeri",
                        Toast.LENGTH_SHORT
                    ).show()
                    galleryPickerLauncher.launch(
                        PickVisualMediaRequest(ActivityResultContracts.PickVisualMedia.ImageOnly)
                    )
                }
        } else {
            galleryPickerLauncher.launch(
                PickVisualMediaRequest(ActivityResultContracts.PickVisualMedia.ImageOnly)
            )
        }
    }

    fun addManualLine() {
        val newLine = OcrSuratJalanLine(
            rawLineText = "Baris Manual",
            matchedKodeBarang = null,
            matchedNamaBarang = "Pilih Produk...",
            detectedQty = 1000,
            detectedUom = "Pcs",
            manualSelectedProduct = null,
            hargaBeli = 0.0,
            updateMasterHargaBeli = true,
            isAmbiguous = true,
            matchConfidence = "PERLU_DICEK"
        )
        confirmedLines = confirmedLines + newLine
    }

    Column(
        modifier = Modifier
            .fillMaxSize()
            .verticalScroll(rememberScrollState()),
        verticalArrangement = Arrangement.spacedBy(14.dp)
    ) {
        // =========================================================================
        // 2A. 3 JALUR INPUT DOKUMEN BANNER
        // =========================================================================
        Card(
            modifier = Modifier.fillMaxWidth(),
            shape = RoundedCornerShape(14.dp),
            colors = CardDefaults.cardColors(containerColor = cardBg),
            border = androidx.compose.foundation.BorderStroke(1.dp, borderCol)
        ) {
            Column(
                modifier = Modifier.padding(14.dp),
                verticalArrangement = Arrangement.spacedBy(12.dp)
            ) {
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.SpaceBetween,
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Box(
                            modifier = Modifier
                                .size(36.dp)
                                .clip(RoundedCornerShape(8.dp))
                                .background(ApexRedContainer),
                            contentAlignment = Alignment.Center
                        ) {
                            Icon(Icons.Default.DocumentScanner, contentDescription = null, tint = ApexRedDark, modifier = Modifier.size(20.dp))
                        }
                        Spacer(modifier = Modifier.width(10.dp))
                        Column {
                            Text(
                                text = "Scan Surat Jalan (OCR)",
                                fontSize = 13.sp,
                                fontWeight = FontWeight.Bold,
                                color = textPrimary
                            )
                            Text(
                                text = "Auto crop, enhance & ekstraksi cerdas offline",
                                fontSize = 11.sp,
                                color = textSecondary
                            )
                        }
                    }

                    Surface(
                        shape = RoundedCornerShape(20.dp),
                        color = StitchTertiaryContainer
                    ) {
                        Text(
                            text = "Mode Offline (On-Device OCR)",
                            fontSize = 9.sp,
                            fontWeight = FontWeight.Bold,
                            color = Color(0xFF0F766E),
                            modifier = Modifier.padding(horizontal = 6.dp, vertical = 2.dp)
                        )
                    }
                }

                // 3 Input Buttons Row
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.spacedBy(8.dp)
                ) {
                    // Jalur 1: In-App Document Scanner
                    Button(
                        onClick = { launchDocumentScanner() },
                        modifier = Modifier.weight(1.2f),
                        shape = RoundedCornerShape(10.dp),
                        colors = ButtonDefaults.buttonColors(containerColor = ApexRed),
                        enabled = !isOcrProcessing,
                        contentPadding = PaddingValues(horizontal = 8.dp, vertical = 10.dp)
                    ) {
                        if (isOcrProcessing) {
                            CircularProgressIndicator(modifier = Modifier.size(14.dp), color = Color.White, strokeWidth = 2.dp)
                            Spacer(modifier = Modifier.width(6.dp))
                            Text("Scan...", fontSize = 11.sp, fontWeight = FontWeight.Bold)
                        } else {
                            Icon(Icons.Default.CameraAlt, contentDescription = null, modifier = Modifier.size(16.dp))
                            Spacer(modifier = Modifier.width(6.dp))
                            Text("Scan Kamera", fontSize = 11.sp, fontWeight = FontWeight.Bold)
                        }
                    }

                    // Jalur 2: Dari Galeri / WA
                    FilledTonalButton(
                        onClick = {
                            galleryPickerLauncher.launch(
                                PickVisualMediaRequest(ActivityResultContracts.PickVisualMedia.ImageOnly)
                            )
                        },
                        modifier = Modifier.weight(1f),
                        shape = RoundedCornerShape(10.dp),
                        colors = ButtonDefaults.filledTonalButtonColors(
                            containerColor = subCardBg,
                            contentColor = textPrimary
                        ),
                        enabled = !isOcrProcessing,
                        contentPadding = PaddingValues(horizontal = 8.dp, vertical = 10.dp)
                    ) {
                        Icon(Icons.Default.PhotoLibrary, contentDescription = null, modifier = Modifier.size(16.dp))
                        Spacer(modifier = Modifier.width(4.dp))
                        Text("Galeri / WA", fontSize = 11.sp, fontWeight = FontWeight.SemiBold)
                    }

                    // Jalur 3: Input Manual
                    OutlinedButton(
                        onClick = { addManualLine() },
                        modifier = Modifier.weight(0.9f),
                        shape = RoundedCornerShape(10.dp),
                        colors = ButtonDefaults.outlinedButtonColors(contentColor = textPrimary),
                        contentPadding = PaddingValues(horizontal = 6.dp, vertical = 10.dp)
                    ) {
                        Icon(Icons.Default.EditNote, contentDescription = null, modifier = Modifier.size(16.dp))
                        Spacer(modifier = Modifier.width(4.dp))
                        Text("Manual", fontSize = 11.sp, fontWeight = FontWeight.SemiBold)
                    }
                }
            }
        }

        // =========================================================================
        // 2C. PREVIEW FOTO ASLI DOKUMEN (DENGAN ZOOM)
        // =========================================================================
        if (ocrResult?.imageUri != null) {
            Card(
                modifier = Modifier.fillMaxWidth(),
                shape = RoundedCornerShape(14.dp),
                colors = CardDefaults.cardColors(containerColor = cardBg),
                border = androidx.compose.foundation.BorderStroke(1.dp, borderCol)
            ) {
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(12.dp),
                    horizontalArrangement = Arrangement.SpaceBetween,
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Row(
                        verticalAlignment = Alignment.CenterVertically,
                        modifier = Modifier
                            .weight(1f)
                            .clickable {
                                zoomRotation = imageRotation
                                showImageZoomDialog = true
                            }
                    ) {
                        AsyncImage(
                            model = ocrResult!!.imageUri,
                            contentDescription = "Lampiran Surat Jalan",
                            modifier = Modifier
                                .size(56.dp)
                                .clip(RoundedCornerShape(8.dp))
                                .border(1.dp, borderCol, RoundedCornerShape(8.dp))
                                .graphicsLayer { rotationZ = imageRotation },
                            contentScale = ContentScale.Crop
                        )
                        Spacer(modifier = Modifier.width(12.dp))
                        Column {
                            Text(
                                text = "Foto Dokumen Surat Jalan",
                                fontSize = 12.sp,
                                fontWeight = FontWeight.Bold,
                                color = textPrimary
                            )
                            Text(
                                text = "Ketuk untuk perbesar & cek fisik dokumen",
                                fontSize = 10.sp,
                                color = textSecondary
                            )
                        }
                    }

                    Row(
                        horizontalArrangement = Arrangement.spacedBy(6.dp),
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        IconButton(
                            onClick = { imageRotation = (imageRotation + 90f) % 360f },
                            modifier = Modifier.size(34.dp)
                        ) {
                            Icon(Icons.Default.RotateRight, contentDescription = "Putar 90°", tint = textSecondary, modifier = Modifier.size(18.dp))
                        }

                        OutlinedButton(
                            onClick = {
                                zoomRotation = imageRotation
                                showImageZoomDialog = true
                            },
                            shape = RoundedCornerShape(8.dp),
                            contentPadding = PaddingValues(horizontal = 8.dp, vertical = 4.dp)
                        ) {
                            Icon(Icons.Default.ZoomIn, contentDescription = null, modifier = Modifier.size(14.dp))
                            Spacer(modifier = Modifier.width(4.dp))
                            Text("Zoom", fontSize = 11.sp)
                        }
                    }
                }
            }
        }

        // Collapsible Raw OCR Text
        if (ocrResult != null) {
            Card(
                modifier = Modifier.fillMaxWidth(),
                shape = RoundedCornerShape(12.dp),
                colors = CardDefaults.cardColors(containerColor = subCardBg),
                border = androidx.compose.foundation.BorderStroke(1.dp, borderCol)
            ) {
                Column(modifier = Modifier.padding(12.dp)) {
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .clickable { isRawTextExpanded = !isRawTextExpanded },
                        horizontalArrangement = Arrangement.SpaceBetween,
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Icon(Icons.Default.Notes, contentDescription = null, tint = textSecondary, modifier = Modifier.size(16.dp))
                            Spacer(modifier = Modifier.width(8.dp))
                            Text(
                                text = "Teks Mentah Hasil OCR (${ocrResult?.rawText?.length ?: 0} karakter)",
                                fontSize = 12.sp,
                                fontWeight = FontWeight.SemiBold,
                                color = textPrimary
                            )
                        }
                        Icon(
                            imageVector = if (isRawTextExpanded) Icons.Default.ExpandLess else Icons.Default.ExpandMore,
                            contentDescription = null,
                            tint = textSecondary,
                            modifier = Modifier.size(18.dp)
                        )
                    }

                    AnimatedVisibility(visible = isRawTextExpanded) {
                        Column(modifier = Modifier.padding(top = 8.dp)) {
                            Surface(
                                shape = RoundedCornerShape(8.dp),
                                color = cardBg,
                                border = androidx.compose.foundation.BorderStroke(1.dp, borderCol),
                                modifier = Modifier.fillMaxWidth()
                            ) {
                                Text(
                                    text = ocrResult?.rawText?.ifBlank { "Tidak ada teks terdeteksi" } ?: "",
                                    fontFamily = FontFamily.Monospace,
                                    fontSize = 11.sp,
                                    color = textPrimary,
                                    modifier = Modifier.padding(10.dp)
                                )
                            }
                        }
                    }
                }
            }
        }

        // =========================================================================
        // HEADER METADATA (SUPPLIER, NO SJ, TANGGAL)
        // =========================================================================
        Card(
            modifier = Modifier.fillMaxWidth(),
            shape = RoundedCornerShape(14.dp),
            colors = CardDefaults.cardColors(containerColor = cardBg),
            border = androidx.compose.foundation.BorderStroke(1.dp, borderCol)
        ) {
            Column(
                modifier = Modifier.padding(14.dp),
                verticalArrangement = Arrangement.spacedBy(10.dp)
            ) {
                Text(
                    text = "INFORMASI SURAT JALAN",
                    fontSize = 11.sp,
                    fontWeight = FontWeight.Bold,
                    color = textSecondary
                )

                // Supplier selection with auto-suggest dropdown
                Box(modifier = Modifier.fillMaxWidth()) {
                    OutlinedTextField(
                        value = supplierName,
                        onValueChange = {
                            supplierName = it
                            showSupplierDropdown = true
                        },
                        label = { Text("Nama Supplier / Pabrik", fontSize = 11.sp) },
                        placeholder = { Text("Pilih atau ketik supplier...", fontSize = 11.sp) },
                        trailingIcon = {
                            IconButton(onClick = { showSupplierDropdown = !showSupplierDropdown }) {
                                Icon(Icons.Default.ArrowDropDown, contentDescription = null)
                            }
                        },
                        modifier = Modifier.fillMaxWidth(),
                        singleLine = true,
                        shape = RoundedCornerShape(8.dp)
                    )

                    val filteredSuppliers = suppliers.filter {
                        supplierName.isBlank() || it.nama.contains(supplierName, ignoreCase = true)
                    }

                    DropdownMenu(
                        expanded = showSupplierDropdown && filteredSuppliers.isNotEmpty(),
                        onDismissRequest = { showSupplierDropdown = false },
                        modifier = Modifier.fillMaxWidth(0.9f)
                    ) {
                        filteredSuppliers.forEach { sup ->
                            DropdownMenuItem(
                                text = {
                                    Column {
                                        Text(sup.nama, fontWeight = FontWeight.Bold, fontSize = 12.sp)
                                        val kontak = sup.kontak
                                        if (!kontak.isNullOrBlank()) {
                                            Text(kontak, fontSize = 10.sp, color = textTertiary)
                                        }
                                    }
                                },
                                onClick = {
                                    supplierName = sup.nama
                                    showSupplierDropdown = false
                                }
                            )
                        }
                    }
                }

                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.spacedBy(8.dp)
                ) {
                    OutlinedTextField(
                        value = noSuratJalan,
                        onValueChange = { noSuratJalan = it },
                        label = { Text("No. Surat Jalan", fontSize = 11.sp) },
                        placeholder = { Text("Contoh: SJ-2024-001", fontSize = 11.sp) },
                        modifier = Modifier.weight(1.2f),
                        singleLine = true,
                        shape = RoundedCornerShape(8.dp)
                    )

                    Box(modifier = Modifier.weight(0.9f)) {
                        OutlinedTextField(
                            value = tanggalStr,
                            onValueChange = {},
                            readOnly = true,
                            label = { Text("Tanggal", fontSize = 11.sp) },
                            leadingIcon = { Icon(Icons.Default.CalendarToday, contentDescription = null, tint = ApexRed, modifier = Modifier.size(15.dp)) },
                            trailingIcon = {
                                IconButton(onClick = { datePickerDialog.show() }, modifier = Modifier.size(24.dp)) {
                                    Icon(Icons.Default.DateRange, contentDescription = "Pilih Tanggal", tint = ApexRed, modifier = Modifier.size(16.dp))
                                }
                            },
                            modifier = Modifier.fillMaxWidth(),
                            singleLine = true,
                            shape = RoundedCornerShape(8.dp)
                        )
                        Box(
                            modifier = Modifier
                                .matchParentSize()
                                .clickable { datePickerDialog.show() }
                        )
                    }
                }
            }
        }

        // =========================================================================
        // ITEM CONFIRMATION PER LINE (DENGAN HARGA BELI & PERLU DICEK)
        // =========================================================================
        Card(
            modifier = Modifier.fillMaxWidth(),
            shape = RoundedCornerShape(14.dp),
            colors = CardDefaults.cardColors(containerColor = cardBg),
            border = androidx.compose.foundation.BorderStroke(1.dp, borderCol)
        ) {
            Column(
                modifier = Modifier.padding(14.dp),
                verticalArrangement = Arrangement.spacedBy(12.dp)
            ) {
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.SpaceBetween,
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Column {
                        Text(
                            text = "KONFIRMASI BARIS ITEM (${confirmedLines.size})",
                            fontSize = 11.sp,
                            fontWeight = FontWeight.Bold,
                            color = textSecondary
                        )
                        Text(
                            text = "Verifikasi kecocokan barang, qty & harga beli per baris",
                            fontSize = 10.sp,
                            color = textTertiary
                        )
                    }

                    OutlinedButton(
                        onClick = { addManualLine() },
                        shape = RoundedCornerShape(8.dp),
                        contentPadding = PaddingValues(horizontal = 10.dp, vertical = 4.dp),
                        colors = ButtonDefaults.outlinedButtonColors(contentColor = ApexRed)
                    ) {
                        Icon(Icons.Default.Add, contentDescription = null, modifier = Modifier.size(14.dp))
                        Spacer(modifier = Modifier.width(4.dp))
                        Text("Tambah Baris", fontSize = 11.sp, fontWeight = FontWeight.Bold)
                    }
                }

                if (confirmedLines.isEmpty()) {
                    Box(
                        modifier = Modifier
                            .fillMaxWidth()
                            .padding(vertical = 20.dp),
                        contentAlignment = Alignment.Center
                    ) {
                        Text(
                            text = "Belum ada baris item. Silakan scan dokumen atau klik '+ Tambah Baris'.",
                            fontSize = 12.sp,
                            color = textSecondary
                        )
                    }
                } else {
                    confirmedLines.forEachIndexed { index, line ->
                        val selectedProd = line.manualSelectedProduct ?: products.find { it.kodeBarang == line.matchedKodeBarang }
                        val uomRatio = line.isiPerDus ?: selectedProd?.uomDusToPcs ?: 1000
                        val isDus = line.detectedUom.equals("Dus", ignoreCase = true)
                        val effectivePcs = if (isDus) line.detectedQty * uomRatio else line.detectedQty

                        val isNeedCheck = line.isAmbiguous || selectedProd == null || line.detectedQty <= 0

                        Surface(
                            shape = RoundedCornerShape(10.dp),
                            color = subCardBg,
                            border = androidx.compose.foundation.BorderStroke(
                                1.dp,
                                if (isNeedCheck) AccentAmber else borderCol
                            ),
                            modifier = Modifier.fillMaxWidth()
                        ) {
                            Column(
                                modifier = Modifier.padding(10.dp),
                                verticalArrangement = Arrangement.spacedBy(8.dp)
                            ) {
                                // Status match badge + Raw OCR snippet
                                Row(
                                    modifier = Modifier.fillMaxWidth(),
                                    horizontalArrangement = Arrangement.SpaceBetween,
                                    verticalAlignment = Alignment.CenterVertically
                                ) {
                                    Row(
                                        verticalAlignment = Alignment.CenterVertically,
                                        horizontalArrangement = Arrangement.spacedBy(6.dp)
                                    ) {
                                        // Confidence Status Badge
                                        if (isNeedCheck) {
                                            Surface(
                                                shape = RoundedCornerShape(4.dp),
                                                color = ApexRedContainer
                                            ) {
                                                Row(
                                                    modifier = Modifier.padding(horizontal = 6.dp, vertical = 2.dp),
                                                    verticalAlignment = Alignment.CenterVertically
                                                ) {
                                                    Icon(Icons.Default.Warning, contentDescription = null, tint = ApexRedDark, modifier = Modifier.size(11.dp))
                                                    Spacer(modifier = Modifier.width(3.dp))
                                                    Text(
                                                        text = "PERLU DICEK",
                                                        fontSize = 9.sp,
                                                        fontWeight = FontWeight.Bold,
                                                        color = ApexRedDark
                                                    )
                                                }
                                            }
                                        } else {
                                            Surface(
                                                shape = RoundedCornerShape(4.dp),
                                                color = StitchTertiaryContainer
                                            ) {
                                                Row(
                                                    modifier = Modifier.padding(horizontal = 6.dp, vertical = 2.dp),
                                                    verticalAlignment = Alignment.CenterVertically
                                                ) {
                                                    Icon(Icons.Default.CheckCircle, contentDescription = null, tint = Color(0xFF0F766E), modifier = Modifier.size(11.dp))
                                                    Spacer(modifier = Modifier.width(3.dp))
                                                    Text(
                                                        text = "COCOK (YAKIN)",
                                                        fontSize = 9.sp,
                                                        fontWeight = FontWeight.Bold,
                                                        color = Color(0xFF0F766E)
                                                    )
                                                }
                                            }
                                        }

                                        // OCR snippet
                                        Text(
                                            text = "\"${line.rawLineText.take(28)}\"",
                                            fontSize = 9.sp,
                                            fontFamily = FontFamily.Monospace,
                                            color = textTertiary
                                        )
                                    }

                                    IconButton(
                                        onClick = {
                                            confirmedLines = confirmedLines.filter { it.id != line.id }
                                        },
                                        modifier = Modifier.size(24.dp)
                                    ) {
                                        Icon(
                                            Icons.Default.Delete,
                                            contentDescription = "Hapus Baris",
                                            tint = ApexRed,
                                            modifier = Modifier.size(16.dp)
                                        )
                                    }
                                }

                                // Product Selector Row
                                Surface(
                                    shape = RoundedCornerShape(8.dp),
                                    color = cardBg,
                                    border = androidx.compose.foundation.BorderStroke(1.dp, borderCol),
                                    modifier = Modifier
                                        .fillMaxWidth()
                                        .clickable {
                                            activePickingLineId = line.id
                                            showLineProductPicker = true
                                        }
                                ) {
                                    Row(
                                        modifier = Modifier.padding(8.dp),
                                        horizontalArrangement = Arrangement.SpaceBetween,
                                        verticalAlignment = Alignment.CenterVertically
                                    ) {
                                        Column(modifier = Modifier.weight(1f)) {
                                            Text(
                                                text = selectedProd?.namaBarang ?: line.matchedNamaBarang.ifBlank { "Pilih Produk dari Master..." },
                                                fontSize = 12.sp,
                                                fontWeight = FontWeight.Bold,
                                                color = if (selectedProd != null) textPrimary else ApexRed
                                            )
                                            Text(
                                                text = selectedProd?.let { "${it.kodeBarang} • Stok: ${Formatters.formatNumber(it.stockQty)} pcs" }
                                                    ?: "⚠️ Produk belum cocok, klik untuk pilih produk",
                                                fontSize = 10.sp,
                                                color = if (selectedProd != null) textSecondary else AccentAmber
                                            )
                                        }
                                        Icon(Icons.Default.ArrowDropDown, contentDescription = null, tint = textSecondary)
                                    }
                                }

                                // Qty & Satuan Input Row
                                Row(
                                    modifier = Modifier.fillMaxWidth(),
                                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                                    verticalAlignment = Alignment.CenterVertically
                                ) {
                                    OutlinedTextField(
                                        value = line.detectedQty.toString(),
                                        onValueChange = { newVal ->
                                            val parsed = newVal.filter { c -> c.isDigit() }.toIntOrNull() ?: 0
                                            confirmedLines = confirmedLines.map {
                                                if (it.id == line.id) it.copy(detectedQty = parsed, isAmbiguous = parsed <= 0 || selectedProd == null) else it
                                            }
                                        },
                                        label = { Text("Qty", fontSize = 10.sp) },
                                        singleLine = true,
                                        modifier = Modifier.weight(1.2f),
                                        shape = RoundedCornerShape(8.dp)
                                    )

                                    // Satuan toggle (Pcs / Dus)
                                    Surface(
                                        shape = RoundedCornerShape(8.dp),
                                        color = cardBg,
                                        border = androidx.compose.foundation.BorderStroke(1.dp, borderCol),
                                        modifier = Modifier
                                            .weight(0.8f)
                                            .clickable {
                                                val nextUom = if (isDus) "Pcs" else "Dus"
                                                confirmedLines = confirmedLines.map {
                                                    if (it.id == line.id) it.copy(detectedUom = nextUom) else it
                                                }
                                            }
                                            .padding(vertical = 12.dp),
                                        tonalElevation = 1.dp
                                    ) {
                                        Row(
                                            modifier = Modifier.fillMaxWidth(),
                                            horizontalArrangement = Arrangement.Center,
                                            verticalAlignment = Alignment.CenterVertically
                                        ) {
                                            Text(
                                                text = if (isDus) "Dus" else "Pcs",
                                                fontSize = 12.sp,
                                                fontWeight = FontWeight.Bold,
                                                color = if (isDus) Color(0xFF0F766E) else ApexRed
                                            )
                                            Spacer(modifier = Modifier.width(4.dp))
                                            Icon(Icons.Default.SwapHoriz, contentDescription = null, modifier = Modifier.size(14.dp), tint = textSecondary)
                                        }
                                    }

                                    // Live conversion preview
                                    if (isDus && uomRatio > 1) {
                                        Surface(
                                            shape = RoundedCornerShape(6.dp),
                                            color = StitchTertiaryContainer
                                        ) {
                                            Text(
                                                text = "= ${Formatters.formatNumber(effectivePcs)} pcs (@$uomRatio/dus)",
                                                fontSize = 10.sp,
                                                fontWeight = FontWeight.Bold,
                                                color = Color(0xFF0F766E),
                                                modifier = Modifier.padding(horizontal = 6.dp, vertical = 6.dp)
                                            )
                                        }
                                    }
                                }

                                // Harga Beli Input & Checkbox Update Master
                                Row(
                                    modifier = Modifier.fillMaxWidth(),
                                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                                    verticalAlignment = Alignment.CenterVertically
                                ) {
                                    val currentHargaBeli = if (line.hargaBeli > 0) line.hargaBeli else (selectedProd?.hargaBeli ?: 0.0)

                                    OutlinedTextField(
                                        value = if (currentHargaBeli > 0) Formatters.formatInputRibuan(currentHargaBeli.toLong().toString()) else "",
                                        onValueChange = { newVal ->
                                            val parsed = Formatters.parseInputRibuan(newVal)
                                            confirmedLines = confirmedLines.map {
                                                if (it.id == line.id) it.copy(hargaBeli = parsed) else it
                                            }
                                        },
                                        label = { Text("Harga Beli (Rp/pcs)", fontSize = 10.sp) },
                                        placeholder = { Text("Rp 0", fontSize = 10.sp) },
                                        singleLine = true,
                                        modifier = Modifier.weight(1.2f),
                                        shape = RoundedCornerShape(8.dp)
                                    )

                                    // Checkbox update harga beli master
                                    Row(
                                        modifier = Modifier
                                            .weight(1.3f)
                                            .clickable {
                                                confirmedLines = confirmedLines.map {
                                                    if (it.id == line.id) it.copy(updateMasterHargaBeli = !it.updateMasterHargaBeli) else it
                                                }
                                            },
                                        verticalAlignment = Alignment.CenterVertically
                                    ) {
                                        Checkbox(
                                            checked = line.updateMasterHargaBeli,
                                            onCheckedChange = { checked ->
                                                confirmedLines = confirmedLines.map {
                                                    if (it.id == line.id) it.copy(updateMasterHargaBeli = checked) else it
                                                }
                                            },
                                            colors = CheckboxDefaults.colors(checkedColor = ApexRed)
                                        )
                                        Text(
                                            text = "Update master",
                                            fontSize = 10.sp,
                                            color = textSecondary
                                        )
                                    }
                                }

                                if (line.hargaBeliPerDus != null && line.hargaBeliPerDus > 0) {
                                    Text(
                                        text = "Dokumen: Rp ${Formatters.formatNumber(line.hargaBeliPerDus)} / dus (≈ Rp ${Formatters.formatNumber(line.hargaBeli)} / pcs)",
                                        fontSize = 9.sp,
                                        color = textSecondary,
                                        fontFamily = FontFamily.Monospace
                                    )
                                }
                            }
                        }
                    }
                }
            }
        }

        // =========================================================================
        // SAVE ALL CTA & RESET BUTTONS
        // =========================================================================
        val validItemsToSave = confirmedLines.filter {
            val prod = it.manualSelectedProduct ?: products.find { p -> p.kodeBarang == it.matchedKodeBarang }
            prod != null && it.detectedQty > 0
        }

        Row(
            modifier = Modifier.fillMaxWidth(),
            horizontalArrangement = Arrangement.spacedBy(8.dp)
        ) {
            if (confirmedLines.isNotEmpty() || ocrResult != null) {
                OutlinedButton(
                    onClick = {
                        confirmedLines = emptyList()
                        noSuratJalan = ""
                        supplierName = ""
                        ocrResult = null
                    },
                    shape = RoundedCornerShape(12.dp),
                    colors = ButtonDefaults.outlinedButtonColors(contentColor = textSecondary),
                    modifier = Modifier.weight(0.7f).heightIn(min = 48.dp)
                ) {
                    Text("Batal / Reset", fontSize = 12.sp)
                }
            }

            Button(
                onClick = {
                    if (validItemsToSave.isEmpty()) {
                        Toast.makeText(context, "Tidak ada item valid untuk disimpan. Pastikan produk dipilih dan qty > 0.", Toast.LENGTH_LONG).show()
                        return@Button
                    }

                    scope.launch {
                        // 1. Copy image to internal storage if available
                        var savedImagePath: String? = null
                        val imgUri = ocrResult?.imageUri
                        if (imgUri != null) {
                            savedImagePath = withContext(Dispatchers.IO) {
                                try {
                                    val dir = File(context.filesDir, "surat_jalan")
                                    if (!dir.exists()) dir.mkdirs()
                                    val destFile = File(dir, "sj_${System.currentTimeMillis()}.jpg")
                                    context.contentResolver.openInputStream(imgUri)?.use { input ->
                                        destFile.outputStream().use { output ->
                                            input.copyTo(output)
                                        }
                                    }
                                    destFile.absolutePath
                                } catch (e: Exception) {
                                    null
                                }
                            }
                        }

                        // 2. Prepare detailed items
                        val itemsToRestock = validItemsToSave.map { line ->
                            val prod = line.manualSelectedProduct ?: products.find { it.kodeBarang == line.matchedKodeBarang }!!
                            val isDus = line.detectedUom.equals("Dus", ignoreCase = true)
                            val effectiveQty = if (isDus) line.detectedQty * (prod.uomDusToPcs.takeIf { it > 1 } ?: 1000) else line.detectedQty
                            val finalHargaBeli = if (line.hargaBeli > 0) line.hargaBeli else prod.hargaBeli

                            StockViewModel.DetailedRestockItem(
                                kodeBarang = prod.kodeBarang,
                                qty = effectiveQty,
                                hargaBeliSatuan = finalHargaBeli,
                                updateMasterHargaBeli = line.updateMasterHargaBeli
                            )
                        }

                        val refText = "SJ Restock OCR: ${noSuratJalan.ifBlank { "Auto-${System.currentTimeMillis()}" }} (Supplier: ${supplierName.ifBlank { "Pabrik/Supplier" }})"

                        viewModel.restockBatchDetailed(
                            items = itemsToRestock,
                            tanggal = tanggalStr,
                            referensi = refText,
                            fotoLampiranPath = savedImagePath,
                            onSuccess = { count ->
                                Toast.makeText(context, "Berhasil restock $count jenis barang dari Surat Jalan!", Toast.LENGTH_LONG).show()
                                confirmedLines = emptyList()
                                noSuratJalan = ""
                                supplierName = ""
                                ocrResult = null
                                onRestockSuccess()
                            },
                            onError = { err ->
                                Toast.makeText(context, "Gagal restock: $err", Toast.LENGTH_LONG).show()
                            }
                        )
                    }
                },
                enabled = validItemsToSave.isNotEmpty(),
                shape = RoundedCornerShape(12.dp),
                colors = ButtonDefaults.buttonColors(containerColor = ApexRed),
                modifier = Modifier
                    .weight(1.3f)
                    .heightIn(min = 48.dp)
            ) {
                Icon(Icons.Default.Save, contentDescription = null, modifier = Modifier.size(18.dp))
                Spacer(modifier = Modifier.width(6.dp))
                Text(
                    text = "Simpan Semua (${validItemsToSave.size} Item)",
                    fontWeight = FontWeight.Bold,
                    fontSize = 12.sp
                )
            }
        }

        Spacer(modifier = Modifier.height(40.dp))
    }

    // Modal Product Picker for Line Items
    if (showLineProductPicker && activePickingLineId != null) {
        Dialog(onDismissRequest = { showLineProductPicker = false }) {
            Card(
                modifier = Modifier
                    .fillMaxWidth()
                    .height(480.dp)
                    .padding(8.dp),
                shape = RoundedCornerShape(16.dp),
                colors = CardDefaults.cardColors(containerColor = cardBg)
            ) {
                Column(
                    modifier = Modifier
                        .fillMaxSize()
                        .padding(16.dp)
                ) {
                    Text(
                        text = "Pilih Produk untuk Baris Ini",
                        style = MaterialTheme.typography.titleMedium.copy(fontWeight = FontWeight.Bold, color = textPrimary)
                    )
                    Spacer(modifier = Modifier.height(8.dp))
                    OutlinedTextField(
                        value = searchQuery,
                        onValueChange = { searchQuery = it },
                        placeholder = { Text("Cari kode SKU atau nama barang...", fontSize = 11.sp) },
                        leadingIcon = { Icon(Icons.Default.Search, contentDescription = null, modifier = Modifier.size(18.dp)) },
                        modifier = Modifier.fillMaxWidth(),
                        singleLine = true,
                        shape = RoundedCornerShape(10.dp)
                    )
                    Spacer(modifier = Modifier.height(10.dp))
                    val filteredProds = products.filter {
                        searchQuery.isEmpty() ||
                                it.kodeBarang.contains(searchQuery, ignoreCase = true) ||
                                it.namaBarang.contains(searchQuery, ignoreCase = true)
                    }
                    LazyColumn(
                        modifier = Modifier.weight(1f),
                        verticalArrangement = Arrangement.spacedBy(6.dp)
                    ) {
                        items(filteredProds) { prod ->
                            Row(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .clip(RoundedCornerShape(8.dp))
                                    .background(subCardBg)
                                    .clickable {
                                        confirmedLines = confirmedLines.map {
                                            if (it.id == activePickingLineId) {
                                                it.copy(
                                                    matchedKodeBarang = prod.kodeBarang,
                                                    matchedNamaBarang = prod.namaBarang,
                                                    manualSelectedProduct = prod,
                                                    hargaBeli = if (it.hargaBeli <= 0) prod.hargaBeli else it.hargaBeli,
                                                    isAmbiguous = it.detectedQty <= 0,
                                                    matchConfidence = "YAKIN"
                                                )
                                            } else it
                                        }
                                        showLineProductPicker = false
                                        activePickingLineId = null
                                    }
                                    .padding(10.dp),
                                horizontalArrangement = Arrangement.SpaceBetween,
                                verticalAlignment = Alignment.CenterVertically
                            ) {
                                Column(modifier = Modifier.weight(1f)) {
                                    Text(
                                        text = prod.namaBarang,
                                        fontSize = 12.sp,
                                        fontWeight = FontWeight.Bold,
                                        color = textPrimary
                                    )
                                    Text(
                                        text = "${prod.kodeBarang} • Stok: ${Formatters.formatNumber(prod.stockQty)} pcs • Beli: ${Formatters.formatRupiah(prod.hargaBeli)}",
                                        fontSize = 10.sp,
                                        color = textSecondary
                                    )
                                }
                                Icon(Icons.Default.AddCircle, contentDescription = null, tint = ApexRed, modifier = Modifier.size(18.dp))
                            }
                        }
                    }
                    Spacer(modifier = Modifier.height(8.dp))
                    OutlinedButton(
                        onClick = {
                            showLineProductPicker = false
                            activePickingLineId = null
                        },
                        modifier = Modifier.fillMaxWidth()
                    ) {
                        Text("Tutup", color = textSecondary)
                    }
                }
            }
        }
    }

    // Modal Zoom Foto Surat Jalan
    if (showImageZoomDialog && ocrResult?.imageUri != null) {
        Dialog(
            onDismissRequest = { showImageZoomDialog = false },
            properties = DialogProperties(usePlatformDefaultWidth = false)
        ) {
            Card(
                modifier = Modifier
                    .fillMaxWidth(0.95f)
                    .fillMaxHeight(0.85f)
                    .padding(8.dp),
                shape = RoundedCornerShape(16.dp),
                colors = CardDefaults.cardColors(containerColor = cardBg)
            ) {
                Column(
                    modifier = Modifier
                        .fillMaxSize()
                        .padding(14.dp)
                ) {
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.SpaceBetween,
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Text(
                            text = "Foto Surat Jalan",
                            fontWeight = FontWeight.Bold,
                            fontSize = 14.sp,
                            color = textPrimary
                        )
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            IconButton(onClick = { zoomRotation = (zoomRotation + 90f) % 360f }) {
                                Icon(Icons.Default.RotateRight, contentDescription = "Putar 90°", tint = textSecondary)
                            }
                            IconButton(onClick = { showImageZoomDialog = false }) {
                                Icon(Icons.Default.Close, contentDescription = "Tutup", tint = textSecondary)
                            }
                        }
                    }

                    Spacer(modifier = Modifier.height(8.dp))

                    Box(
                        modifier = Modifier
                            .weight(1f)
                            .fillMaxWidth()
                            .clip(RoundedCornerShape(8.dp))
                            .background(Color.Black),
                        contentAlignment = Alignment.Center
                    ) {
                        AsyncImage(
                            model = ocrResult!!.imageUri,
                            contentDescription = "Zoom Surat Jalan",
                            modifier = Modifier
                                .fillMaxSize()
                                .graphicsLayer { rotationZ = zoomRotation },
                            contentScale = ContentScale.Fit
                        )
                    }

                    Spacer(modifier = Modifier.height(10.dp))

                    Button(
                        onClick = { showImageZoomDialog = false },
                        modifier = Modifier.fillMaxWidth(),
                        colors = ButtonDefaults.buttonColors(containerColor = ApexRed)
                    ) {
                        Text("Tutup Preview Foto")
                    }
                }
            }
        }
    }
}
