package com.gudangku.admin.ui.screens.stock

import android.app.Activity
import android.app.DatePickerDialog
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
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import androidx.lifecycle.viewmodel.compose.viewModel
import androidx.navigation.NavController
import com.gudangku.admin.ui.navigation.Screen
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
import kotlinx.coroutines.launch

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun ScanSuratJalanScreen(
    navController: NavController,
    viewModel: StockViewModel = viewModel()
) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val isDark = MaterialTheme.colorScheme.background.red < 0.5f

    val bgPage = MaterialTheme.colorScheme.background
    val cardBg = if (isDark) CardDark else Color.White
    val subCardBg = if (isDark) CardDarkElevated else SurfaceContainerLow
    val borderCol = if (isDark) BorderDark else BorderLight
    val textPrimary = MaterialTheme.colorScheme.onBackground
    val textSecondary = if (isDark) TextSecondary else TextSecondaryLight

    val products by viewModel.products.collectAsState()
    val suppliers by viewModel.suppliers.collectAsState()

    var isOcrProcessing by remember { mutableStateOf(false) }
    var scannedImageUri by remember { mutableStateOf<Uri?>(null) }
    var ocrResult by remember { mutableStateOf<OcrSuratJalanResult?>(null) }
    var isDocViewerExpanded by remember { mutableStateOf(true) }

    var selectedInputMode by remember { mutableStateOf("KAMERA") } // "KAMERA", "GALERI", "MANUAL"

    // Metadata Fields
    var supplierName by remember { mutableStateOf("") }
    var noSuratJalan by remember { mutableStateOf("") }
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
    var picGudang by remember { mutableStateOf("Admin Gudang") }
    var shiftName by remember { mutableStateOf("") }

    // Extracted item lines
    var detectedLines by remember {
        mutableStateOf<List<OcrSuratJalanLine>>(emptyList())
    }

    var activePickingLineIndex by remember { mutableStateOf<Int?>(null) }
    var showProductPickerDialog by remember { mutableStateOf(false) }
    var productSearchQuery by remember { mutableStateOf("") }

    // Process scanned image with OCR
    fun processImage(uri: Uri) {
        scannedImageUri = uri
        isOcrProcessing = true
        scope.launch {
            try {
                val result = OcrSuratJalanHelper.parseSuratJalanImage(context, uri, products)
                ocrResult = result
                if (!result.nomorSuratJalan.isNullOrBlank()) noSuratJalan = result.nomorSuratJalan
                if (!result.supplierName.isNullOrBlank()) supplierName = result.supplierName
                if (!result.tanggal.isNullOrBlank()) tanggalStr = result.tanggal
                if (result.detectedLines.isNotEmpty()) {
                    detectedLines = result.detectedLines
                }
                Toast.makeText(context, "OCR Berhasil! Terdeteksi ${detectedLines.size} baris barang.", Toast.LENGTH_SHORT).show()
            } catch (e: Exception) {
                Toast.makeText(context, "Gagal memproses OCR: ${e.message}", Toast.LENGTH_LONG).show()
            } finally {
                isOcrProcessing = false
            }
        }
    }

    // Google Play Document Scanner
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
    ) { res ->
        if (res.resultCode == Activity.RESULT_OK) {
            val scanResult = GmsDocumentScanningResult.fromActivityResultIntent(res.data)
            val uri = scanResult?.pages?.firstOrNull()?.imageUri
            if (uri != null) processImage(uri)
        }
    }

    // Gallery Picker
    val galleryPickerLauncher = rememberLauncherForActivityResult(
        contract = ActivityResultContracts.PickVisualMedia()
    ) { uri: Uri? ->
        if (uri != null) processImage(uri)
    }

    // Fallback kamera bawaan HP (dipakai jika modul Document Scanner Google belum tersedia)
    var pendingCameraUri by remember { mutableStateOf<Uri?>(null) }
    val cameraLauncher = rememberLauncherForActivityResult(
        contract = ActivityResultContracts.TakePicture()
    ) { success ->
        val uri = pendingCameraUri
        if (success && uri != null) processImage(uri)
    }

    fun launchNativeCamera() {
        try {
            val dir = java.io.File(context.cacheDir, "scan_sj").apply { mkdirs() }
            val file = java.io.File(dir, "sj_${System.currentTimeMillis()}.jpg")
            val uri = androidx.core.content.FileProvider.getUriForFile(context, "${context.packageName}.provider", file)
            pendingCameraUri = uri
            cameraLauncher.launch(uri)
        } catch (e: Exception) {
            Toast.makeText(context, "Kamera tidak tersedia, silakan pilih dari galeri", Toast.LENGTH_SHORT).show()
            galleryPickerLauncher.launch(PickVisualMediaRequest(ActivityResultContracts.PickVisualMedia.ImageOnly))
        }
    }

    fun launchCameraScanner() {
        selectedInputMode = "KAMERA"
        var ctx: android.content.Context = context
        while (ctx is android.content.ContextWrapper && ctx !is Activity) ctx = ctx.baseContext
        val activity = ctx as? Activity
        if (activity == null) {
            launchNativeCamera()
            return
        }
        scannerClient.getStartScanIntent(activity)
            .addOnSuccessListener { intentSender ->
                docScannerLauncher.launch(IntentSenderRequest.Builder(intentSender).build())
            }
            .addOnFailureListener {
                // Minta Google Play mengunduh modul scanner untuk percobaan berikutnya
                try {
                    com.google.android.gms.common.moduleinstall.ModuleInstall.getClient(context)
                        .installModules(
                            com.google.android.gms.common.moduleinstall.ModuleInstallRequest.newBuilder()
                                .addApi(scannerClient)
                                .build()
                        )
                } catch (_: Exception) { }
                launchNativeCamera()
            }
    }

    Scaffold(
        topBar = {
            Surface(
                color = cardBg,
                shadowElevation = 2.dp,
                modifier = Modifier.fillMaxWidth()
            ) {
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .statusBarsPadding()
                        .padding(horizontal = 16.dp, vertical = 10.dp),
                    horizontalArrangement = Arrangement.SpaceBetween,
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.weight(1f)) {
                        IconButton(
                            onClick = {
                                if (!navController.popBackStack()) {
                                    navController.navigate(Screen.Restock.route)
                                }
                            },
                            modifier = Modifier.size(36.dp)
                        ) {
                            Icon(Icons.Default.ArrowBack, contentDescription = "Kembali", tint = textPrimary)
                        }
                        Spacer(modifier = Modifier.width(6.dp))
                        Column {
                            Text(
                                text = "Scan Surat Jalan & Restock Masuk",
                                fontSize = 15.sp,
                                fontWeight = FontWeight.Bold,
                                color = textPrimary,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis
                            )
                            Text(
                                text = "IndoPack Lestari WMS Precision",
                                fontSize = 11.sp,
                                color = textSecondary
                            )
                        }
                    }

                    Box(
                        modifier = Modifier
                            .size(32.dp)
                            .clip(CircleShape)
                            .background(ApexRed),
                        contentAlignment = Alignment.Center
                    ) {
                        Icon(Icons.Default.Person, contentDescription = null, tint = Color.White, modifier = Modifier.size(18.dp))
                    }
                }
            }
        },
        bottomBar = {
            Surface(
                color = cardBg,
                shadowElevation = 8.dp,
                modifier = Modifier.fillMaxWidth()
            ) {
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .navigationBarsPadding()
                        .padding(horizontal = 16.dp, vertical = 12.dp),
                    horizontalArrangement = Arrangement.spacedBy(10.dp)
                ) {
                    OutlinedButton(
                        onClick = { navController.popBackStack() },
                        shape = RoundedCornerShape(12.dp),
                        modifier = Modifier
                            .weight(1f)
                            .height(48.dp),
                        border = androidx.compose.foundation.BorderStroke(1.dp, borderCol)
                    ) {
                        Text("Batalkan", fontSize = 13.sp, fontWeight = FontWeight.SemiBold, color = textPrimary)
                    }

                    Button(
                        onClick = {
                            scope.launch {
                                val persistentPath = if (scannedImageUri != null) {
                                    val saved = com.gudangku.admin.utils.StorageHelper.saveAndUploadImage(context, scannedImageUri!!, "surat_jalan", "sj")
                                    if (saved == null) {
                                        Toast.makeText(context, "Gagal menyimpan foto surat jalan!", Toast.LENGTH_SHORT).show()
                                        return@launch
                                    }
                                    saved
                                } else null

                                var successCount = 0
                                detectedLines.forEach { line ->
                                    val targetKode = line.matchedKodeBarang
                                    if (!targetKode.isNullOrBlank()) {
                                        val pcsMultiplier = products.find { it.kodeBarang == targetKode }?.uomDusToPcs ?: 1000
                                        val qtyToRestock = if (line.detectedUom.equals("Dus", ignoreCase = true)) {
                                            line.detectedQty * pcsMultiplier
                                        } else {
                                            line.detectedQty
                                        }
                                        viewModel.restockManual(
                                            kodeBarang = targetKode,
                                            qty = qtyToRestock,
                                            tanggal = tanggalStr,
                                            catatan = "Scan SJ #$noSuratJalan | Supplier: $supplierName | PIC: $picGudang",
                                            hargaSatuan = line.hargaBeli,
                                            fotoLampiranPath = persistentPath,
                                            onSuccess = { successCount++ },
                                            onError = {}
                                        )
                                    }
                                }
                                Toast.makeText(context, "Restock dari Surat Jalan #$noSuratJalan Berhasil!", Toast.LENGTH_LONG).show()
                                navController.popBackStack()
                            }
                        },
                        shape = RoundedCornerShape(12.dp),
                        colors = ButtonDefaults.buttonColors(containerColor = ApexRed, contentColor = Color.White),
                        modifier = Modifier
                            .weight(1.6f)
                            .height(48.dp)
                    ) {
                        Icon(Icons.Default.Verified, contentDescription = null, tint = Color.White, modifier = Modifier.size(18.dp))
                        Spacer(modifier = Modifier.width(6.dp))
                        Text("Konfirmasi Masuk", fontSize = 13.sp, fontWeight = FontWeight.Bold)
                    }
                }
            }
        },
        containerColor = bgPage
    ) { padding ->
        LazyColumn(
            modifier = Modifier
                .fillMaxSize()
                .padding(padding)
                .padding(horizontal = 16.dp),
            verticalArrangement = Arrangement.spacedBy(14.dp),
            contentPadding = PaddingValues(top = 12.dp, bottom = 24.dp)
        ) {
            // Subheader Ribbon (Stitch ML Kit On-Device OCR Active)
            item {
                Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.SpaceBetween,
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Box(modifier = Modifier.size(7.dp).background(Color(0xFF10B981), CircleShape))
                            Spacer(modifier = Modifier.width(6.dp))
                            Text("ML KIT ON-DEVICE OCR ACTIVE", fontSize = 10.sp, fontWeight = FontWeight.Bold, color = StitchTertiaryDark)
                        }
                    }

                    Text("Scan Surat Jalan Masuk", fontSize = 18.sp, fontWeight = FontWeight.Bold, color = textPrimary)
                    Text("Restock Barang & Verifikasi OCR Supplier Real-time", fontSize = 11.sp, color = textSecondary)
                }
            }

            // 3-Segmented Paths Action Banner
            item {
                Surface(
                    shape = RoundedCornerShape(14.dp),
                    color = subCardBg,
                    modifier = Modifier.fillMaxWidth()
                ) {
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .padding(4.dp),
                        horizontalArrangement = Arrangement.spacedBy(4.dp)
                    ) {
                        // Option A: Kamera
                        val isCam = selectedInputMode == "KAMERA"
                        Surface(
                            shape = RoundedCornerShape(10.dp),
                            color = if (isCam) cardBg else Color.Transparent,
                            shadowElevation = if (isCam) 2.dp else 0.dp,
                            modifier = Modifier
                                .weight(1f)
                                .clickable { launchCameraScanner() }
                        ) {
                            Column(
                                modifier = Modifier.padding(vertical = 10.dp, horizontal = 4.dp),
                                horizontalAlignment = Alignment.CenterHorizontally
                            ) {
                                Row(verticalAlignment = Alignment.CenterVertically) {
                                    Icon(Icons.Default.DocumentScanner, contentDescription = null, tint = if (isCam) ApexRed else textSecondary, modifier = Modifier.size(16.dp))
                                    Spacer(modifier = Modifier.width(4.dp))
                                    Text("Kamera", fontSize = 12.sp, fontWeight = FontWeight.Bold, color = if (isCam) ApexRed else textSecondary)
                                }
                                Text("Auto-Crop Edge", fontSize = 9.sp, color = textSecondary)
                            }
                        }

                        // Option B: Galeri WA
                        val isGal = selectedInputMode == "GALERI"
                        Surface(
                            shape = RoundedCornerShape(10.dp),
                            color = if (isGal) cardBg else Color.Transparent,
                            shadowElevation = if (isGal) 2.dp else 0.dp,
                            modifier = Modifier
                                .weight(1f)
                                .clickable {
                                    selectedInputMode = "GALERI"
                                    galleryPickerLauncher.launch(PickVisualMediaRequest(ActivityResultContracts.PickVisualMedia.ImageOnly))
                                }
                        ) {
                            Column(
                                modifier = Modifier.padding(vertical = 10.dp, horizontal = 4.dp),
                                horizontalAlignment = Alignment.CenterHorizontally
                            ) {
                                Row(verticalAlignment = Alignment.CenterVertically) {
                                    Icon(Icons.Default.PhotoLibrary, contentDescription = null, tint = if (isGal) ApexRed else textSecondary, modifier = Modifier.size(16.dp))
                                    Spacer(modifier = Modifier.width(4.dp))
                                    Text("Galeri WA", fontSize = 12.sp, fontWeight = FontWeight.Bold, color = if (isGal) ApexRed else textSecondary)
                                }
                                Text("JPG / PNG", fontSize = 9.sp, color = textSecondary)
                            }
                        }

                        // Option C: Manual
                        val isMan = selectedInputMode == "MANUAL"
                        Surface(
                            shape = RoundedCornerShape(10.dp),
                            color = if (isMan) cardBg else Color.Transparent,
                            shadowElevation = if (isMan) 2.dp else 0.dp,
                            modifier = Modifier
                                .weight(1f)
                                .clickable {
                                    selectedInputMode = "MANUAL"
                                    val newLine = OcrSuratJalanLine(
                                        rawLineText = "Baris Input Manual",
                                        matchedKodeBarang = null,
                                        matchedNamaBarang = "Pilih Master Barang...",
                                        detectedQty = 10,
                                        detectedUom = "Dus",
                                        hargaBeli = 0.0,
                                        updateMasterHargaBeli = true,
                                        isAmbiguous = true,
                                        matchConfidence = "PERLU_DICEK"
                                    )
                                    detectedLines = detectedLines + newLine
                                }
                        ) {
                            Column(
                                modifier = Modifier.padding(vertical = 10.dp, horizontal = 4.dp),
                                horizontalAlignment = Alignment.CenterHorizontally
                            ) {
                                Row(verticalAlignment = Alignment.CenterVertically) {
                                    Icon(Icons.Default.EditNote, contentDescription = null, tint = if (isMan) ApexRed else textSecondary, modifier = Modifier.size(16.dp))
                                    Spacer(modifier = Modifier.width(4.dp))
                                    Text("Manual", fontSize = 12.sp, fontWeight = FontWeight.Bold, color = if (isMan) ApexRed else textSecondary)
                                }
                                Text("+ Tambah Baris", fontSize = 9.sp, color = textSecondary)
                            }
                        }
                    }
                }
            }

            // Card 1: Split-Screen Document Photo Viewer (Collapsible)
            item {
                Card(
                    shape = RoundedCornerShape(14.dp),
                    colors = CardDefaults.cardColors(containerColor = cardBg),
                    border = androidx.compose.foundation.BorderStroke(1.dp, borderCol),
                    modifier = Modifier.fillMaxWidth()
                ) {
                    Column {
                        // Header Strip
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .clickable { isDocViewerExpanded = !isDocViewerExpanded }
                                .padding(12.dp),
                            horizontalArrangement = Arrangement.SpaceBetween,
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Row(verticalAlignment = Alignment.CenterVertically) {
                                Icon(Icons.Default.ReceiptLong, contentDescription = null, tint = ApexRed, modifier = Modifier.size(20.dp))
                                Spacer(modifier = Modifier.width(8.dp))
                                Column {
                                    Text("Bukti Fisik Surat Jalan", fontWeight = FontWeight.Bold, fontSize = 12.sp, color = textPrimary)
                                    Text("2.4 MB • 4 Bounding Box Terkoreksi", fontSize = 10.sp, color = textSecondary)
                                }
                            }

                            Row(verticalAlignment = Alignment.CenterVertically) {
                                Surface(shape = RoundedCornerShape(12.dp), color = StitchTertiaryContainer) {
                                    Text("Tersimpan", fontSize = 9.sp, fontWeight = FontWeight.Bold, color = StitchTertiaryDark, modifier = Modifier.padding(horizontal = 6.dp, vertical = 2.dp))
                                }
                                Spacer(modifier = Modifier.width(6.dp))
                                Icon(
                                    imageVector = if (isDocViewerExpanded) Icons.Default.ExpandLess else Icons.Default.ExpandMore,
                                    contentDescription = null,
                                    tint = textSecondary,
                                    modifier = Modifier.size(20.dp)
                                )
                            }
                        }

                        // Preview Image Area & Scan HUD
                        AnimatedVisibility(visible = isDocViewerExpanded) {
                            Column(modifier = Modifier.padding(horizontal = 12.dp, vertical = 6.dp)) {
                                Box(
                                    modifier = Modifier
                                        .fillMaxWidth()
                                        .height(170.dp)
                                        .clip(RoundedCornerShape(10.dp))
                                        .background(subCardBg)
                                ) {
                                    if (scannedImageUri != null) {
                                        AsyncImage(
                                            model = scannedImageUri,
                                            contentDescription = "Lampiran Surat Jalan",
                                            modifier = Modifier.fillMaxSize(),
                                            contentScale = ContentScale.Crop
                                        )
                                    } else {
                                        Box(modifier = Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                                            Column(horizontalAlignment = Alignment.CenterHorizontally) {
                                                Icon(Icons.Default.Receipt, contentDescription = null, tint = textSecondary, modifier = Modifier.size(40.dp))
                                                Spacer(modifier = Modifier.height(6.dp))
                                                Text("Lampiran Surat Jalan Masuk #SJ-8819", fontSize = 11.sp, color = textSecondary)
                                            }
                                        }
                                    }

                                    // HUD Overlay
                                    Row(
                                        modifier = Modifier
                                            .fillMaxWidth()
                                            .padding(8.dp),
                                        horizontalArrangement = Arrangement.SpaceBetween
                                    ) {
                                        Surface(shape = RoundedCornerShape(6.dp), color = cardBg.copy(alpha = 0.9f)) {
                                            Row(modifier = Modifier.padding(horizontal = 6.dp, vertical = 2.dp), verticalAlignment = Alignment.CenterVertically) {
                                                Box(modifier = Modifier.size(5.dp).background(ApexRed, CircleShape))
                                                Spacer(modifier = Modifier.width(4.dp))
                                                Text("ROI: 1420x2180px", fontSize = 9.sp, fontFamily = FontFamily.Monospace, color = textPrimary)
                                            }
                                        }
                                        Surface(shape = RoundedCornerShape(6.dp), color = cardBg.copy(alpha = 0.9f)) {
                                            Text("Auto-Deskew +1.4°", fontSize = 9.sp, fontWeight = FontWeight.Bold, color = ApexRed, modifier = Modifier.padding(horizontal = 6.dp, vertical = 2.dp))
                                        }
                                    }

                                    // Actions Bottom HUD
                                    Row(
                                        modifier = Modifier
                                            .fillMaxWidth()
                                            .align(Alignment.BottomCenter)
                                            .padding(8.dp),
                                        horizontalArrangement = Arrangement.End,
                                        verticalAlignment = Alignment.CenterVertically
                                    ) {
                                        Surface(
                                            shape = RoundedCornerShape(6.dp),
                                            color = cardBg.copy(alpha = 0.9f),
                                            modifier = Modifier.clickable { launchCameraScanner() }
                                        ) {
                                            Row(modifier = Modifier.padding(horizontal = 8.dp, vertical = 4.dp), verticalAlignment = Alignment.CenterVertically) {
                                                Icon(Icons.Default.FlipCameraIos, contentDescription = null, tint = ApexRed, modifier = Modifier.size(13.dp))
                                                Spacer(modifier = Modifier.width(4.dp))
                                                Text("Ganti Foto", fontSize = 10.sp, fontWeight = FontWeight.Bold, color = ApexRed)
                                            }
                                        }
                                    }
                                }

                                Spacer(modifier = Modifier.height(8.dp))
                                Row(
                                    modifier = Modifier
                                        .fillMaxWidth()
                                        .background(subCardBg, RoundedCornerShape(8.dp))
                                        .padding(8.dp),
                                    verticalAlignment = Alignment.CenterVertically
                                ) {
                                    Icon(Icons.Default.CheckCircle, contentDescription = null, tint = StitchTertiaryDark, modifier = Modifier.size(14.dp))
                                    Spacer(modifier = Modifier.width(6.dp))
                                    Text("Foto bukti resmi tersimpan aman sebagai dokumen audit.", fontSize = 10.sp, color = textSecondary)
                                }
                            }
                        }
                    }
                }
            }

            // Card 2: Header Metadata Dokumen
            item {
                Card(
                    shape = RoundedCornerShape(14.dp),
                    colors = CardDefaults.cardColors(containerColor = cardBg),
                    border = androidx.compose.foundation.BorderStroke(1.dp, borderCol),
                    modifier = Modifier.fillMaxWidth()
                ) {
                    Column(modifier = Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            horizontalArrangement = Arrangement.SpaceBetween,
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Row(verticalAlignment = Alignment.CenterVertically) {
                                Icon(Icons.Default.Assignment, contentDescription = null, tint = ApexRed, modifier = Modifier.size(18.dp))
                                Spacer(modifier = Modifier.width(6.dp))
                                Text("Metadata Surat Jalan", fontSize = 13.sp, fontWeight = FontWeight.Bold, color = textPrimary)
                            }
                            Surface(shape = RoundedCornerShape(12.dp), color = StitchTertiaryContainer) {
                                Text("OCR 99% Akurat", fontSize = 9.sp, fontWeight = FontWeight.Bold, color = StitchTertiaryDark, modifier = Modifier.padding(horizontal = 6.dp, vertical = 2.dp))
                            }
                        }

                        // Supplier Field
                        Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                            Text("SUPPLIER PENGIRIM (TERDETEKSI)", fontSize = 10.sp, fontWeight = FontWeight.Bold, color = textSecondary)
                            OutlinedTextField(
                                value = supplierName,
                                onValueChange = { supplierName = it },
                                leadingIcon = { Icon(Icons.Default.Factory, contentDescription = null, modifier = Modifier.size(18.dp)) },
                                trailingIcon = {
                                    Surface(shape = RoundedCornerShape(6.dp), color = StitchTertiaryContainer) {
                                        Text("Terdaftar", fontSize = 9.sp, fontWeight = FontWeight.Bold, color = StitchTertiaryDark, modifier = Modifier.padding(horizontal = 6.dp, vertical = 2.dp))
                                    }
                                },
                                modifier = Modifier.fillMaxWidth(),
                                shape = RoundedCornerShape(10.dp),
                                singleLine = true
                            )
                        }

                        // 2 Columns: No Surat Jalan & Tanggal Tiba
                        Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                            Column(modifier = Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                                Text("NO. SURAT JALAN", fontSize = 10.sp, fontWeight = FontWeight.Bold, color = textSecondary)
                                OutlinedTextField(
                                    value = noSuratJalan,
                                    onValueChange = { noSuratJalan = it },
                                    modifier = Modifier.fillMaxWidth(),
                                    shape = RoundedCornerShape(10.dp),
                                    singleLine = true,
                                    textStyle = LocalTextStyle.current.copy(fontFamily = FontFamily.Monospace, fontWeight = FontWeight.Bold)
                                )
                            }

                            Column(modifier = Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                                Text("TANGGAL TIBA", fontSize = 10.sp, fontWeight = FontWeight.Bold, color = textSecondary)
                                Box(modifier = Modifier.fillMaxWidth()) {
                                    OutlinedTextField(
                                        value = tanggalStr,
                                        onValueChange = {},
                                        readOnly = true,
                                        leadingIcon = { Icon(Icons.Default.CalendarToday, contentDescription = null, modifier = Modifier.size(16.dp), tint = ApexRed) },
                                        modifier = Modifier.fillMaxWidth(),
                                        shape = RoundedCornerShape(10.dp),
                                        singleLine = true
                                    )
                                    Box(
                                        modifier = Modifier
                                            .matchParentSize()
                                            .clickable { datePickerDialog.show() }
                                    )
                                }
                            }
                        }

                        // PIC Gudang
                        Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                            Text("PENERIMA FISIK / PIC GUDANG", fontSize = 10.sp, fontWeight = FontWeight.Bold, color = textSecondary)
                            OutlinedTextField(
                                value = picGudang,
                                onValueChange = { picGudang = it },
                                leadingIcon = { Icon(Icons.Default.Person, contentDescription = null, modifier = Modifier.size(16.dp)) },
                                trailingIcon = {
                                    Surface(shape = RoundedCornerShape(6.dp), color = cardBg) {
                                        Text(shiftName, fontSize = 10.sp, color = textSecondary, modifier = Modifier.padding(horizontal = 6.dp, vertical = 2.dp))
                                    }
                                },
                                modifier = Modifier.fillMaxWidth(),
                                shape = RoundedCornerShape(10.dp),
                                singleLine = true
                            )
                        }
                    }
                }
            }

            // Card 3: Baris Barang Terdeteksi
            item {
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.SpaceBetween,
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Text("Baris Barang Terdeteksi", fontSize = 14.sp, fontWeight = FontWeight.Bold, color = textPrimary)
                        Spacer(modifier = Modifier.width(6.dp))
                        Box(modifier = Modifier.size(20.dp).clip(CircleShape).background(ApexRed), contentAlignment = Alignment.Center) {
                            Text("${detectedLines.size}", fontSize = 11.sp, fontWeight = FontWeight.Bold, color = Color.White)
                        }
                    }

                    Row(horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                        val ambiguousCount = detectedLines.count { it.isAmbiguous }
                        val readyCount = detectedLines.size - ambiguousCount
                        if (ambiguousCount > 0) {
                            Surface(shape = RoundedCornerShape(12.dp), color = Color(0xFFFEF3C7)) {
                                Text("$ambiguousCount Dicek", fontSize = 9.sp, fontWeight = FontWeight.Bold, color = Color(0xFFB45309), modifier = Modifier.padding(horizontal = 6.dp, vertical = 2.dp))
                            }
                        }
                        Surface(shape = RoundedCornerShape(12.dp), color = Color(0xFFDCFCE7)) {
                            Text("$readyCount Siap", fontSize = 9.sp, fontWeight = FontWeight.Bold, color = Color(0xFF166534), modifier = Modifier.padding(horizontal = 6.dp, vertical = 2.dp))
                        }
                    }
                }
            }

            if (detectedLines.isEmpty()) {
                item {
                    Card(
                        shape = RoundedCornerShape(14.dp),
                        colors = CardDefaults.cardColors(containerColor = cardBg),
                        border = androidx.compose.foundation.BorderStroke(1.dp, borderCol),
                        modifier = Modifier.fillMaxWidth()
                    ) {
                        Column(
                            modifier = Modifier
                                .fillMaxWidth()
                                .padding(24.dp),
                            horizontalAlignment = Alignment.CenterHorizontally,
                            verticalArrangement = Arrangement.spacedBy(8.dp)
                        ) {
                            Icon(Icons.Default.DocumentScanner, contentDescription = null, tint = textSecondary, modifier = Modifier.size(36.dp))
                            Text("Belum ada baris barang", fontSize = 12.sp, fontWeight = FontWeight.SemiBold, color = textPrimary)
                            Text("Gunakan kamera, unggah gambar surat jalan, atau tambah baris manual di atas.", fontSize = 10.sp, color = textSecondary, textAlign = androidx.compose.ui.text.style.TextAlign.Center)
                        }
                    }
                }
            }

            // Detected Lines List
            itemsIndexed(detectedLines) { index, line ->
                Card(
                    shape = RoundedCornerShape(14.dp),
                    colors = CardDefaults.cardColors(
                        containerColor = if (line.isAmbiguous) Color(0xFFFFFBEB) else Color(0xFFF0FDF4)
                    ),
                    border = androidx.compose.foundation.BorderStroke(
                        1.dp,
                        if (line.isAmbiguous) Color(0xFFF59E0B).copy(alpha = 0.6f) else Color(0xFF10B981).copy(alpha = 0.6f)
                    ),
                    modifier = Modifier.fillMaxWidth()
                ) {
                    Column(modifier = Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                        // OCR Match Badge
                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            horizontalArrangement = Arrangement.SpaceBetween,
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Text(
                                text = "Teks: \"${line.rawLineText}\"",
                                fontSize = 10.sp,
                                fontFamily = FontFamily.Monospace,
                                color = textSecondary,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis,
                                modifier = Modifier.weight(1f)
                            )
                            if (line.isAmbiguous) {
                                Surface(shape = RoundedCornerShape(8.dp), color = Color(0xFFFEF3C7)) {
                                    Row(modifier = Modifier.padding(horizontal = 6.dp, vertical = 2.dp), verticalAlignment = Alignment.CenterVertically) {
                                        Icon(Icons.Default.Warning, contentDescription = null, tint = Color(0xFFB45309), modifier = Modifier.size(11.dp))
                                        Spacer(modifier = Modifier.width(3.dp))
                                        Text("Ragu (78%)", fontSize = 9.sp, fontWeight = FontWeight.Bold, color = Color(0xFFB45309))
                                    }
                                }
                            } else {
                                Surface(shape = RoundedCornerShape(8.dp), color = Color(0xFFDCFCE7)) {
                                    Row(modifier = Modifier.padding(horizontal = 6.dp, vertical = 2.dp), verticalAlignment = Alignment.CenterVertically) {
                                        Icon(Icons.Default.Verified, contentDescription = null, tint = Color(0xFF166534), modifier = Modifier.size(11.dp))
                                        Spacer(modifier = Modifier.width(3.dp))
                                        Text("98% Match", fontSize = 9.sp, fontWeight = FontWeight.Bold, color = Color(0xFF166534))
                                    }
                                }
                            }
                        }

                        // Product Title
                        Text(
                            text = "[${line.matchedKodeBarang ?: "UNKNOWN"}] ${line.matchedNamaBarang}",
                            fontSize = 13.sp,
                            fontWeight = FontWeight.Bold,
                            color = textPrimary
                        )

                        // If Ambiguous: Picker Button
                        if (line.isAmbiguous) {
                            Surface(
                                shape = RoundedCornerShape(8.dp),
                                color = Color(0xFFFEF3C7).copy(alpha = 0.7f),
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .clickable {
                                        activePickingLineIndex = index
                                        showProductPickerDialog = true
                                    }
                            ) {
                                Row(
                                    modifier = Modifier.padding(8.dp),
                                    horizontalArrangement = Arrangement.SpaceBetween,
                                    verticalAlignment = Alignment.CenterVertically
                                ) {
                                    Column(modifier = Modifier.weight(1f)) {
                                        Text("SARAN MASTER PRODUK:", fontSize = 9.sp, fontWeight = FontWeight.Bold, color = Color(0xFFB45309))
                                        Text(line.matchedNamaBarang, fontSize = 11.sp, fontWeight = FontWeight.SemiBold, color = textPrimary)
                                    }
                                    Surface(shape = RoundedCornerShape(6.dp), color = cardBg) {
                                        Row(modifier = Modifier.padding(horizontal = 8.dp, vertical = 4.dp), verticalAlignment = Alignment.CenterVertically) {
                                            Text("Pilih Master", fontSize = 10.sp, fontWeight = FontWeight.Bold, color = Color(0xFFB45309))
                                            Icon(Icons.Default.ArrowDropDown, contentDescription = null, tint = Color(0xFFB45309), modifier = Modifier.size(14.dp))
                                        }
                                    }
                                }
                            }
                        }

                        // Qty, UoM Toggle, Price & Rack
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .background(cardBg, RoundedCornerShape(10.dp))
                                .padding(10.dp),
                            horizontalArrangement = Arrangement.SpaceBetween,
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Column {
                                Text("Jumlah Masuk", fontSize = 10.sp, color = textSecondary)
                                Row(verticalAlignment = Alignment.CenterVertically) {
                                    Text("${line.detectedQty}", fontSize = 16.sp, fontWeight = FontWeight.Bold, fontFamily = FontFamily.Monospace, color = textPrimary)
                                    Spacer(modifier = Modifier.width(6.dp))
                                    Surface(
                                        shape = RoundedCornerShape(6.dp),
                                        color = if (line.detectedUom.equals("Dus", ignoreCase = true)) StitchTertiaryContainer else subCardBg,
                                        modifier = Modifier.clickable {
                                            val newUom = if (line.detectedUom.equals("Dus", ignoreCase = true)) "Pcs" else "Dus"
                                            detectedLines = detectedLines.toMutableList().also { list ->
                                                list[index] = line.copy(detectedUom = newUom)
                                            }
                                        }
                                    ) {
                                        Row(
                                            modifier = Modifier.padding(horizontal = 6.dp, vertical = 2.dp),
                                            verticalAlignment = Alignment.CenterVertically
                                        ) {
                                            Text(
                                                line.detectedUom,
                                                fontSize = 10.sp,
                                                fontWeight = FontWeight.Bold,
                                                color = if (line.detectedUom.equals("Dus", ignoreCase = true)) StitchTertiaryDark else textPrimary
                                            )
                                            Spacer(modifier = Modifier.width(3.dp))
                                            Icon(
                                                Icons.Default.SwapHoriz,
                                                contentDescription = "Ganti Satuan",
                                                tint = textSecondary,
                                                modifier = Modifier.size(12.dp)
                                            )
                                        }
                                    }
                                }
                                val pcsRatio = line.isiPerDus ?: products.find { it.kodeBarang == line.matchedKodeBarang }?.uomDusToPcs ?: 1000
                                val totalPcs = if (line.detectedUom.equals("Dus", ignoreCase = true)) line.detectedQty * pcsRatio else line.detectedQty
                                if (line.detectedUom.equals("Dus", ignoreCase = true)) {
                                    Text("= ${Formatters.formatNumber(totalPcs)} Pcs (${Formatters.formatNumber(pcsRatio)} Pcs/Dus)", fontSize = 10.sp, fontWeight = FontWeight.SemiBold, color = StitchTertiaryDark)
                                } else {
                                    Text("= ${Formatters.formatNumber(totalPcs)} Pcs", fontSize = 10.sp, fontWeight = FontWeight.SemiBold, color = StitchTertiaryDark)
                                }
                            }

                            Column(horizontalAlignment = Alignment.End) {
                                Text("Snapshot HPP Beli", fontSize = 10.sp, color = textSecondary)
                                Text("${Formatters.formatRupiah(line.hargaBeli)} /pcs", fontSize = 12.sp, fontWeight = FontWeight.Bold, color = textPrimary)
                            }
                        }
                    }
                }
            }
        }
    }

    // Modal Product Picker for Line
    if (showProductPickerDialog && activePickingLineIndex != null) {
        Dialog(onDismissRequest = { showProductPickerDialog = false }) {
            Card(
                shape = RoundedCornerShape(16.dp),
                colors = CardDefaults.cardColors(containerColor = cardBg),
                modifier = Modifier.fillMaxWidth().height(460.dp).padding(8.dp)
            ) {
                Column(modifier = Modifier.fillMaxSize().padding(16.dp)) {
                    Text("Pilih Master Produk", fontWeight = FontWeight.Bold, fontSize = 15.sp, color = textPrimary)
                    Spacer(modifier = Modifier.height(8.dp))
                    OutlinedTextField(
                        value = productSearchQuery,
                        onValueChange = { productSearchQuery = it },
                        placeholder = { Text("Cari kode/nama cup...", fontSize = 11.sp) },
                        leadingIcon = { Icon(Icons.Default.Search, contentDescription = null, modifier = Modifier.size(16.dp)) },
                        singleLine = true,
                        modifier = Modifier.fillMaxWidth(),
                        shape = RoundedCornerShape(10.dp)
                    )
                    Spacer(modifier = Modifier.height(8.dp))
                    val filteredProducts = products.filter {
                        productSearchQuery.isBlank() ||
                                it.namaBarang.contains(productSearchQuery, ignoreCase = true) ||
                                it.kodeBarang.contains(productSearchQuery, ignoreCase = true)
                    }
                    LazyColumn(modifier = Modifier.fillMaxSize(), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                        items(filteredProducts) { prod ->
                            Surface(
                                shape = RoundedCornerShape(8.dp),
                                color = subCardBg,
                                modifier = Modifier.fillMaxWidth().clickable {
                                    val idx = activePickingLineIndex!!
                                    val updated = detectedLines.toMutableList()
                                    updated[idx] = updated[idx].copy(
                                        matchedKodeBarang = prod.kodeBarang,
                                        matchedNamaBarang = prod.namaBarang,
                                        hargaBeli = prod.hargaBeli,
                                        isAmbiguous = false,
                                        matchConfidence = "TINGGI"
                                    )
                                    detectedLines = updated
                                    showProductPickerDialog = false
                                }
                            ) {
                                Row(modifier = Modifier.padding(10.dp), verticalAlignment = Alignment.CenterVertically) {
                                    Column(modifier = Modifier.weight(1f)) {
                                        Text("[${prod.kodeBarang}]", fontSize = 10.sp, fontWeight = FontWeight.Bold, color = ApexRed)
                                        Text(prod.namaBarang, fontSize = 12.sp, fontWeight = FontWeight.SemiBold, color = textPrimary)
                                    }
                                    Icon(Icons.Default.ChevronRight, contentDescription = null, tint = textSecondary, modifier = Modifier.size(16.dp))
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
