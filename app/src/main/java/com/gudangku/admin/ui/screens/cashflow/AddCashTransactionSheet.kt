package com.gudangku.admin.ui.screens.cashflow

import android.app.DatePickerDialog
import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import android.net.Uri
import android.widget.Toast
import java.util.Calendar
import kotlinx.coroutines.launch
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.style.TextOverflow
import java.io.File
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.gudangku.admin.ui.theme.*
import com.gudangku.admin.utils.Formatters
import com.gudangku.admin.utils.MitraRekening
import com.gudangku.admin.utils.MitraRekeningStore

data class CashCategoryItem(val name: String, val icon: ImageVector)

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun AddCashTransactionSheet(
    viewModel: CashflowViewModel,
    initialTipe: String = "KELUAR",
    onDismiss: () -> Unit,
    onSuccess: () -> Unit
) {
    val context = LocalContext.current
    val isDark = MaterialTheme.colorScheme.background.red < 0.5f

    val cardBg = if (isDark) CardDark else Color.White
    val subCardBg = if (isDark) CardDarkElevated else SurfaceContainerLow
    val borderCol = if (isDark) BorderDark else BorderLight
    val textPrimary = MaterialTheme.colorScheme.onBackground
    val textSecondary = if (isDark) TextSecondary else TextSecondaryLight

    var tipe by remember { mutableStateOf(initialTipe) } // KELUAR vs MASUK
    var nominalInput by remember { mutableStateOf("") }
    var selectedKategori by remember { mutableStateOf(if (initialTipe == "KELUAR") "Beli Bahan Baku" else "Penjualan / Invoice") }
    var keterangan by remember { mutableStateOf("") }
    val allMethods by com.gudangku.admin.utils.PaymentMethodStore.methodsFlow.collectAsState()
    var selectedMethodCard by remember { mutableStateOf("BCA Operasional") } // "Transfer Bank", "Kas Tunai", "Mandiri Bisnis", "QRIS"
    var selectedBankChip by remember { mutableStateOf("BCA") }
    var namaPemilikRekening by remember { mutableStateOf("") }
    var nomorRekeningRef by remember { mutableStateOf("") }
    var tanggal by remember { mutableStateOf(Formatters.getCurrentDateStr()) }
    val cal = Calendar.getInstance()
    val datePickerDialog = remember {
        DatePickerDialog(
            context,
            { _, year, month, dayOfMonth ->
                tanggal = String.format("%04d-%02d-%02d", year, month + 1, dayOfMonth)
            },
            cal.get(Calendar.YEAR),
            cal.get(Calendar.MONTH),
            cal.get(Calendar.DAY_OF_MONTH)
        )
    }
    var buktiPath by remember { mutableStateOf<String?>(null) }
    var showBuktiFull by remember { mutableStateOf(false) }

    val ocrResult by viewModel.ocrResult.collectAsState()
    val isOcrProcessing by viewModel.isOcrProcessing.collectAsState()

    // Realtime sync & observasi master rekening mitra
    LaunchedEffect(Unit) {
        MitraRekeningStore.startSync(context)
    }
    val allMitraList by MitraRekeningStore.mitraFlow.collectAsState()

    val scope = rememberCoroutineScope()

    // Launcher Galeri
    val galleryLauncher = rememberLauncherForActivityResult(
        contract = ActivityResultContracts.GetContent()
    ) { uri: Uri? ->
        uri?.let { selectedUri ->
            scope.launch {
                val saved = com.gudangku.admin.utils.StorageHelper.saveAndUploadImage(context, selectedUri, "cashflow", "csh")
                if (saved == null) {
                    Toast.makeText(context, "Gagal menyimpan foto bukti kas!", Toast.LENGTH_SHORT).show()
                    buktiPath = null
                } else {
                    buktiPath = saved
                    viewModel.processReceiptOcr(context, selectedUri)
                }
            }
        }
    }

    // Auto-fill dari OCR
    LaunchedEffect(ocrResult) {
        ocrResult?.let { res ->
            if (res.nominal != null) {
                nominalInput = Formatters.formatInputRibuan(res.nominal.toLong().toString())
            }
            if (res.tanggal != null) {
                tanggal = res.tanggal
            }
            if (res.bankName != null) {
                selectedMethodCard = if (res.bankName.contains("BCA", true)) "BCA Operasional" else "Mandiri Bisnis"
                selectedBankChip = if (res.bankName.contains("BCA", true)) "BCA" else "Mandiri"
            }
            if (!res.nomorReferensi.isNullOrBlank()) {
                nomorRekeningRef = res.nomorReferensi
            }
            Toast.makeText(
                context,
                if (res.confidenceAccurate) "OCR Berhasil: Data Terisi Otomatis!" else "OCR Selesai: Silakan periksa kembali.",
                Toast.LENGTH_SHORT
            ).show()
        }
    }

    val pengeluaranCategories = listOf(
        CashCategoryItem("Beli Bahan Baku", Icons.Default.Inventory2),
        CashCategoryItem("Biaya Produksi (Jasa)", Icons.Default.FormatPaint),
        CashCategoryItem("Kasbon / Upah Sablon", Icons.Default.Badge),
        CashCategoryItem("BBM & Ekspedisi / Ongkir", Icons.Default.LocalShipping),
        CashCategoryItem("Biaya Operasional", Icons.Default.Bolt),
        CashCategoryItem("Marketing & Komisi", Icons.Default.Campaign),
        CashCategoryItem("Biaya Aset & Alat", Icons.Default.Build),
        CashCategoryItem("Pengembalian Modal / Dividen", Icons.Default.Paid),
        CashCategoryItem("Lain-lain", Icons.Default.MoreHoriz)
    )

    val pemasukanCategories = listOf(
        CashCategoryItem("Pemasukan Usaha", Icons.Default.ReceiptLong),
        CashCategoryItem("Penerimaan DP", Icons.Default.Payments),
        CashCategoryItem("Pelunasan Invoice", Icons.Default.CheckCircle),
        CashCategoryItem("Setoran Modal", Icons.Default.AccountBalance),
        CashCategoryItem("Pendapatan Lain", Icons.Default.TrendingUp)
    )

    val currentCategories = if (tipe == "KELUAR") pengeluaranCategories else pemasukanCategories

    ModalBottomSheet(
        onDismissRequest = {
            viewModel.clearOcrResult()
            onDismiss()
        },
        containerColor = cardBg,
        shape = RoundedCornerShape(topStart = 28.dp, topEnd = 28.dp),
        dragHandle = {
            Box(
                modifier = Modifier
                    .padding(top = 10.dp, bottom = 4.dp)
                    .width(48.dp)
                    .height(5.dp)
                    .background(borderCol, CircleShape)
            )
        }
    ) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = 20.dp)
                .padding(bottom = 36.dp)
                .verticalScroll(rememberScrollState()),
            verticalArrangement = Arrangement.spacedBy(16.dp)
        ) {
            // Header: Close, Title, Subtitle
            Row(
                modifier = Modifier.fillMaxWidth(),
                verticalAlignment = Alignment.CenterVertically
            ) {
                IconButton(
                    onClick = { viewModel.clearOcrResult(); onDismiss() },
                    modifier = Modifier.size(32.dp)
                ) {
                    Icon(Icons.Default.Close, contentDescription = "Tutup", tint = textPrimary)
                }
                Spacer(modifier = Modifier.width(8.dp))
                Column {
                    Text(
                        text = "Tambah Transaksi Kas",
                        fontWeight = FontWeight.Bold,
                        fontSize = 17.sp,
                        color = textPrimary
                    )
                    Text(
                        text = "Pencatatan kas harian operasional",
                        fontSize = 11.sp,
                        color = textSecondary
                    )
                }
            }

            // 1. Transaction Type Toggle (Segmented Pill)
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .height(46.dp)
                    .clip(RoundedCornerShape(12.dp))
                    .background(subCardBg)
                    .padding(4.dp)
            ) {
                // Pengeluaran
                val isExpense = tipe == "KELUAR"
                Surface(
                    shape = RoundedCornerShape(9.dp),
                    color = if (isExpense) ApexRed else Color.Transparent,
                    modifier = Modifier.weight(1f).fillMaxHeight().clickable {
                        tipe = "KELUAR"
                        selectedKategori = pengeluaranCategories.first().name
                    }
                ) {
                    Row(
                        horizontalArrangement = Arrangement.Center,
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Icon(
                            Icons.Default.ArrowOutward,
                            contentDescription = null,
                            tint = if (isExpense) Color.White else textSecondary,
                            modifier = Modifier.size(16.dp)
                        )
                        Spacer(modifier = Modifier.width(6.dp))
                        Text(
                            "Pengeluaran",
                            fontWeight = if (isExpense) FontWeight.Bold else FontWeight.Medium,
                            fontSize = 13.sp,
                            color = if (isExpense) Color.White else textSecondary
                        )
                    }
                }

                // Pemasukan
                val isIncome = tipe == "MASUK"
                Surface(
                    shape = RoundedCornerShape(9.dp),
                    color = if (isIncome) StitchTertiaryDark else Color.Transparent,
                    modifier = Modifier.weight(1f).fillMaxHeight().clickable {
                        tipe = "MASUK"
                        selectedKategori = pemasukanCategories.first().name
                    }
                ) {
                    Row(
                        horizontalArrangement = Arrangement.Center,
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Icon(
                            Icons.Default.SouthWest,
                            contentDescription = null,
                            tint = if (isIncome) Color.White else textSecondary,
                            modifier = Modifier.size(16.dp)
                        )
                        Spacer(modifier = Modifier.width(6.dp))
                        Text(
                            "Pemasukan",
                            fontWeight = if (isIncome) FontWeight.Bold else FontWeight.Medium,
                            fontSize = 13.sp,
                            color = if (isIncome) Color.White else textSecondary
                        )
                    }
                }
            }

            // 2. Large High-Contrast Nominal Display & Quick Tap Chips
            Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.SpaceBetween,
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Text("Jumlah Nominal Kas", fontSize = 12.sp, fontWeight = FontWeight.Bold, color = textPrimary)
                    Text("Wajib Diisi", fontSize = 10.sp, fontWeight = FontWeight.Bold, color = ApexRed)
                }

                Surface(
                    shape = RoundedCornerShape(12.dp),
                    color = subCardBg,
                    border = androidx.compose.foundation.BorderStroke(1.dp, borderCol),
                    modifier = Modifier.fillMaxWidth()
                ) {
                    Row(
                        modifier = Modifier.padding(horizontal = 14.dp, vertical = 8.dp),
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Text(
                            "Rp",
                            fontSize = 20.sp,
                            fontWeight = FontWeight.Bold,
                            color = if (tipe == "KELUAR") ApexRed else StitchTertiaryDark
                        )
                        Spacer(modifier = Modifier.width(10.dp))
                        OutlinedTextField(
                            value = nominalInput,
                            onValueChange = { nominalInput = Formatters.formatInputRibuan(it) },
                            placeholder = { Text("0", fontSize = 22.sp, color = textSecondary) },
                            singleLine = true,
                            keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number),
                            textStyle = LocalTextStyle.current.copy(
                                fontSize = 22.sp,
                                fontWeight = FontWeight.Bold,
                                color = textPrimary
                            ),
                            colors = OutlinedTextFieldDefaults.colors(
                                focusedBorderColor = Color.Transparent,
                                unfocusedBorderColor = Color.Transparent
                            ),
                            modifier = Modifier.weight(1f)
                        )
                        if (nominalInput.isNotBlank()) {
                            IconButton(
                                onClick = { nominalInput = "" },
                                modifier = Modifier.size(24.dp)
                            ) {
                                Icon(Icons.Default.Cancel, contentDescription = "Clear", tint = textSecondary, modifier = Modifier.size(18.dp))
                            }
                        }
                    }
                }

                // Quick Helper Chips (+50rb, +100rb, +500rb, +1jt, Bulatkan)
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .horizontalScroll(rememberScrollState()),
                    horizontalArrangement = Arrangement.spacedBy(6.dp)
                ) {
                    val addChips = listOf(
                        50000L to "+Rp 50rb",
                        100000L to "+Rp 100rb",
                        500000L to "+Rp 500rb",
                        1000000L to "+Rp 1jt"
                    )

                    addChips.forEach { (amt, label) ->
                        Surface(
                            shape = RoundedCornerShape(20.dp),
                            color = subCardBg,
                            border = androidx.compose.foundation.BorderStroke(1.dp, borderCol),
                            modifier = Modifier.clickable {
                                val current = Formatters.parseInputRibuan(nominalInput).toLong()
                                nominalInput = Formatters.formatInputRibuan((current + amt).toString())
                            }
                        ) {
                            Text(
                                text = label,
                                fontSize = 11.sp,
                                fontWeight = FontWeight.Medium,
                                color = textPrimary,
                                modifier = Modifier.padding(horizontal = 10.dp, vertical = 5.dp)
                            )
                        }
                    }

                    // Bulatkan chip
                    Surface(
                        shape = RoundedCornerShape(20.dp),
                        color = ApexRedContainer,
                        modifier = Modifier.clickable {
                            val cur = Formatters.parseInputRibuan(nominalInput).toLong()
                            if (cur > 0L) {
                                val rounded = ((cur + 999L) / 1000L) * 1000L
                                nominalInput = Formatters.formatInputRibuan(rounded.toString())
                            }
                        }
                    ) {
                        Row(
                            modifier = Modifier.padding(horizontal = 10.dp, vertical = 5.dp),
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Icon(Icons.Default.AutoFixHigh, contentDescription = null, tint = ApexRedDark, modifier = Modifier.size(13.dp))
                            Spacer(modifier = Modifier.width(4.dp))
                            Text("Bulatkan", fontSize = 11.sp, fontWeight = FontWeight.Bold, color = ApexRedDark)
                        }
                    }
                }
            }

            // 3. Kategori Mutasi (2-Column Grid of Radio Cards)
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Text("Kategori Mutasi", fontSize = 12.sp, fontWeight = FontWeight.Bold, color = textPrimary)

                Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    val chunked = currentCategories.chunked(2)
                    chunked.forEach { pair ->
                        Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                            pair.forEach { cat ->
                                val isSel = selectedKategori == cat.name
                                Surface(
                                    shape = RoundedCornerShape(10.dp),
                                    color = if (isSel) (if (tipe == "KELUAR") ApexRed else StitchTertiaryDark) else subCardBg,
                                    border = if (isSel) null else androidx.compose.foundation.BorderStroke(1.dp, borderCol),
                                    modifier = Modifier.weight(1f).clickable { selectedKategori = cat.name }
                                ) {
                                    Row(
                                        modifier = Modifier.padding(horizontal = 10.dp, vertical = 9.dp),
                                        verticalAlignment = Alignment.CenterVertically
                                    ) {
                                        Icon(
                                            imageVector = cat.icon,
                                            contentDescription = null,
                                            tint = if (isSel) Color.White else (if (tipe == "KELUAR") ApexRed else StitchTertiaryDark),
                                            modifier = Modifier.size(16.dp)
                                        )
                                        Spacer(modifier = Modifier.width(6.dp))
                                        Text(
                                            text = cat.name,
                                            fontSize = 11.sp,
                                            fontWeight = if (isSel) FontWeight.Bold else FontWeight.Medium,
                                            color = if (isSel) Color.White else textPrimary,
                                            maxLines = 1
                                        )
                                    }
                                }
                            }
                            if (pair.size == 1) {
                                Spacer(modifier = Modifier.weight(1f))
                            }
                        }
                    }
                }
            }

            // 4. Keterangan / Catatan Pesanan with Character Counter
            Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.SpaceBetween,
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Text("Keterangan / Catatan Transaksi", fontSize = 12.sp, fontWeight = FontWeight.Bold, color = textPrimary)
                    Text("${keterangan.length}/150", fontSize = 10.sp, color = textSecondary)
                }

                // Daftar Mitra dari Master Rekening (Diurutkan sesuai kategori aktif)
                val relevantMitraList = remember(allMitraList, selectedKategori) {
                    val active = allMitraList.filter { it.aktif }
                    val matched = active.filter { 
                        it.kategoriDefault.contains(selectedKategori, ignoreCase = true) ||
                        selectedKategori.contains(it.kategoriDefault, ignoreCase = true)
                    }
                    val others = active.filterNot { matched.contains(it) }
                    matched + others
                }

                // Quick Helper Tags pelengkap transaksi
                val generalTags = when {
                    selectedKategori.contains("Ekspedisi", ignoreCase = true) || selectedKategori.contains("BBM", ignoreCase = true) ->
                        listOf("Lalamove", "J&T / JNE", "Baraka Cargo", "Engkel Box", "Ambil Sendiri")
                    selectedKategori.contains("Jasa", ignoreCase = true) || selectedKategori.contains("Sablon", ignoreCase = true) ->
                        listOf("Kasbon", "Potong Kasbon", "Uang Makan", "Lembur")
                    selectedKategori.contains("Bahan", ignoreCase = true) ->
                        listOf("Cat Toyo", "Thinner M4", "Lakban", "Plastik Roll")
                    selectedKategori.contains("Marketing", ignoreCase = true) ->
                        listOf("Fee Per Cup", "Komisi Pesanan")
                    selectedKategori.contains("Modal", ignoreCase = true) || selectedKategori.contains("Dividen", ignoreCase = true) ->
                        listOf("Pembalikan Modal", "Bagi Hasil", "Dividen")
                    else -> listOf("Operasional", "Reimburse")
                }

                // Baris 1: Chip Mitra Rekening (Auto-Fill Bank, Rekening & Keterangan)
                if (relevantMitraList.isNotEmpty()) {
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .horizontalScroll(rememberScrollState()),
                        horizontalArrangement = Arrangement.spacedBy(6.dp),
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Surface(
                            shape = RoundedCornerShape(4.dp),
                            color = if (isDark) Color(0xFF1E293B) else Color(0xFFF1F5F9),
                            modifier = Modifier.padding(end = 2.dp)
                        ) {
                            Text(
                                text = "MITRA:",
                                fontSize = 9.sp,
                                fontWeight = FontWeight.Bold,
                                color = textSecondary,
                                modifier = Modifier.padding(horizontal = 4.dp, vertical = 2.dp)
                            )
                        }

                        relevantMitraList.forEach { mitra ->
                            val isTagged = keterangan.contains("[${mitra.tagLabel}]") || (namaPemilikRekening.isNotBlank() && (namaPemilikRekening.contains(mitra.namaMitra, ignoreCase = true) || mitra.atasNama.contains(namaPemilikRekening, ignoreCase = true)))
                            Surface(
                                shape = RoundedCornerShape(8.dp),
                                color = if (isTagged) (if (tipe == "KELUAR") ApexRedContainer else StitchTertiaryLight) else subCardBg,
                                border = androidx.compose.foundation.BorderStroke(1.dp, if (isTagged) ApexRed else borderCol),
                                modifier = Modifier.clickable {
                                    // 1. Auto-fill Keterangan
                                    if (!keterangan.contains("[${mitra.tagLabel}]")) {
                                        keterangan = if (keterangan.isBlank()) {
                                            if (mitra.defaultKeterangan.isNotBlank()) "${mitra.defaultKeterangan} " else "[${mitra.tagLabel}] "
                                        } else {
                                            "$keterangan [${mitra.tagLabel}] "
                                        }
                                    }
                                    // 2. Auto-fill Bank
                                    if (mitra.bank.isNotBlank()) {
                                        selectedBankChip = mitra.bank
                                    }
                                    // 3. Auto-fill Nama Pemilik
                                    if (mitra.atasNama.isNotBlank()) {
                                        namaPemilikRekening = mitra.atasNama
                                    }
                                    // 4. Auto-fill Nomor Rekening
                                    if (mitra.nomorRekening.isNotBlank()) {
                                        nomorRekeningRef = mitra.nomorRekening
                                    }

                                    // Feedback Toast
                                    if (mitra.nomorRekening.isNotBlank()) {
                                        Toast.makeText(context, "Rekening ${mitra.namaMitra} (${mitra.bank} ${mitra.nomorRekening}) otomatis terisi!", Toast.LENGTH_SHORT).show()
                                    } else {
                                        Toast.makeText(context, "Mitra ${mitra.namaMitra} terpilih. Masukkan no rek baru agar tersimpan otomatis.", Toast.LENGTH_SHORT).show()
                                    }
                                }
                            ) {
                                Row(
                                    modifier = Modifier.padding(horizontal = 8.dp, vertical = 5.dp),
                                    verticalAlignment = Alignment.CenterVertically,
                                    horizontalArrangement = Arrangement.spacedBy(4.dp)
                                ) {
                                    Icon(
                                        imageVector = Icons.Default.AccountBalance,
                                        contentDescription = null,
                                        tint = if (isTagged) ApexRedDark else textSecondary,
                                        modifier = Modifier.size(12.dp)
                                    )
                                    Text(
                                        text = mitra.tagLabel,
                                        fontSize = 10.sp,
                                        fontWeight = if (isTagged) FontWeight.Bold else FontWeight.SemiBold,
                                        color = if (isTagged) ApexRedDark else textPrimary
                                    )
                                    if (mitra.bank.isNotBlank()) {
                                        Text(
                                            text = mitra.bank,
                                            fontSize = 9.sp,
                                            fontWeight = FontWeight.Medium,
                                            color = if (isTagged) ApexRedDark else textSecondary
                                        )
                                    }
                                }
                            }
                        }
                    }
                }

                // Baris 2: Quick Helper Tags Pelengkap
                if (generalTags.isNotEmpty()) {
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .horizontalScroll(rememberScrollState()),
                        horizontalArrangement = Arrangement.spacedBy(6.dp),
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        generalTags.forEach { tag ->
                            val isTagged = keterangan.contains("[$tag]")
                            Surface(
                                shape = RoundedCornerShape(6.dp),
                                color = if (isTagged) (if (tipe == "KELUAR") ApexRedContainer else StitchTertiaryLight) else subCardBg,
                                border = androidx.compose.foundation.BorderStroke(1.dp, if (isTagged) ApexRed else borderCol),
                                modifier = Modifier.clickable {
                                    if (!isTagged) {
                                        keterangan = if (keterangan.isBlank()) "[$tag] " else "$keterangan [$tag] "
                                    }
                                }
                            ) {
                                Text(
                                    text = "+ $tag",
                                    fontSize = 10.sp,
                                    fontWeight = if (isTagged) FontWeight.Bold else FontWeight.Medium,
                                    color = if (isTagged) ApexRedDark else textPrimary,
                                    modifier = Modifier.padding(horizontal = 8.dp, vertical = 4.dp)
                                )
                            }
                        }
                    }
                }

                Surface(
                    shape = RoundedCornerShape(12.dp),
                    color = subCardBg,
                    border = androidx.compose.foundation.BorderStroke(1.dp, borderCol),
                    modifier = Modifier.fillMaxWidth()
                ) {
                    OutlinedTextField(
                        value = keterangan,
                        onValueChange = { if (it.length <= 150) keterangan = it },
                        placeholder = { Text("Contoh: Beli cat sablon hitam 5 kaleng & thinner...", fontSize = 12.sp, color = textSecondary) },
                        minLines = 2,
                        maxLines = 3,
                        colors = OutlinedTextFieldDefaults.colors(
                            focusedBorderColor = Color.Transparent,
                            unfocusedBorderColor = Color.Transparent
                        ),
                        modifier = Modifier.fillMaxWidth()
                    )
                }
            }

            // 5. Metode & Rekening Sumber (Grid 2x2 + Bank Details)
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.SpaceBetween,
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Text("Metode & Rekening Sumber", fontSize = 12.sp, fontWeight = FontWeight.Bold, color = textPrimary)
                    Text(if (tipe == "KELUAR") "Kas Keluar Via" else "Diterima Di", fontSize = 10.sp, fontWeight = FontWeight.SemiBold, color = ApexRed)
                }

                val dynamicMethods = remember(tipe, allMethods) {
                    com.gudangku.admin.utils.PaymentMethodStore.methodsFor(context, tipe)
                }

                // Auto-select first method if current selection is invalid
                LaunchedEffect(dynamicMethods) {
                    if (dynamicMethods.isNotEmpty() && dynamicMethods.none { it.nama == selectedMethodCard }) {
                        selectedMethodCard = dynamicMethods.first().nama
                    }
                }

                Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    dynamicMethods.chunked(2).forEach { pair ->
                        Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                            pair.forEach { pm ->
                                val isSel = selectedMethodCard == pm.nama
                                val icon = when (pm.jenis) {
                                    "TUNAI" -> Icons.Default.Payments
                                    "BANK" -> Icons.Default.AccountBalance
                                    "QRIS" -> Icons.Default.QrCodeScanner
                                    "EWALLET" -> Icons.Default.Smartphone
                                    else -> Icons.Default.CreditCard
                                }
                                Surface(
                                    shape = RoundedCornerShape(10.dp),
                                    color = if (isSel) ApexRedContainer else subCardBg,
                                    border = if (isSel) androidx.compose.foundation.BorderStroke(1.5.dp, ApexRed) else androidx.compose.foundation.BorderStroke(1.dp, borderCol),
                                    modifier = Modifier.weight(1f).clickable {
                                        selectedMethodCard = pm.nama
                                        if (pm.jenis == "BANK") {
                                            selectedBankChip = if (pm.nama.contains("Mandiri", true)) "Mandiri" else if (pm.nama.contains("BRI", true)) "BRI" else "BCA"
                                        }
                                    }
                                ) {
                                    Row(
                                        modifier = Modifier.padding(horizontal = 10.dp, vertical = 8.dp),
                                        verticalAlignment = Alignment.CenterVertically
                                    ) {
                                        Icon(icon, contentDescription = null, tint = if (isSel) ApexRedDark else textSecondary, modifier = Modifier.size(16.dp))
                                        Spacer(modifier = Modifier.width(6.dp))
                                        Column {
                                            Text(pm.nama, fontSize = 11.sp, fontWeight = FontWeight.Bold, color = textPrimary, maxLines = 1)
                                            if (pm.nomorRekening.isNotBlank()) {
                                                Text(pm.nomorRekening, fontSize = 9.sp, color = textSecondary, maxLines = 1)
                                            } else {
                                                Text(pm.jenis, fontSize = 9.sp, color = textSecondary)
                                            }
                                        }
                                    }
                                }
                            }
                            if (pair.size == 1) {
                                Spacer(modifier = Modifier.weight(1f))
                            }
                        }
                    }
                }

                // Detail Bank & Rekening Pengirim / Penerima Card
                Card(
                    colors = CardDefaults.cardColors(containerColor = subCardBg),
                    shape = RoundedCornerShape(12.dp),
                    border = androidx.compose.foundation.BorderStroke(1.dp, borderCol),
                    modifier = Modifier.fillMaxWidth()
                ) {
                    Column(modifier = Modifier.padding(12.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            horizontalArrangement = Arrangement.SpaceBetween,
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Text("Detail Rekening & Mitra", fontSize = 11.sp, fontWeight = FontWeight.Bold, color = textPrimary)
                            Surface(
                                shape = RoundedCornerShape(6.dp),
                                color = ApexRedContainer
                            ) {
                                Text(selectedBankChip, fontSize = 9.sp, fontWeight = FontWeight.Bold, color = ApexRedDark, modifier = Modifier.padding(horizontal = 6.dp, vertical = 2.dp))
                            }
                        }

                        // Bank Pills
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .horizontalScroll(rememberScrollState()),
                            horizontalArrangement = Arrangement.spacedBy(6.dp)
                        ) {
                            listOf("BCA", "Mandiri", "BRI", "BNI", "BSI", "Bank Jago", "Lainnya").forEach { b ->
                                val isB = selectedBankChip == b
                                Surface(
                                    shape = RoundedCornerShape(16.dp),
                                    color = if (isB) ApexRed else cardBg,
                                    border = if (isB) null else androidx.compose.foundation.BorderStroke(1.dp, borderCol),
                                    modifier = Modifier.clickable { selectedBankChip = b }
                                ) {
                                    Text(
                                        text = b,
                                        fontSize = 10.sp,
                                        fontWeight = if (isB) FontWeight.Bold else FontWeight.Normal,
                                        color = if (isB) Color.White else textPrimary,
                                        modifier = Modifier.padding(horizontal = 10.dp, vertical = 4.dp)
                                    )
                                }
                            }
                        }

                        // Inputs: Nama Pemilik Rekening & No. Ref
                        OutlinedTextField(
                            value = namaPemilikRekening,
                            onValueChange = { namaPemilikRekening = it },
                            label = { Text("Nama Pemilik Rekening / Pengirim", fontSize = 11.sp) },
                            placeholder = { Text("a.n. Hendra Setiawan / Kafe Kenangan", fontSize = 11.sp) },
                            leadingIcon = { Icon(Icons.Default.Person, contentDescription = null, modifier = Modifier.size(16.dp)) },
                            singleLine = true,
                            modifier = Modifier.fillMaxWidth(),
                            shape = RoundedCornerShape(8.dp)
                        )

                        OutlinedTextField(
                            value = nomorRekeningRef,
                            onValueChange = { nomorRekeningRef = it },
                            label = { Text("No. Rekening / No. Referensi M-Banking", fontSize = 11.sp) },
                            placeholder = { Text("Contoh: 8821-0492-11 (Ref: MB-92810)", fontSize = 11.sp) },
                            leadingIcon = { Icon(Icons.Default.Tag, contentDescription = null, modifier = Modifier.size(16.dp)) },
                            trailingIcon = {
                                if (nomorRekeningRef.isNotBlank()) {
                                    IconButton(
                                        onClick = {
                                            val clipboard = context.getSystemService(Context.CLIPBOARD_SERVICE) as? ClipboardManager
                                            val clip = ClipData.newPlainText("No. Rekening", nomorRekeningRef.trim())
                                            clipboard?.setPrimaryClip(clip)
                                            Toast.makeText(context, "No. Rekening disalin: ${nomorRekeningRef.trim()}", Toast.LENGTH_SHORT).show()
                                        }
                                    ) {
                                        Icon(
                                            imageVector = Icons.Default.ContentCopy,
                                            contentDescription = "Salin No. Rekening",
                                            tint = ApexRed,
                                            modifier = Modifier.size(18.dp)
                                        )
                                    }
                                }
                            },
                            singleLine = true,
                            modifier = Modifier.fillMaxWidth(),
                            shape = RoundedCornerShape(8.dp)
                        )
                    }
                }
            }

            // 6. Tanggal & Waktu Mutasi
            Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                Text("Tanggal Mutasi", fontSize = 12.sp, fontWeight = FontWeight.Bold, color = textPrimary)
                Surface(
                    shape = RoundedCornerShape(10.dp),
                    color = subCardBg,
                    border = androidx.compose.foundation.BorderStroke(1.dp, borderCol),
                    modifier = Modifier
                        .fillMaxWidth()
                        .clickable { datePickerDialog.show() }
                ) {
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .padding(horizontal = 12.dp, vertical = 10.dp),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.SpaceBetween
                    ) {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Icon(Icons.Default.CalendarToday, contentDescription = null, tint = ApexRed, modifier = Modifier.size(16.dp))
                            Spacer(modifier = Modifier.width(10.dp))
                            Text(tanggal, fontSize = 12.sp, fontWeight = FontWeight.SemiBold, color = textPrimary)
                        }
                        Text("Ubah", fontSize = 11.sp, color = ApexRed, fontWeight = FontWeight.Medium)
                    }
                }
            }

            // 7. Bukti Struk Foto & OCR Scanner Button
            Card(
                colors = CardDefaults.cardColors(containerColor = subCardBg),
                shape = RoundedCornerShape(12.dp),
                border = androidx.compose.foundation.BorderStroke(1.dp, borderCol),
                modifier = Modifier.fillMaxWidth()
            ) {
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(horizontal = 14.dp, vertical = 12.dp),
                    horizontalArrangement = Arrangement.SpaceBetween,
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Row(
                        modifier = Modifier
                            .weight(1f)
                            .then(if (buktiPath != null) Modifier.clickable { showBuktiFull = true } else Modifier),
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Icon(
                            if (buktiPath != null) Icons.Default.CheckCircle else Icons.Default.Receipt,
                            contentDescription = null,
                            tint = if (buktiPath != null) StitchTertiaryDark else textSecondary,
                            modifier = Modifier.size(22.dp)
                        )
                        Spacer(modifier = Modifier.width(10.dp))
                        Column {
                            Text(
                                if (buktiPath != null) "Foto Bukti Terpilih (Ketuk untuk Lihat)" else "Lampiran Bukti Transaksi",
                                fontSize = 12.sp,
                                fontWeight = FontWeight.Bold,
                                color = textPrimary
                            )
                            Text(
                                if (buktiPath != null) File(buktiPath ?: "").name else "Bisa scan via OCR on-device",
                                fontSize = 10.sp,
                                color = if (buktiPath != null) Color(0xFF2563EB) else textSecondary,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis
                            )
                        }
                    }

                    Spacer(modifier = Modifier.width(8.dp))

                    OutlinedButton(
                        onClick = { galleryLauncher.launch("image/*") },
                        enabled = !isOcrProcessing,
                        shape = RoundedCornerShape(8.dp),
                        contentPadding = PaddingValues(horizontal = 12.dp, vertical = 6.dp)
                    ) {
                        if (isOcrProcessing) {
                            CircularProgressIndicator(modifier = Modifier.size(14.dp), color = textPrimary, strokeWidth = 2.dp)
                        } else {
                            Icon(Icons.Default.PhotoCamera, contentDescription = null, modifier = Modifier.size(14.dp))
                            Spacer(modifier = Modifier.width(4.dp))
                            Text(if (buktiPath != null) "Ganti" else "Pilih Foto", fontSize = 11.sp, fontWeight = FontWeight.SemiBold)
                        }
                    }
                }
            }

            // 8. Action Buttons
            Column(
                modifier = Modifier.fillMaxWidth(),
                verticalArrangement = Arrangement.spacedBy(10.dp)
            ) {
                Button(
                    onClick = {
                        val nominal = Formatters.parseInputRibuan(nominalInput)
                        if (nominal <= 0.0) {
                            Toast.makeText(context, "Nominal transaksi tidak boleh kosong!", Toast.LENGTH_SHORT).show()
                            return@Button
                        }

                        val fullKeterangan = buildString {
                            append(keterangan.trim())
                            if (namaPemilikRekening.isNotBlank() || nomorRekeningRef.isNotBlank()) {
                                if (isNotBlank()) append(" • ")
                                if (namaPemilikRekening.isNotBlank()) append("a.n $namaPemilikRekening ")
                                if (nomorRekeningRef.isNotBlank()) append("($nomorRekeningRef)")
                            }
                        }

                        // Auto-save / sync nomor rekening mitra jika diisi atau diperbarui
                        try {
                            val cleanRek = nomorRekeningRef.trim()
                            val cleanNama = namaPemilikRekening.trim()
                            if (cleanRek.isNotBlank() || cleanNama.isNotBlank()) {
                                val matched = allMitraList.firstOrNull { m ->
                                    keterangan.contains("[${m.tagLabel}]", ignoreCase = true) ||
                                    (cleanNama.isNotBlank() && (cleanNama.contains(m.namaMitra, ignoreCase = true) || m.atasNama.contains(cleanNama, ignoreCase = true)))
                                }

                                if (matched != null) {
                                    val updated = matched.copy(
                                        bank = selectedBankChip,
                                        nomorRekening = if (cleanRek.isNotBlank()) cleanRek else matched.nomorRekening,
                                        atasNama = if (cleanNama.isNotBlank()) cleanNama else matched.atasNama
                                    )
                                    MitraRekeningStore.saveOrUpdateMitra(context, updated)
                                } else if (cleanRek.isNotBlank() && cleanNama.isNotBlank()) {
                                    val newMitra = MitraRekening(
                                        id = "mitra_${System.currentTimeMillis()}",
                                        namaMitra = cleanNama,
                                        bank = selectedBankChip,
                                        nomorRekening = cleanRek,
                                        atasNama = cleanNama,
                                        kategoriDefault = selectedKategori,
                                        tagLabel = cleanNama.split(" ").firstOrNull()?.take(15) ?: cleanNama.take(15),
                                        defaultKeterangan = "[$cleanNama] Transaksi",
                                        aktif = true
                                    )
                                    MitraRekeningStore.saveOrUpdateMitra(context, newMitra)
                                }
                            }
                        } catch (e: Exception) {
                            e.printStackTrace()
                        }

                        viewModel.saveCashTransaction(
                            nominal = nominal,
                            tanggal = tanggal,
                            kategori = selectedKategori,
                            tipe = tipe,
                            metode = selectedMethodCard,
                            sumberDana = selectedBankChip,
                            keterangan = fullKeterangan,
                            buktiPath = buktiPath,
                            onSuccess = {
                                viewModel.clearOcrResult()
                                Toast.makeText(context, "Transaksi Kas Berhasil Disimpan!", Toast.LENGTH_SHORT).show()
                                onSuccess()
                            }
                        )
                    },
                    shape = RoundedCornerShape(12.dp),
                    colors = ButtonDefaults.buttonColors(containerColor = if (tipe == "KELUAR") ApexRed else StitchTertiaryDark),
                    elevation = ButtonDefaults.buttonElevation(defaultElevation = 2.dp),
                    modifier = Modifier
                        .fillMaxWidth()
                        .height(50.dp)
                ) {
                    Icon(Icons.Default.Save, contentDescription = null, modifier = Modifier.size(18.dp))
                    Spacer(modifier = Modifier.width(8.dp))
                    Text("Simpan Transaksi", fontWeight = FontWeight.Bold, fontSize = 14.sp)
                }

                OutlinedButton(
                    onClick = { viewModel.clearOcrResult(); onDismiss() },
                    shape = RoundedCornerShape(12.dp),
                    border = androidx.compose.foundation.BorderStroke(1.dp, borderCol),
                    modifier = Modifier
                        .fillMaxWidth()
                        .height(44.dp)
                ) {
                    Text("Batal", fontWeight = FontWeight.SemiBold, fontSize = 13.sp, color = textSecondary)
                }
            }
        }
    }

    if (showBuktiFull && buktiPath != null) {
        com.gudangku.admin.ui.components.FullScreenImageViewer(
            model = buktiPath,
            title = "Bukti Kas: $keterangan",
            onDismiss = { showBuktiFull = false }
        )
    }
}
