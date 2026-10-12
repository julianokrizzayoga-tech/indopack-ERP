package com.gudangku.admin.ui.screens.production

import android.widget.Toast
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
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
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import com.gudangku.admin.data.local.entities.ProductEntity
import com.gudangku.admin.ui.theme.*
import com.gudangku.admin.utils.Formatters
import java.util.*

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun CreateManualTaskDialog(
    products: List<ProductEntity>,
    onDismiss: () -> Unit,
    onSave: (
        kodeBarang: String,
        namaBarang: String,
        qtyTarget: Int,
        deadlineTanggal: String,
        deadlineJam: String,
        urgency: String,
        catatan: String?,
        operator: String?
    ) -> Unit
) {
    val context = LocalContext.current
    val isDark = MaterialTheme.colorScheme.background.red < 0.5f

    val cardBg = if (isDark) CardDark else Color.White
    val subCardBg = if (isDark) CardDarkElevated else SurfaceContainerLow
    val borderCol = if (isDark) BorderDark else BorderLight
    val textPrimary = MaterialTheme.colorScheme.onBackground
    val textSecondary = if (isDark) TextSecondary else TextSecondaryLight

    var sourceType by remember { mutableStateOf("manual") } // "manual", "customer", "restock", "sample"
    var spkNumber by remember { mutableStateOf("SPK-" + Formatters.getCurrentDateStr().replace("-", "") + "-" + String.format(Locale.US, "%03d", (10..99).random())) }
    var customerName by remember { mutableStateOf("") }
    var invoiceRef by remember { mutableStateOf("") }

    var selectedProduct by remember {
        mutableStateOf(products.firstOrNull())
    }
    var kode by remember { mutableStateOf(selectedProduct?.kodeBarang ?: "") }
    var nama by remember { mutableStateOf(selectedProduct?.namaBarang ?: "") }
    var qtyStr by remember { mutableStateOf("1000") }

    var operatorName by remember { mutableStateOf("") }

    var tgl by remember { mutableStateOf(Formatters.getCurrentDateStr()) }
    var jam by remember { mutableStateOf("17:00") }
    var urgency by remember { mutableStateOf("Sedang") }
    var catatan by remember { mutableStateOf("") }

    var showProductPicker by remember { mutableStateOf(false) }

    val cleanQty = qtyStr.toIntOrNull() ?: 0
    val pcsPerDus = selectedProduct?.uomDusToPcs ?: 1000
    val dusCount = if (pcsPerDus > 0) cleanQty / pcsPerDus else cleanQty / 1000

    Dialog(
        onDismissRequest = onDismiss,
        properties = DialogProperties(
            usePlatformDefaultWidth = false,
            decorFitsSystemWindows = false
        )
    ) {
        Surface(
            modifier = Modifier
                .fillMaxSize()
                .statusBarsPadding()
                .navigationBarsPadding(),
            color = MaterialTheme.colorScheme.background
        ) {
            Scaffold(
                contentWindowInsets = WindowInsets(0, 0, 0, 0),
                topBar = {
                    Surface(
                        color = cardBg,
                        shadowElevation = 2.dp
                    ) {
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .padding(horizontal = 16.dp, vertical = 12.dp),
                            horizontalArrangement = Arrangement.SpaceBetween,
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.weight(1f)) {
                                IconButton(onClick = onDismiss) {
                                    Icon(Icons.Default.ArrowBack, contentDescription = "Kembali", tint = textPrimary)
                                }
                                Spacer(modifier = Modifier.width(4.dp))
                                Column {
                                    Text(
                                        text = "Tambah Antrean Produksi",
                                        fontWeight = FontWeight.Bold,
                                        fontSize = 16.sp,
                                        color = textPrimary,
                                        maxLines = 1,
                                        overflow = TextOverflow.Ellipsis
                                    )
                                    Text(
                                        text = "Surat Perintah Kerja (SPK)",
                                        fontSize = 11.sp,
                                        color = textSecondary
                                    )
                                }
                            }

                            Surface(
                                shape = CircleShape,
                                color = ApexRed,
                                modifier = Modifier.size(32.dp)
                            ) {
                                Box(contentAlignment = Alignment.Center) {
                                    Icon(Icons.Default.Person, contentDescription = null, tint = Color.White, modifier = Modifier.size(18.dp))
                                }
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
                                .padding(horizontal = 16.dp, vertical = 12.dp),
                            horizontalArrangement = Arrangement.spacedBy(12.dp),
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Column(modifier = Modifier.weight(1f)) {
                                Text("Estimasi Produksi", fontSize = 11.sp, color = textSecondary)
                                Text(
                                    text = "${Formatters.formatNumber(cleanQty)} Pcs ($dusCount Dus)",
                                    fontSize = 15.sp,
                                    fontWeight = FontWeight.Bold,
                                    color = ApexRed
                                )
                            }

                            Button(
                                onClick = {
                                    if (nama.isNotBlank() && cleanQty > 0) {
                                        val fullCatatan = buildString {
                                            append("SPK: $spkNumber | Sumber: $sourceType")
                                            if (customerName.isNotBlank()) append(" | Pelanggan: $customerName")
                                            if (catatan.isNotBlank()) append(" | $catatan")
                                        }
                                        onSave(
                                            kode.ifBlank { "CUSTOM" },
                                            nama.trim(),
                                            cleanQty,
                                            tgl.ifBlank { Formatters.getCurrentDateStr() },
                                            jam.ifBlank { "17:00" },
                                            urgency,
                                            fullCatatan,
                                            operatorName.ifBlank { "Operator" }
                                        )
                                    }
                                },
                                enabled = nama.isNotBlank() && cleanQty > 0,
                                colors = ButtonDefaults.buttonColors(containerColor = ApexRed, contentColor = Color.White),
                                shape = RoundedCornerShape(12.dp),
                                modifier = Modifier
                                    .weight(1.5f)
                                    .height(48.dp)
                            ) {
                                Icon(Icons.Default.Check, contentDescription = null, modifier = Modifier.size(18.dp))
                                Spacer(modifier = Modifier.width(6.dp))
                                Text(
                                    text = "Simpan Antrean",
                                    fontWeight = FontWeight.Bold,
                                    fontSize = 13.sp
                                )
                            }
                        }
                    }
                }
            ) { innerPadding ->
                Column(
                    modifier = Modifier
                        .fillMaxSize()
                        .padding(innerPadding)
                        .verticalScroll(rememberScrollState())
                        .padding(16.dp),
                    verticalArrangement = Arrangement.spacedBy(14.dp)
                ) {

                    // Section 1: Sumber Perintah Kerja
                    Card(
                        colors = CardDefaults.cardColors(containerColor = cardBg),
                        shape = RoundedCornerShape(14.dp),
                        border = CardDefaults.outlinedCardBorder().copy(brush = androidx.compose.ui.graphics.SolidColor(borderCol)),
                        modifier = Modifier.fillMaxWidth()
                    ) {
                        Column(modifier = Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                            Row(verticalAlignment = Alignment.CenterVertically) {
                                Icon(Icons.Default.Source, contentDescription = null, tint = ApexRed, modifier = Modifier.size(18.dp))
                                Spacer(modifier = Modifier.width(6.dp))
                                Text("1. Sumber Perintah Kerja", fontWeight = FontWeight.Bold, fontSize = 13.sp, color = textPrimary)
                            }

                            val sources = listOf(
                                Triple("customer", "Dari Pesanan Pelanggan", "Terkoneksi ke sales invoice & defisit stok gudang real-time."),
                                Triple("restock", "Restock Safety Stock", "Isi ulang cadangan gudang untuk barang fast-moving."),
                                Triple("sample", "Pesanan Sampel / Proofing", "Trial batch, validasi silinder film, atau kalibrasi tinta.")
                            )

                            sources.forEach { (srcKey, title, desc) ->
                                val isSel = sourceType == srcKey
                                Surface(
                                    modifier = Modifier
                                        .fillMaxWidth()
                                        .clickable { sourceType = srcKey },
                                    shape = RoundedCornerShape(10.dp),
                                    color = if (isSel) ApexRedContainer.copy(alpha = 0.35f) else subCardBg,
                                    border = androidx.compose.foundation.BorderStroke(
                                        width = if (isSel) 1.5.dp else 1.dp,
                                        color = if (isSel) ApexRed else borderCol
                                    )
                                ) {
                                    Row(
                                        modifier = Modifier.padding(10.dp),
                                        verticalAlignment = Alignment.Top,
                                        horizontalArrangement = Arrangement.SpaceBetween
                                    ) {
                                        Column(modifier = Modifier.weight(1f)) {
                                            Row(verticalAlignment = Alignment.CenterVertically) {
                                                Text(title, fontSize = 12.sp, fontWeight = FontWeight.Bold, color = if (isSel) ApexRedDark else textPrimary)
                                                if (isSel) {
                                                    Spacer(modifier = Modifier.width(6.dp))
                                                    Icon(Icons.Default.CheckCircle, contentDescription = null, tint = ApexRed, modifier = Modifier.size(14.dp))
                                                }
                                            }
                                            Spacer(modifier = Modifier.height(2.dp))
                                            Text(desc, fontSize = 10.sp, color = textSecondary)
                                        }
                                        RadioButton(
                                            selected = isSel,
                                            onClick = { sourceType = srcKey },
                                            colors = RadioButtonDefaults.colors(selectedColor = ApexRed)
                                        )
                                    }
                                }
                            }
                        }
                    }

                    // Section 2: Identifikasi SPK & Pesanan
                    Card(
                        colors = CardDefaults.cardColors(containerColor = cardBg),
                        shape = RoundedCornerShape(14.dp),
                        border = CardDefaults.outlinedCardBorder().copy(brush = androidx.compose.ui.graphics.SolidColor(borderCol)),
                        modifier = Modifier.fillMaxWidth()
                    ) {
                        Column(modifier = Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                            Row(
                                modifier = Modifier.fillMaxWidth(),
                                horizontalArrangement = Arrangement.SpaceBetween,
                                verticalAlignment = Alignment.CenterVertically
                            ) {
                                Row(verticalAlignment = Alignment.CenterVertically) {
                                    Icon(Icons.Default.Tag, contentDescription = null, tint = ApexRed, modifier = Modifier.size(18.dp))
                                    Spacer(modifier = Modifier.width(6.dp))
                                    Text("2. Identifikasi SPK & Pesanan", fontWeight = FontWeight.Bold, fontSize = 13.sp, color = textPrimary)
                                }
                                Surface(shape = RoundedCornerShape(8.dp), color = ApexRedContainer) {
                                    Text("Auto-Gen", fontSize = 9.sp, fontWeight = FontWeight.Bold, color = ApexRedDark, modifier = Modifier.padding(horizontal = 6.dp, vertical = 2.dp))
                                }
                            }

                            // SPK Generator Box
                            Surface(shape = RoundedCornerShape(10.dp), color = subCardBg) {
                                Row(
                                    modifier = Modifier
                                        .fillMaxWidth()
                                        .padding(10.dp),
                                    horizontalArrangement = Arrangement.SpaceBetween,
                                    verticalAlignment = Alignment.CenterVertically
                                ) {
                                    Column {
                                        Text("NOMOR SPK PABRIK", fontSize = 9.sp, fontWeight = FontWeight.Bold, color = textSecondary)
                                        Text(spkNumber, fontSize = 14.sp, fontWeight = FontWeight.Bold, fontFamily = FontFamily.Monospace, color = ApexRed)
                                    }
                                    IconButton(
                                        onClick = {
                                            spkNumber = "SPK-202610-" + String.format(Locale.US, "%03d", (10..99).random())
                                            Toast.makeText(context, "Nomor SPK baru dihasilkan", Toast.LENGTH_SHORT).show()
                                        }
                                    ) {
                                        Icon(Icons.Default.Sync, contentDescription = "Regenerate", tint = textPrimary, modifier = Modifier.size(18.dp))
                                    }
                                }
                            }

                            // Linked Customer & Invoice Detail (if customer source)
                            if (sourceType == "customer") {
                                Surface(shape = RoundedCornerShape(10.dp), color = subCardBg) {
                                    Column(modifier = Modifier.padding(10.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                                        Text("Informasi Pelanggan & Pesanan", fontSize = 10.sp, fontWeight = FontWeight.Bold, color = textSecondary)
                                        OutlinedTextField(
                                            value = customerName,
                                            onValueChange = { customerName = it },
                                            label = { Text("Nama Pelanggan") },
                                            placeholder = { Text("Contoh: Toko Kopi Maju") },
                                            singleLine = true,
                                            modifier = Modifier.fillMaxWidth(),
                                            shape = RoundedCornerShape(8.dp)
                                        )
                                        OutlinedTextField(
                                            value = invoiceRef,
                                            onValueChange = { invoiceRef = it },
                                            label = { Text("Referensi No. Invoice (Opsional)") },
                                            placeholder = { Text("Contoh: INV/2026/001") },
                                            singleLine = true,
                                            modifier = Modifier.fillMaxWidth(),
                                            shape = RoundedCornerShape(8.dp)
                                        )
                                    }
                                }
                            }

                            // Product Spec Card (Bisa Ketik Langsung & Bisa Pilih Master)
                            Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                                Row(
                                    modifier = Modifier.fillMaxWidth(),
                                    horizontalArrangement = Arrangement.SpaceBetween,
                                    verticalAlignment = Alignment.CenterVertically
                                ) {
                                    Text("Produk Jadi Yang Diproduksi *", fontSize = 10.sp, fontWeight = FontWeight.Bold, color = textSecondary)
                                    TextButton(
                                        onClick = { showProductPicker = true },
                                        contentPadding = PaddingValues(horizontal = 6.dp, vertical = 0.dp),
                                        modifier = Modifier.height(26.dp)
                                    ) {
                                        Icon(Icons.Default.Inventory2, contentDescription = null, modifier = Modifier.size(13.dp), tint = ApexRed)
                                        Spacer(modifier = Modifier.width(4.dp))
                                        Text("Pilih dari Master SKU", fontSize = 11.sp, color = ApexRed, fontWeight = FontWeight.Bold)
                                    }
                                }

                                OutlinedTextField(
                                    value = nama,
                                    onValueChange = { nama = it },
                                    label = { Text("Nama Barang / Produk *") },
                                    placeholder = { Text("Contoh: Cup 16oz Sablon Motif Kenangan") },
                                    modifier = Modifier.fillMaxWidth(),
                                    singleLine = true,
                                    shape = RoundedCornerShape(10.dp)
                                )

                                OutlinedTextField(
                                    value = kode,
                                    onValueChange = { kode = it },
                                    label = { Text("Kode SKU / Barang (Opsional)") },
                                    placeholder = { Text("Contoh: CUP-16OZ-KNGN") },
                                    modifier = Modifier.fillMaxWidth(),
                                    singleLine = true,
                                    shape = RoundedCornerShape(10.dp)
                                )
                            }
                        }
                    }

                    // Section 3: Target Kuantitas & Jadwal
                    Card(
                        colors = CardDefaults.cardColors(containerColor = cardBg),
                        shape = RoundedCornerShape(14.dp),
                        border = CardDefaults.outlinedCardBorder().copy(brush = androidx.compose.ui.graphics.SolidColor(borderCol)),
                        modifier = Modifier.fillMaxWidth()
                    ) {
                        Column(modifier = Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                            Row(verticalAlignment = Alignment.CenterVertically) {
                                Icon(Icons.Default.Inventory2, contentDescription = null, tint = ApexRed, modifier = Modifier.size(18.dp))
                                Spacer(modifier = Modifier.width(6.dp))
                                Text("3. Target Kuantitas & Jadwal", fontWeight = FontWeight.Bold, fontSize = 13.sp, color = textPrimary)
                            }

                            Text("Kuantitas Produksi", fontSize = 10.sp, color = textSecondary)

                            Row(
                                modifier = Modifier.fillMaxWidth(),
                                horizontalArrangement = Arrangement.spacedBy(8.dp),
                                verticalAlignment = Alignment.CenterVertically
                            ) {
                                OutlinedTextField(
                                    value = qtyStr,
                                    onValueChange = { qtyStr = it.filter { c -> c.isDigit() } },
                                    trailingIcon = { Text("Pcs", fontWeight = FontWeight.Bold, fontSize = 11.sp, color = textSecondary) },
                                    textStyle = LocalTextStyle.current.copy(fontSize = 16.sp, fontWeight = FontWeight.Bold),
                                    keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number),
                                    singleLine = true,
                                    modifier = Modifier.weight(1.4f),
                                    shape = RoundedCornerShape(10.dp)
                                )

                                Surface(
                                    shape = RoundedCornerShape(10.dp),
                                    color = subCardBg,
                                    modifier = Modifier.weight(1f).height(54.dp)
                                ) {
                                    Column(
                                        modifier = Modifier.fillMaxSize().padding(horizontal = 8.dp),
                                        horizontalAlignment = Alignment.CenterHorizontally,
                                        verticalArrangement = Arrangement.Center
                                    ) {
                                        Text("Kemasan", fontSize = 9.sp, color = textSecondary)
                                        Text("$dusCount Dus", fontSize = 13.sp, fontWeight = FontWeight.Bold, color = textPrimary)
                                    }
                                }
                            }
                            if (pcsPerDus > 0) {
                                Text("Standar konversi: 1 Dus = $pcsPerDus Pcs", fontSize = 9.sp, color = textSecondary)
                            }

                            HorizontalDivider(color = borderCol, modifier = Modifier.padding(vertical = 4.dp))

                            // Date Target
                            Box(modifier = Modifier.fillMaxWidth()) {
                                OutlinedTextField(
                                    value = tgl,
                                    onValueChange = {},
                                    readOnly = true,
                                    label = { Text("Tanggal Target Selesai") },
                                    leadingIcon = {
                                        IconButton(onClick = {
                                            val cal = Calendar.getInstance()
                                            val parts = tgl.split("-")
                                            val y = parts.getOrNull(0)?.toIntOrNull() ?: cal.get(Calendar.YEAR)
                                            val m = (parts.getOrNull(1)?.toIntOrNull() ?: (cal.get(Calendar.MONTH) + 1)) - 1
                                            val d = parts.getOrNull(2)?.toIntOrNull() ?: cal.get(Calendar.DAY_OF_MONTH)
                                            android.app.DatePickerDialog(context, { _, year, month, dayOfMonth ->
                                                tgl = String.format(Locale.US, "%04d-%02d-%02d", year, month + 1, dayOfMonth)
                                            }, y, m, d).show()
                                        }) {
                                            Icon(Icons.Default.CalendarToday, contentDescription = "Pilih Tanggal", modifier = Modifier.size(16.dp), tint = ApexRed)
                                        }
                                    },
                                    trailingIcon = {
                                        IconButton(onClick = {
                                            val cal = Calendar.getInstance()
                                            val parts = tgl.split("-")
                                            val y = parts.getOrNull(0)?.toIntOrNull() ?: cal.get(Calendar.YEAR)
                                            val m = (parts.getOrNull(1)?.toIntOrNull() ?: (cal.get(Calendar.MONTH) + 1)) - 1
                                            val d = parts.getOrNull(2)?.toIntOrNull() ?: cal.get(Calendar.DAY_OF_MONTH)
                                            android.app.DatePickerDialog(context, { _, year, month, dayOfMonth ->
                                                tgl = String.format(Locale.US, "%04d-%02d-%02d", year, month + 1, dayOfMonth)
                                            }, y, m, d).show()
                                        }) {
                                            Icon(Icons.Default.DateRange, contentDescription = "Buka Kalender", modifier = Modifier.size(16.dp), tint = ApexRed)
                                        }
                                    },
                                    modifier = Modifier.fillMaxWidth(),
                                    singleLine = true,
                                    shape = RoundedCornerShape(10.dp)
                                )
                                Box(
                                    modifier = Modifier
                                        .matchParentSize()
                                        .clickable {
                                            val cal = Calendar.getInstance()
                                            val parts = tgl.split("-")
                                            val y = parts.getOrNull(0)?.toIntOrNull() ?: cal.get(Calendar.YEAR)
                                            val m = (parts.getOrNull(1)?.toIntOrNull() ?: (cal.get(Calendar.MONTH) + 1)) - 1
                                            val d = parts.getOrNull(2)?.toIntOrNull() ?: cal.get(Calendar.DAY_OF_MONTH)
                                            android.app.DatePickerDialog(context, { _, year, month, dayOfMonth ->
                                                tgl = String.format(Locale.US, "%04d-%02d-%02d", year, month + 1, dayOfMonth)
                                            }, y, m, d).show()
                                        }
                                )
                            }

                            // Digital Slider Jam Target (Digeser-geser)
                            com.gudangku.admin.ui.components.DigitalTimePickerSlider(
                                timeString = jam,
                                onTimeChange = { jam = it },
                                label = "Jam Target Deadline (WIB)"
                            )

                            // Urgency Priority Hierarchy (Urgent, Tinggi, Sedang, Rendah)
                            Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                                Text("Tingkat Prioritas Pengerjaan *", fontSize = 11.sp, fontWeight = FontWeight.Bold, color = textSecondary)
                                Row(
                                    modifier = Modifier.fillMaxWidth(),
                                    horizontalArrangement = Arrangement.spacedBy(6.dp)
                                ) {
                                    val priorityLevels = listOf(
                                        Triple("Urgent", "Urgent", Color(0xFFBA1A1A)),
                                        Triple("Tinggi", "Tinggi", Color(0xFFE0533C)),
                                        Triple("Sedang", "Sedang", Color(0xFF4B6B94)),
                                        Triple("Rendah", "Rendah", Color(0xFF059669))
                                    )
                                    priorityLevels.forEach { (key, label, activeColor) ->
                                        val isSel = urgency.equals(key, ignoreCase = true)
                                        Surface(
                                            modifier = Modifier
                                                .weight(1f)
                                                .clickable { urgency = key },
                                            shape = RoundedCornerShape(10.dp),
                                            color = if (isSel) activeColor else subCardBg,
                                            border = androidx.compose.foundation.BorderStroke(
                                                width = if (isSel) 1.5.dp else 1.dp,
                                                color = if (isSel) activeColor else borderCol
                                            )
                                        ) {
                                            Box(
                                                modifier = Modifier.padding(vertical = 10.dp, horizontal = 4.dp),
                                                contentAlignment = Alignment.Center
                                            ) {
                                                Column(horizontalAlignment = Alignment.CenterHorizontally) {
                                                    Box(
                                                        modifier = Modifier
                                                            .size(6.dp)
                                                            .background(if (isSel) Color.White else activeColor, CircleShape)
                                                    )
                                                    Spacer(modifier = Modifier.height(4.dp))
                                                    Text(
                                                        text = label,
                                                        fontSize = 11.sp,
                                                        fontWeight = if (isSel) FontWeight.ExtraBold else FontWeight.Medium,
                                                        color = if (isSel) Color.White else textPrimary
                                                    )
                                                }
                                            }
                                        }
                                    }
                                }
                            }

                            // Operator Name & Instruksi
                            OutlinedTextField(
                                value = operatorName,
                                onValueChange = { operatorName = it },
                                label = { Text("Operator / Mandor") },
                                leadingIcon = { Icon(Icons.Default.Person, contentDescription = null, modifier = Modifier.size(16.dp)) },
                                modifier = Modifier.fillMaxWidth(),
                                shape = RoundedCornerShape(10.dp),
                                singleLine = true
                            )

                            OutlinedTextField(
                                value = catatan,
                                onValueChange = { catatan = it },
                                label = { Text("Instruksi Khusus Kerja") },
                                modifier = Modifier.fillMaxWidth(),
                                shape = RoundedCornerShape(10.dp),
                                maxLines = 3
                            )
                        }
                    }

                    Spacer(modifier = Modifier.height(16.dp))
                }
            }
        }
    }

    if (showProductPicker) {
        Dialog(onDismissRequest = { showProductPicker = false }) {
            Card(
                modifier = Modifier
                    .fillMaxWidth()
                    .height(460.dp)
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
                        text = "Pilih Produk dari Master",
                        style = MaterialTheme.typography.titleMedium.copy(fontWeight = FontWeight.Bold, color = textPrimary)
                    )
                    Spacer(modifier = Modifier.height(10.dp))
                    LazyColumn(
                        modifier = Modifier.weight(1f),
                        verticalArrangement = Arrangement.spacedBy(6.dp)
                    ) {
                        items(products) { p ->
                            Row(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .clip(RoundedCornerShape(8.dp))
                                    .background(subCardBg)
                                    .clickable {
                                        kode = p.kodeBarang
                                        nama = p.namaBarang
                                        selectedProduct = p
                                        showProductPicker = false
                                    }
                                    .padding(10.dp),
                                horizontalArrangement = Arrangement.SpaceBetween,
                                verticalAlignment = Alignment.CenterVertically
                            ) {
                                Column(modifier = Modifier.weight(1f)) {
                                    Text(
                                        text = p.namaBarang,
                                        fontSize = 12.sp,
                                        fontWeight = FontWeight.Bold,
                                        color = textPrimary
                                    )
                                    Text(
                                        text = "${p.kodeBarang} • Stok: ${Formatters.formatNumber(p.stockQty)} pcs",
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
                        onClick = { showProductPicker = false },
                        modifier = Modifier.fillMaxWidth()
                    ) {
                        Text("Tutup", color = textPrimary)
                    }
                }
            }
        }
    }
}
