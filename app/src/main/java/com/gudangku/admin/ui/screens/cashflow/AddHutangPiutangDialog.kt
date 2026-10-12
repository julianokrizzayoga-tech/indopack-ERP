package com.gudangku.admin.ui.screens.cashflow

import android.app.DatePickerDialog
import android.content.Intent
import android.net.Uri
import android.widget.Toast
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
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
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import coil.compose.AsyncImage
import com.gudangku.admin.GudangKuApp
import com.gudangku.admin.ui.theme.*
import com.gudangku.admin.utils.Formatters
import java.io.File
import java.text.SimpleDateFormat
import java.util.*

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun AddHutangPiutangDialog(
    initialIsAR: Boolean = false,
    onDismiss: () -> Unit,
    onSave: (
        pihak: String,
        nominal: Double,
        tanggal: String,
        jatuhTempo: String,
        keterangan: String,
        dpNominal: Double,
        sumberRekening: String,
        noFaktur: String,
        lampiranUri: String?
    ) -> Unit
) {
    val context = LocalContext.current
    val isDark = MaterialTheme.colorScheme.background.red < 0.5f

    val cardBg = if (isDark) CardDark else Color.White
    val subCardBg = if (isDark) CardDarkElevated else SurfaceContainerLow
    val borderCol = if (isDark) BorderDark else BorderLight
    val textPrimary = MaterialTheme.colorScheme.onBackground
    val textSecondary = if (isDark) TextSecondary else TextSecondaryLight

    var recordType by remember { mutableStateOf(if (initialIsAR) "AR" else "AP") } // AP = Hutang Usaha, AR = Piutang Usaha
    var pihak by remember { mutableStateOf("") }
    val app = context.applicationContext as? GudangKuApp
    val registeredCustomers by (app?.repository?.getAllCustomersFlow() ?: kotlinx.coroutines.flow.flowOf(emptyList())).collectAsState(initial = emptyList())
    var showCustomerPickerDropdown by remember { mutableStateOf(false) }

    var nominalPokokStr by remember { mutableStateOf("") }
    var nominalDpStr by remember { mutableStateOf("0") }
    var selectedCashAccount by remember { mutableStateOf("BCA Giro Operasional") } // "Kas Tunai Gudang", "BCA Giro Operasional", "Mandiri Bisnis Pabrik"

    var selectedTempoDays by remember { mutableStateOf(30) } // 7, 14, 30, 0 (custom)
    val sdf = remember { SimpleDateFormat("dd MMM yyyy", Locale("id", "ID")) }
    val today = remember { Date() }

    var calculatedDueDate by remember(selectedTempoDays) {
        val cal = Calendar.getInstance()
        cal.time = today
        cal.add(Calendar.DAY_OF_YEAR, if (selectedTempoDays > 0) selectedTempoDays else 30)
        mutableStateOf(sdf.format(cal.time))
    }

    val calendar = remember { Calendar.getInstance() }
    val datePickerDialog = remember {
        DatePickerDialog(
            context,
            { _, year, month, dayOfMonth ->
                val cal = Calendar.getInstance().apply { set(year, month, dayOfMonth) }
                calculatedDueDate = sdf.format(cal.time)
                selectedTempoDays = 0
            },
            calendar.get(Calendar.YEAR),
            calendar.get(Calendar.MONTH),
            calendar.get(Calendar.DAY_OF_MONTH)
        )
    }

    var selectedKategori by remember { mutableStateOf(if (initialIsAR) "Penjualan Sablon Cup Kafe" else "Bahan Baku Cup / Biji Plastik PP & Resin") }
    var noFaktur by remember { mutableStateOf("") }
    var catatan by remember { mutableStateOf("") }
    var receiptUri by remember { mutableStateOf<String?>(null) }

    val photoPickerLauncher = rememberLauncherForActivityResult(
        contract = ActivityResultContracts.GetContent()
    ) { uri: Uri? ->
        uri?.let {
            try {
                val inputStream = context.contentResolver.openInputStream(it)
                val destFile = File(context.filesDir, "faktur_${System.currentTimeMillis()}.jpg")
                inputStream?.use { input ->
                    destFile.outputStream().use { output ->
                        input.copyTo(output)
                    }
                }
                receiptUri = destFile.absolutePath
                Toast.makeText(context, "Faktur berhasil dilampirkan", Toast.LENGTH_SHORT).show()
            } catch (e: Exception) {
                Toast.makeText(context, "Gagal memproses file: ${e.message}", Toast.LENGTH_SHORT).show()
            }
        }
    }

    val totalPokok = Formatters.parseInputRibuan(nominalPokokStr)
    val totalDp = Formatters.parseInputRibuan(nominalDpStr)
    val sisaHutang = (totalPokok - totalDp).coerceAtLeast(0.0)
    val dpPercent = if (totalPokok > 0) (totalDp / totalPokok * 100.0).coerceIn(0.0, 100.0) else 0.0
    val sisaPercent = 100.0 - dpPercent

    Dialog(
        onDismissRequest = onDismiss,
        properties = DialogProperties(usePlatformDefaultWidth = false)
    ) {
        Surface(
            modifier = Modifier.fillMaxSize(),
            color = MaterialTheme.colorScheme.background
        ) {
            Scaffold(
                topBar = {
                    Surface(
                        color = cardBg,
                        shadowElevation = 2.dp
                    ) {
                        Column {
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
                                        Row(verticalAlignment = Alignment.CenterVertically) {
                                            Text(
                                                text = if (recordType == "AP") "Catat Hutang Usaha" else "Catat Piutang Usaha",
                                                fontWeight = FontWeight.Bold,
                                                fontSize = 16.sp,
                                                color = textPrimary,
                                                maxLines = 1,
                                                overflow = TextOverflow.Ellipsis
                                            )
                                        }
                                        Text(
                                            text = "Buku Pembukuan Tagihan & Kewajiban Pabrik",
                                            fontSize = 11.sp,
                                            color = textSecondary
                                        )
                                    }
                                }

                                Surface(
                                    shape = RoundedCornerShape(8.dp),
                                    color = if (recordType == "AP") ApexRedContainer else Color(0xFFE8F5E9)
                                ) {
                                    Text(
                                        text = if (recordType == "AP") "HUTANG" else "PIUTANG",
                                        color = if (recordType == "AP") ApexRed else Color(0xFF005321),
                                        fontSize = 11.sp,
                                        fontWeight = FontWeight.Bold,
                                        modifier = Modifier.padding(horizontal = 10.dp, vertical = 5.dp)
                                    )
                                }
                            }
                        }
                    }
                },
                bottomBar = {
                    Surface(
                        color = cardBg,
                        shadowElevation = 8.dp,
                        border = androidx.compose.foundation.BorderStroke(1.dp, borderCol)
                    ) {
                        Column(
                            modifier = Modifier
                                .fillMaxWidth()
                                .padding(horizontal = 16.dp, vertical = 12.dp),
                            verticalArrangement = Arrangement.spacedBy(10.dp)
                        ) {
                            Row(
                                modifier = Modifier.fillMaxWidth(),
                                horizontalArrangement = Arrangement.SpaceBetween,
                                verticalAlignment = Alignment.CenterVertically
                            ) {
                                Text(
                                    text = if (recordType == "AP") "Sisa Hutang Berjalan" else "Sisa Piutang Berjalan",
                                    fontSize = 12.sp,
                                    color = textSecondary
                                )
                                Text(
                                    text = Formatters.formatCurrency(sisaHutang),
                                    fontSize = 17.sp,
                                    fontWeight = FontWeight.Bold,
                                    color = if (recordType == "AP") ApexRed else StitchTertiaryDark
                                )
                            }

                            Row(
                                modifier = Modifier.fillMaxWidth(),
                                horizontalArrangement = Arrangement.spacedBy(10.dp),
                                verticalAlignment = Alignment.CenterVertically
                            ) {
                                OutlinedButton(
                                    onClick = onDismiss,
                                    shape = RoundedCornerShape(10.dp),
                                    modifier = Modifier.weight(1f).height(46.dp),
                                    border = androidx.compose.foundation.BorderStroke(1.dp, borderCol)
                                ) {
                                    Text("Batal", fontSize = 13.sp, fontWeight = FontWeight.SemiBold, color = textPrimary)
                                }

                                Button(
                                    onClick = {
                                        if (pihak.isNotBlank() && totalPokok > 0) {
                                            onSave(
                                                pihak.trim(),
                                                totalPokok,
                                                Formatters.getCurrentDateStr(),
                                                calculatedDueDate,
                                                catatan.trim(),
                                                totalDp,
                                                selectedCashAccount,
                                                noFaktur.trim(),
                                                receiptUri
                                            )
                                        }
                                    },
                                    enabled = pihak.isNotBlank() && totalPokok > 0,
                                    colors = ButtonDefaults.buttonColors(
                                        containerColor = if (recordType == "AP") ApexRed else StitchTertiaryDark,
                                        contentColor = Color.White
                                    ),
                                    shape = RoundedCornerShape(10.dp),
                                    modifier = Modifier.weight(1f).height(46.dp)
                                ) {
                                    Icon(Icons.Default.CheckCircle, contentDescription = null, modifier = Modifier.size(17.dp))
                                    Spacer(modifier = Modifier.width(6.dp))
                                    Text(
                                        text = if (recordType == "AP") "Simpan Hutang" else "Simpan Piutang",
                                        fontWeight = FontWeight.Bold,
                                        fontSize = 13.sp
                                    )
                                }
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

                    // SECTION 1: Jenis Catatan (Utang / Piutang)
                    Card(
                        colors = CardDefaults.cardColors(containerColor = cardBg),
                        shape = RoundedCornerShape(12.dp),
                        border = CardDefaults.outlinedCardBorder().copy(brush = androidx.compose.ui.graphics.SolidColor(borderCol)),
                        modifier = Modifier.fillMaxWidth()
                    ) {
                        Column(modifier = Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                            Text("Jenis Catatan", fontWeight = FontWeight.Bold, fontSize = 12.sp, color = textSecondary)
                            Row(
                                modifier = Modifier.fillMaxWidth(),
                                horizontalArrangement = Arrangement.spacedBy(10.dp)
                            ) {
                                val isAP = recordType == "AP"
                                Surface(
                                    modifier = Modifier
                                        .weight(1f)
                                        .height(44.dp)
                                        .clickable { recordType = "AP" },
                                    shape = RoundedCornerShape(10.dp),
                                    color = if (isAP) ApexRed else subCardBg,
                                    border = androidx.compose.foundation.BorderStroke(1.dp, if (isAP) ApexRed else borderCol)
                                ) {
                                    Row(
                                        modifier = Modifier.fillMaxSize(),
                                        horizontalArrangement = Arrangement.Center,
                                        verticalAlignment = Alignment.CenterVertically
                                    ) {
                                        Icon(
                                            Icons.Default.ArrowOutward,
                                            contentDescription = null,
                                            tint = if (isAP) Color.White else textSecondary,
                                            modifier = Modifier.size(16.dp)
                                        )
                                        Spacer(modifier = Modifier.width(8.dp))
                                        Text(
                                            text = "Hutang",
                                            fontWeight = FontWeight.Bold,
                                            fontSize = 13.sp,
                                            color = if (isAP) Color.White else textPrimary
                                        )
                                    }
                                }

                                val isAR = recordType == "AR"
                                Surface(
                                    modifier = Modifier
                                        .weight(1f)
                                        .height(44.dp)
                                        .clickable { recordType = "AR" },
                                    shape = RoundedCornerShape(10.dp),
                                    color = if (isAR) Color(0xFF005321) else subCardBg,
                                    border = androidx.compose.foundation.BorderStroke(1.dp, if (isAR) Color(0xFF005321) else borderCol)
                                ) {
                                    Row(
                                        modifier = Modifier.fillMaxSize(),
                                        horizontalArrangement = Arrangement.Center,
                                        verticalAlignment = Alignment.CenterVertically
                                    ) {
                                        Icon(
                                            Icons.Default.ArrowDownward,
                                            contentDescription = null,
                                            tint = if (isAR) Color.White else textSecondary,
                                            modifier = Modifier.size(16.dp)
                                        )
                                        Spacer(modifier = Modifier.width(8.dp))
                                        Text(
                                            text = "Piutang",
                                            fontWeight = FontWeight.Bold,
                                            fontSize = 13.sp,
                                            color = if (isAR) Color.White else textPrimary
                                        )
                                    }
                                }
                            }
                        }
                    }

                    // SECTION 2: Pihak Terkait (Customer / Supplier)
                    Card(
                        colors = CardDefaults.cardColors(containerColor = cardBg),
                        shape = RoundedCornerShape(14.dp),
                        border = CardDefaults.outlinedCardBorder().copy(brush = androidx.compose.ui.graphics.SolidColor(borderCol)),
                        modifier = Modifier.fillMaxWidth()
                    ) {
                        Column(modifier = Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                            Row(
                                modifier = Modifier.fillMaxWidth(),
                                horizontalArrangement = Arrangement.SpaceBetween,
                                verticalAlignment = Alignment.CenterVertically
                            ) {
                                Text(
                                    text = if (recordType == "AP") "Nama Supplier / Vendor *" else "Nama Mitra Customer *",
                                    fontWeight = FontWeight.Bold,
                                    fontSize = 13.sp,
                                    color = textPrimary
                                )
                                if (recordType == "AR" && registeredCustomers.isNotEmpty()) {
                                    Text(
                                        text = "${registeredCustomers.size} Mitra Tersedia",
                                        fontSize = 10.sp,
                                        fontWeight = FontWeight.SemiBold,
                                        color = StitchTertiaryDark
                                    )
                                }
                            }

                            Box(modifier = Modifier.fillMaxWidth()) {
                                OutlinedTextField(
                                    value = pihak,
                                    onValueChange = {
                                        pihak = it
                                        if (recordType == "AR") showCustomerPickerDropdown = true
                                    },
                                    label = { Text(if (recordType == "AP") "Nama Supplier" else "Nama Customer / Mitra Toko") },
                                    leadingIcon = {
                                        Icon(
                                            if (recordType == "AP") Icons.Default.Storefront else Icons.Default.Person,
                                            contentDescription = null,
                                            tint = textSecondary,
                                            modifier = Modifier.size(18.dp)
                                        )
                                    },
                                    trailingIcon = {
                                        if (recordType == "AR" && registeredCustomers.isNotEmpty()) {
                                            IconButton(onClick = { showCustomerPickerDropdown = !showCustomerPickerDropdown }) {
                                                Icon(Icons.Default.ArrowDropDown, contentDescription = "Pilih Customer", tint = textSecondary)
                                            }
                                        }
                                    },
                                    placeholder = { Text(if (recordType == "AP") "Contoh: PT Polychemindo Resindo" else "Ketik atau pilih mitra customer...") },
                                    singleLine = true,
                                    modifier = Modifier.fillMaxWidth(),
                                    shape = RoundedCornerShape(10.dp)
                                )

                                if (recordType == "AR" && showCustomerPickerDropdown && registeredCustomers.isNotEmpty()) {
                                    val filteredCust = if (pihak.isBlank()) registeredCustomers else registeredCustomers.filter {
                                        it.namaCustomer.contains(pihak, ignoreCase = true) || (it.namaBisnis?.contains(pihak, ignoreCase = true) == true)
                                    }
                                    if (filteredCust.isNotEmpty()) {
                                        DropdownMenu(
                                            expanded = showCustomerPickerDropdown,
                                            onDismissRequest = { showCustomerPickerDropdown = false },
                                            modifier = Modifier
                                                .fillMaxWidth(0.85f)
                                                .background(cardBg)
                                        ) {
                                            filteredCust.take(6).forEach { cust ->
                                                DropdownMenuItem(
                                                    text = {
                                                        Column {
                                                            Text(cust.namaCustomer, fontWeight = FontWeight.Bold, fontSize = 12.sp, color = textPrimary)
                                                            if (!cust.namaBisnis.isNullOrBlank()) {
                                                                Text(cust.namaBisnis, fontSize = 10.sp, color = textSecondary)
                                                            }
                                                        }
                                                    },
                                                    leadingIcon = {
                                                        Icon(Icons.Default.Store, contentDescription = null, modifier = Modifier.size(16.dp), tint = StitchTertiaryDark)
                                                    },
                                                    onClick = {
                                                        pihak = cust.namaCustomer
                                                        showCustomerPickerDropdown = false
                                                    }
                                                )
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // SECTION 3: Rincian Finansial & Nominal (Live Sisa Tagihan Box)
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
                                Text("Rincian Finansial & Nominal", fontWeight = FontWeight.Bold, fontSize = 13.sp, color = textPrimary)
                                Text("IDR Kurs Rupiah", fontSize = 10.sp, color = textSecondary)
                            }

                            // Nominal Pokok Tagihan
                            Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                                Text(
                                    text = if (recordType == "AP") "Nominal Pokok Tagihan (Total Hutang) *" else "Nominal Pokok Tagihan (Total Piutang) *",
                                    fontSize = 11.sp,
                                    color = textSecondary
                                )
                                OutlinedTextField(
                                    value = nominalPokokStr,
                                    onValueChange = { nominalPokokStr = Formatters.formatInputRibuan(it) },
                                    leadingIcon = {
                                        Text("Rp", fontWeight = FontWeight.Bold, fontSize = 14.sp, color = if (recordType == "AP") ApexRed else StitchTertiaryDark)
                                    },
                                    textStyle = LocalTextStyle.current.copy(fontSize = 18.sp, fontWeight = FontWeight.Bold),
                                    keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number),
                                    singleLine = true,
                                    modifier = Modifier.fillMaxWidth(),
                                    shape = RoundedCornerShape(10.dp)
                                )
                            }

                            // Nominal DP (Uang Muka)
                            Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                                Row(
                                    modifier = Modifier.fillMaxWidth(),
                                    horizontalArrangement = Arrangement.SpaceBetween,
                                    verticalAlignment = Alignment.CenterVertically
                                ) {
                                    Text("Pembayaran Awal / DP (Opsional)", fontSize = 11.sp, color = textSecondary)
                                    Text(
                                        text = "${String.format(Locale.US, "%.1f", dpPercent)}% terbayar",
                                        fontSize = 10.sp,
                                        fontWeight = FontWeight.Bold,
                                        color = if (recordType == "AP") ApexRed else StitchTertiaryDark
                                    )
                                }
                                OutlinedTextField(
                                    value = nominalDpStr,
                                    onValueChange = { nominalDpStr = Formatters.formatInputRibuan(it) },
                                    leadingIcon = { Text("Rp", fontWeight = FontWeight.Medium, fontSize = 13.sp, color = textSecondary) },
                                    keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number),
                                    singleLine = true,
                                    modifier = Modifier.fillMaxWidth(),
                                    shape = RoundedCornerShape(10.dp)
                                )
                            }

                            // Live Sisa Tagihan Box
                            Surface(
                                shape = RoundedCornerShape(10.dp),
                                color = if (recordType == "AP") ApexRedContainer.copy(alpha = 0.35f) else Color(0xFFE8F5E9),
                                border = androidx.compose.foundation.BorderStroke(1.dp, if (recordType == "AP") ApexRed.copy(alpha = 0.4f) else Color(0xFF005321).copy(alpha = 0.4f)),
                                modifier = Modifier.fillMaxWidth()
                            ) {
                                Column(modifier = Modifier.padding(12.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                                    Row(
                                        modifier = Modifier.fillMaxWidth(),
                                        horizontalArrangement = Arrangement.SpaceBetween,
                                        verticalAlignment = Alignment.CenterVertically
                                    ) {
                                        Text(
                                            text = if (recordType == "AP") "Sisa Hutang" else "Sisa Piutang",
                                            fontWeight = FontWeight.Bold,
                                            fontSize = 12.sp,
                                            color = if (recordType == "AP") ApexRedDark else Color(0xFF005321)
                                        )
                                        Text(
                                            text = Formatters.formatCurrency(sisaHutang),
                                            fontSize = 18.sp,
                                            fontWeight = FontWeight.ExtraBold,
                                            color = if (recordType == "AP") ApexRedDark else Color(0xFF005321)
                                        )
                                    }

                                    if (totalDp > 0) {
                                        HorizontalDivider(color = borderCol.copy(alpha = 0.5f))
                                        Row(
                                            modifier = Modifier.fillMaxWidth(),
                                            horizontalArrangement = Arrangement.SpaceBetween
                                        ) {
                                            Text("DP Dibayar: ${Formatters.formatCurrency(totalDp)}", fontSize = 11.sp, color = textSecondary)
                                            Text("${String.format(Locale.US, "%.1f", dpPercent)}% Terbayar", fontSize = 11.sp, fontWeight = FontWeight.SemiBold, color = if (recordType == "AP") ApexRed else Color(0xFF005321))
                                        }
                                    }
                                }
                            }

                            // Sumber Rekening Kas DP (if DP > 0)
                            if (totalDp > 0) {
                                Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                                    Text("Rekening Pembayaran DP:", fontSize = 11.sp, fontWeight = FontWeight.SemiBold, color = textPrimary)
                                    val accounts = listOf(
                                        Pair("Kas Tunai Gudang", "Tunai"),
                                        Pair("BCA Giro Operasional", "BCA"),
                                        Pair("Mandiri Bisnis Pabrik", "Mandiri")
                                    )
                                    Row(
                                        modifier = Modifier.fillMaxWidth(),
                                        horizontalArrangement = Arrangement.spacedBy(8.dp)
                                    ) {
                                        accounts.forEach { (accName, shortLabel) ->
                                            val isSel = selectedCashAccount == accName
                                            Surface(
                                                modifier = Modifier
                                                    .weight(1f)
                                                    .height(38.dp)
                                                    .clickable { selectedCashAccount = accName },
                                                shape = RoundedCornerShape(8.dp),
                                                color = if (isSel) ApexRed else subCardBg,
                                                border = androidx.compose.foundation.BorderStroke(1.dp, if (isSel) ApexRed else borderCol)
                                            ) {
                                                Box(
                                                    contentAlignment = Alignment.Center,
                                                    modifier = Modifier.fillMaxSize().padding(horizontal = 4.dp)
                                                ) {
                                                    Text(
                                                        text = shortLabel,
                                                        fontSize = 11.sp,
                                                        fontWeight = FontWeight.Bold,
                                                        color = if (isSel) Color.White else textPrimary,
                                                        maxLines = 1
                                                    )
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // SECTION 4: Termin Pembayaran & Jatuh Tempo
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
                                Text("Termin Pembayaran (TOP) & Jatuh Tempo", fontWeight = FontWeight.Bold, fontSize = 13.sp, color = textPrimary)
                                Row(verticalAlignment = Alignment.CenterVertically) {
                                    Icon(Icons.Default.CalendarMonth, contentDescription = null, tint = textSecondary, modifier = Modifier.size(13.dp))
                                    Spacer(modifier = Modifier.width(3.dp))
                                    Text("Hari Ini", fontSize = 10.sp, color = textSecondary)
                                }
                            }

                            // Preset chips
                            Row(
                                modifier = Modifier.fillMaxWidth(),
                                horizontalArrangement = Arrangement.spacedBy(6.dp)
                            ) {
                                listOf(
                                    Pair(7, "Tempo 7 Hari"),
                                    Pair(14, "Tempo 14 Hari"),
                                    Pair(30, "Tempo 30 Hari"),
                                    Pair(0, "Pilih Tanggal")
                                ).forEach { (days, label) ->
                                    val isSel = selectedTempoDays == days
                                    Surface(
                                        modifier = Modifier.clickable {
                                            selectedTempoDays = days
                                            if (days == 0) {
                                                datePickerDialog.show()
                                            }
                                        },
                                        shape = RoundedCornerShape(20.dp),
                                        color = if (isSel) ApexRed else subCardBg
                                    ) {
                                        Row(
                                            modifier = Modifier.padding(horizontal = 10.dp, vertical = 6.dp),
                                            verticalAlignment = Alignment.CenterVertically
                                        ) {
                                            if (days == 0) {
                                                Icon(
                                                    Icons.Default.CalendarToday,
                                                    contentDescription = null,
                                                    modifier = Modifier.size(11.dp),
                                                    tint = if (isSel) Color.White else textSecondary
                                                )
                                                Spacer(modifier = Modifier.width(4.dp))
                                            }
                                            Text(
                                                text = label,
                                                fontSize = 10.sp,
                                                fontWeight = if (isSel) FontWeight.Bold else FontWeight.Medium,
                                                color = if (isSel) Color.White else textPrimary
                                            )
                                        }
                                    }
                                }
                            }

                            // Due date display box (Click to pick custom date via calendar)
                            Surface(
                                shape = RoundedCornerShape(10.dp),
                                color = subCardBg,
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .clickable { datePickerDialog.show() }
                            ) {
                                Row(
                                    modifier = Modifier
                                        .fillMaxWidth()
                                        .padding(10.dp),
                                    horizontalArrangement = Arrangement.SpaceBetween,
                                    verticalAlignment = Alignment.CenterVertically
                                ) {
                                    Row(verticalAlignment = Alignment.CenterVertically) {
                                        Surface(
                                            shape = RoundedCornerShape(8.dp),
                                            color = subCardBg,
                                            modifier = Modifier.size(36.dp)
                                        ) {
                                            Box(contentAlignment = Alignment.Center) {
                                                Icon(Icons.Default.EventAvailable, contentDescription = null, tint = ApexRed, modifier = Modifier.size(20.dp))
                                            }
                                        }
                                        Spacer(modifier = Modifier.width(10.dp))
                                        Column {
                                            Text("Batas Akhir Jatuh Tempo", fontSize = 10.sp, color = textSecondary)
                                            Text(calculatedDueDate, fontSize = 13.sp, fontWeight = FontWeight.Bold, color = textPrimary)
                                        }
                                    }

                                    Surface(
                                        shape = RoundedCornerShape(12.dp),
                                        color = StitchTertiaryContainer
                                    ) {
                                        Row(
                                            modifier = Modifier.padding(horizontal = 8.dp, vertical = 3.dp),
                                            verticalAlignment = Alignment.CenterVertically
                                        ) {
                                            Icon(Icons.Default.Shield, contentDescription = null, tint = StitchTertiaryDark, modifier = Modifier.size(12.dp))
                                            Spacer(modifier = Modifier.width(3.dp))
                                            Text(
                                                text = if (selectedTempoDays > 0) "Sisa $selectedTempoDays Hari (Aman)" else "Kustom",
                                                fontSize = 9.sp,
                                                fontWeight = FontWeight.Bold,
                                                color = StitchTertiaryDark
                                            )
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // SECTION 5: Kategori, No Referensi / Faktur & Catatan
                    Card(
                        colors = CardDefaults.cardColors(containerColor = cardBg),
                        shape = RoundedCornerShape(14.dp),
                        border = CardDefaults.outlinedCardBorder().copy(brush = androidx.compose.ui.graphics.SolidColor(borderCol)),
                        modifier = Modifier.fillMaxWidth()
                    ) {
                        Column(modifier = Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                            Text("Kategori & Peruntukan Transaksi", fontWeight = FontWeight.Bold, fontSize = 13.sp, color = textPrimary)

                            // Dropdown/Selector Kategori
                            Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                                Text("Kategori Pembukuan *", fontSize = 11.sp, color = textSecondary)
                                val kategoriList = if (recordType == "AP") {
                                    listOf(
                                        "Bahan Baku Cup / Biji Plastik PP & Resin",
                                        "Tinta Sablon & Masterbatch Warna",
                                        "Sparepart & Pemeliharaan Mesin",
                                        "Logistik & Ekspedisi Distribusi",
                                        "Bahan Pembungkus Dus & Karung",
                                        "Lain-lain / Biaya Umum Pabrik"
                                    )
                                } else {
                                    listOf(
                                        "Penjualan Sablon Cup Kafe",
                                        "Penjualan Cup Polos Grosir",
                                        "Jasa Cetak Sablon Custom",
                                        "Piutang Distributor / Agen",
                                        "Lain-lain / Pendapatan Usaha"
                                    )
                                }

                                var expandedKategori by remember { mutableStateOf(false) }
                                Box(modifier = Modifier.fillMaxWidth()) {
                                    Surface(
                                        modifier = Modifier
                                            .fillMaxWidth()
                                            .clickable { expandedKategori = true },
                                        shape = RoundedCornerShape(10.dp),
                                        color = subCardBg
                                    ) {
                                        Row(
                                            modifier = Modifier.padding(horizontal = 12.dp, vertical = 12.dp),
                                            horizontalArrangement = Arrangement.SpaceBetween,
                                            verticalAlignment = Alignment.CenterVertically
                                        ) {
                                            Text(selectedKategori, fontSize = 12.sp, fontWeight = FontWeight.SemiBold, color = textPrimary)
                                            Icon(Icons.Default.ArrowDropDown, contentDescription = null, tint = textSecondary)
                                        }
                                    }

                                    DropdownMenu(
                                        expanded = expandedKategori,
                                        onDismissRequest = { expandedKategori = false },
                                        modifier = Modifier.background(cardBg)
                                    ) {
                                        kategoriList.forEach { kat ->
                                            DropdownMenuItem(
                                                text = { Text(kat, fontSize = 12.sp, color = textPrimary) },
                                                onClick = {
                                                    selectedKategori = kat
                                                    expandedKategori = false
                                                }
                                            )
                                        }
                                    }
                                }
                            }

                            // No Faktur & Scan Faktur button
                            Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                                Text("Nomor Referensi / Faktur Asli *", fontSize = 11.sp, color = textSecondary)
                                Row(
                                    modifier = Modifier.fillMaxWidth(),
                                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                                    verticalAlignment = Alignment.CenterVertically
                                ) {
                                    OutlinedTextField(
                                        value = noFaktur,
                                        onValueChange = { noFaktur = it },
                                        placeholder = { Text("Contoh: INV-2026/0991", fontSize = 12.sp) },
                                        leadingIcon = { Icon(Icons.Default.Tag, contentDescription = null, tint = textSecondary, modifier = Modifier.size(18.dp)) },
                                        textStyle = LocalTextStyle.current.copy(fontFamily = FontFamily.Monospace, fontWeight = FontWeight.Bold, fontSize = 13.sp),
                                        singleLine = true,
                                        modifier = Modifier.weight(1f).height(50.dp),
                                        shape = RoundedCornerShape(10.dp),
                                        colors = OutlinedTextFieldDefaults.colors(
                                            focusedContainerColor = subCardBg,
                                            unfocusedContainerColor = subCardBg,
                                            focusedBorderColor = ApexRed,
                                            unfocusedBorderColor = borderCol
                                        )
                                    )

                                    OutlinedButton(
                                        onClick = {
                                            photoPickerLauncher.launch("image/*")
                                        },
                                        colors = ButtonDefaults.outlinedButtonColors(
                                            containerColor = subCardBg,
                                            contentColor = ApexRed
                                        ),
                                        border = androidx.compose.foundation.BorderStroke(1.dp, borderCol),
                                        shape = RoundedCornerShape(10.dp),
                                        modifier = Modifier.height(50.dp),
                                        contentPadding = PaddingValues(horizontal = 12.dp, vertical = 0.dp)
                                    ) {
                                        Icon(Icons.Default.DocumentScanner, contentDescription = null, modifier = Modifier.size(18.dp), tint = ApexRed)
                                        Spacer(modifier = Modifier.width(6.dp))
                                        Text("Scan Faktur", fontSize = 12.sp, fontWeight = FontWeight.Bold)
                                    }
                                }
                            }

                            // Catatan / Instruksi
                            Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                                Text("Catatan / Instruksi Pelunasan", fontSize = 11.sp, color = textSecondary)
                                OutlinedTextField(
                                    value = catatan,
                                    onValueChange = { catatan = it },
                                    placeholder = { Text("Contoh: Pembayaran tempo 30 hari via bilyet giro BCA...") },
                                    modifier = Modifier.fillMaxWidth(),
                                    shape = RoundedCornerShape(10.dp),
                                    maxLines = 3
                                )
                            }
                        }
                    }

                    // SECTION 6: Lampiran Bukti Fisik Nota / Faktur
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
                                Text("Lampiran Bukti Fisik Nota / Faktur", fontWeight = FontWeight.Bold, fontSize = 13.sp, color = textPrimary)
                                if (receiptUri != null) {
                                    Text("1 Berkas Terunggah", fontSize = 10.sp, fontWeight = FontWeight.Bold, color = StitchTertiaryDark)
                                }
                            }

                            Row(
                                modifier = Modifier.fillMaxWidth(),
                                horizontalArrangement = Arrangement.spacedBy(8.dp)
                            ) {
                                OutlinedButton(
                                    onClick = { photoPickerLauncher.launch("image/*") },
                                    modifier = Modifier.weight(1f).height(42.dp),
                                    shape = RoundedCornerShape(10.dp)
                                ) {
                                    Icon(Icons.Default.PhotoCamera, contentDescription = null, tint = ApexRed, modifier = Modifier.size(16.dp))
                                    Spacer(modifier = Modifier.width(6.dp))
                                    Text("Ambil Foto", fontSize = 11.sp, fontWeight = FontWeight.SemiBold, color = textPrimary)
                                }

                                OutlinedButton(
                                    onClick = { photoPickerLauncher.launch("image/*") },
                                    modifier = Modifier.weight(1f).height(42.dp),
                                    shape = RoundedCornerShape(10.dp)
                                ) {
                                    Icon(Icons.Default.Image, contentDescription = null, tint = StitchTertiaryDark, modifier = Modifier.size(16.dp))
                                    Spacer(modifier = Modifier.width(6.dp))
                                    Text("Galeri WA", fontSize = 11.sp, fontWeight = FontWeight.SemiBold, color = textPrimary)
                                }
                            }

                            if (receiptUri != null) {
                                Surface(
                                    shape = RoundedCornerShape(10.dp),
                                    color = subCardBg
                                ) {
                                    Row(
                                        modifier = Modifier
                                            .fillMaxWidth()
                                            .padding(10.dp),
                                        horizontalArrangement = Arrangement.SpaceBetween,
                                        verticalAlignment = Alignment.CenterVertically
                                    ) {
                                        Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.weight(1f)) {
                                            AsyncImage(
                                                model = File(receiptUri!!),
                                                contentDescription = null,
                                                modifier = Modifier.size(40.dp).clip(RoundedCornerShape(6.dp))
                                            )
                                            Spacer(modifier = Modifier.width(8.dp))
                                            Column {
                                                Text(File(receiptUri!!).name, fontSize = 11.sp, fontWeight = FontWeight.Bold, color = textPrimary, maxLines = 1, overflow = TextOverflow.Ellipsis)
                                                Text("Bukti tersimpan aman", fontSize = 9.sp, color = textSecondary)
                                            }
                                        }

                                        IconButton(onClick = { receiptUri = null }) {
                                            Icon(Icons.Default.Close, contentDescription = "Hapus", tint = ApexRed, modifier = Modifier.size(16.dp))
                                        }
                                    }
                                }
                            }
                        }
                    }

                    Spacer(modifier = Modifier.height(16.dp))
                }
            }
        }
    }
}
