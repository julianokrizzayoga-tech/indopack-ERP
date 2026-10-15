package com.gudangku.admin.ui.screens.cashflow

import android.app.DatePickerDialog
import android.widget.Toast
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import java.util.Calendar
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.gudangku.admin.data.local.entities.HutangPiutangEntity
import com.gudangku.admin.ui.theme.*
import com.gudangku.admin.utils.Formatters

@Composable
fun HutangPiutangScreen(
    viewModel: CashflowViewModel,
    onBackClick: () -> Unit
) {
    val context = LocalContext.current
    val isDark = MaterialTheme.colorScheme.background.red < 0.5f

    val bgPage = MaterialTheme.colorScheme.background
    val cardBg = if (isDark) CardDark else Color.White
    val subCardBg = if (isDark) CardDarkElevated else SurfaceContainerLow
    val borderCol = if (isDark) BorderDark else BorderLight
    val textPrimary = MaterialTheme.colorScheme.onBackground
    val textSecondary = if (isDark) TextSecondary else TextSecondaryLight

    val allList by viewModel.allHutangPiutang.collectAsState()
    var selectedFilter by remember { mutableStateOf("Semua") } // Semua, HUTANG, PIUTANG
    var searchQuery by remember { mutableStateOf("") }
    var showAddDialog by remember { mutableStateOf(false) }
    var showInvoiceGenerator by remember { mutableStateOf(false) }
    var selectedInvoiceItem by remember { mutableStateOf<HutangPiutangEntity?>(null) }
    var pelunasanItem by remember { mutableStateOf<HutangPiutangEntity?>(null) }
    var lengkapiFakturItem by remember { mutableStateOf<HutangPiutangEntity?>(null) }

    val filtered = allList.filter {
        val matchesType = when (selectedFilter) {
            "HUTANG" -> it.tipe == "HUTANG"
            "PIUTANG" -> it.tipe == "PIUTANG"
            else -> true
        }
        val matchesQuery = searchQuery.isBlank() ||
                it.pihak.contains(searchQuery, ignoreCase = true) ||
                it.keterangan.contains(searchQuery, ignoreCase = true)
        matchesType && matchesQuery
    }

    val totalHutang = allList.filter { it.tipe == "HUTANG" && it.status == "Belum Lunas" }.sumOf { it.nominal }
    val totalPiutang = allList.filter { it.tipe == "PIUTANG" && it.status == "Belum Lunas" }.sumOf { it.nominal }

    Scaffold(
        topBar = {
            Surface(color = cardBg, shadowElevation = 1.dp) {
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(horizontal = 16.dp, vertical = 12.dp),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    IconButton(onClick = onBackClick) {
                        Icon(Icons.Default.ArrowBack, contentDescription = "Kembali")
                    }
                    Spacer(modifier = Modifier.width(4.dp))
                    Text(
                        text = "Hutang Piutang",
                        fontWeight = FontWeight.Bold,
                        fontSize = 17.sp,
                        color = textPrimary,
                        modifier = Modifier.weight(1f)
                    )
                    OutlinedButton(
                        onClick = {
                            selectedInvoiceItem = null
                            showInvoiceGenerator = true
                        },
                        shape = RoundedCornerShape(10.dp),
                        modifier = Modifier.height(34.dp),
                        contentPadding = PaddingValues(horizontal = 10.dp, vertical = 0.dp),
                        colors = ButtonDefaults.outlinedButtonColors(
                            contentColor = ApexRed
                        ),
                        border = androidx.compose.foundation.BorderStroke(1.dp, ApexRed.copy(alpha = 0.6f))
                    ) {
                        Icon(Icons.Default.ReceiptLong, contentDescription = null, modifier = Modifier.size(15.dp))
                        Spacer(modifier = Modifier.width(4.dp))
                        Text("Buat Invoice", fontSize = 11.sp, fontWeight = FontWeight.Bold)
                    }
                }
            }
        },
        floatingActionButton = {
            FloatingActionButton(
                onClick = { showAddDialog = true },
                containerColor = ApexRed,
                contentColor = Color.White,
                shape = RoundedCornerShape(16.dp)
            ) {
                Row(modifier = Modifier.padding(horizontal = 16.dp), verticalAlignment = Alignment.CenterVertically) {
                    Icon(Icons.Default.Add, contentDescription = null)
                    Spacer(modifier = Modifier.width(8.dp))
                    Text("Catat Baru", fontWeight = FontWeight.SemiBold, fontSize = 13.sp)
                }
            }
        }
    ) { padding ->
        Column(
            modifier = Modifier
                .fillMaxSize()
                .background(bgPage)
                .padding(padding)
                .padding(horizontal = 16.dp)
        ) {
            Spacer(modifier = Modifier.height(14.dp))

            // Summary 2 Bento
            Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                Card(
                    modifier = Modifier.weight(1f),
                    colors = CardDefaults.cardColors(containerColor = cardBg),
                    shape = RoundedCornerShape(14.dp),
                    border = CardDefaults.outlinedCardBorder().copy(brush = androidx.compose.ui.graphics.SolidColor(borderCol))
                ) {
                    Column(modifier = Modifier.padding(14.dp)) {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Box(
                                modifier = Modifier
                                    .size(8.dp)
                                    .background(ApexRed, CircleShape)
                            )
                            Spacer(modifier = Modifier.width(6.dp))
                            Text("Hutang (Harus Dibayar)", fontSize = 11.sp, color = textSecondary)
                        }
                        Spacer(modifier = Modifier.height(6.dp))
                        Text(Formatters.formatRupiah(totalHutang), fontWeight = FontWeight.Bold, fontSize = 15.sp, color = ApexRed)
                    }
                }

                Card(
                    modifier = Modifier.weight(1f),
                    colors = CardDefaults.cardColors(containerColor = cardBg),
                    shape = RoundedCornerShape(14.dp),
                    border = CardDefaults.outlinedCardBorder().copy(brush = androidx.compose.ui.graphics.SolidColor(borderCol))
                ) {
                    Column(modifier = Modifier.padding(14.dp)) {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Box(
                                modifier = Modifier
                                    .size(8.dp)
                                    .background(Color(0xFF005321), CircleShape)
                            )
                            Spacer(modifier = Modifier.width(6.dp))
                            Text("Piutang (Akan Diterima)", fontSize = 11.sp, color = textSecondary)
                        }
                        Spacer(modifier = Modifier.height(6.dp))
                        Text(Formatters.formatRupiah(totalPiutang), fontWeight = FontWeight.Bold, fontSize = 15.sp, color = Color(0xFF005321))
                    }
                }
            }

            Spacer(modifier = Modifier.height(14.dp))

            // Search Bar
            OutlinedTextField(
                value = searchQuery,
                onValueChange = { searchQuery = it },
                placeholder = { Text("Cari pihak, keterangan...", fontSize = 12.sp) },
                leadingIcon = { Icon(Icons.Default.Search, contentDescription = null, modifier = Modifier.size(18.dp)) },
                trailingIcon = {
                    if (searchQuery.isNotBlank()) {
                        IconButton(onClick = { searchQuery = "" }, modifier = Modifier.size(24.dp)) {
                            Icon(Icons.Default.Close, contentDescription = "Hapus", modifier = Modifier.size(16.dp))
                        }
                    }
                },
                singleLine = true,
                shape = RoundedCornerShape(10.dp),
                modifier = Modifier.fillMaxWidth()
            )

            Spacer(modifier = Modifier.height(10.dp))

            // Segmented Chips
            Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                listOf("Semua", "HUTANG", "PIUTANG").forEach { f ->
                    val isSel = selectedFilter == f
                    FilterChip(
                        selected = isSel,
                        onClick = { selectedFilter = f },
                        label = { Text(if (f == "Semua") "Semua Data" else f, fontSize = 12.sp) },
                        shape = RoundedCornerShape(8.dp),
                        colors = FilterChipDefaults.filterChipColors(
                            selectedContainerColor = if (f == "HUTANG") ApexRed else if (f == "PIUTANG") Color(0xFF005321) else textPrimary,
                            selectedLabelColor = Color.White
                        )
                    )
                }
            }

            Spacer(modifier = Modifier.height(12.dp))

            // List Hutang Piutang
            if (filtered.isEmpty()) {
                Box(
                    modifier = Modifier
                        .fillMaxWidth()
                        .weight(1f),
                    contentAlignment = Alignment.Center
                ) {
                    Text("Belum ada catatan hutang / piutang", color = textSecondary, fontSize = 13.sp)
                }
            } else {
                LazyColumn(
                    modifier = Modifier.weight(1f),
                    verticalArrangement = Arrangement.spacedBy(10.dp),
                    contentPadding = PaddingValues(bottom = 80.dp)
                ) {
                    items(filtered, key = { it.id }) { item ->
                        val isLunas = item.status == "Lunas"
                        val isHutang = item.tipe == "HUTANG"

                        Card(
                            colors = CardDefaults.cardColors(containerColor = cardBg),
                            shape = RoundedCornerShape(StitchRadius.card),
                            border = androidx.compose.foundation.BorderStroke(1.dp, borderCol),
                            elevation = CardDefaults.cardElevation(defaultElevation = StitchElevation.level0),
                            modifier = Modifier.fillMaxWidth()
                        ) {
                            Column(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .padding(14.dp)
                            ) {
                                // Baris Atas: Badge Tipe (HUTANG / PIUTANG) + Status Badge (LUNAS / BELUM LUNAS) + Tanggal
                                Row(
                                    modifier = Modifier.fillMaxWidth(),
                                    horizontalArrangement = Arrangement.SpaceBetween,
                                    verticalAlignment = Alignment.CenterVertically
                                ) {
                                    Row(
                                        horizontalArrangement = Arrangement.spacedBy(6.dp),
                                        verticalAlignment = Alignment.CenterVertically
                                    ) {
                                        // Tipe Badge
                                        Surface(
                                            color = if (isHutang) Color(0xFFFEE2E2) else Color(0xFFDCFCE7),
                                            shape = RoundedCornerShape(6.dp),
                                            border = androidx.compose.foundation.BorderStroke(1.dp, if (isHutang) Color(0xFFFECACA) else Color(0xFFA7F3D0))
                                        ) {
                                            Text(
                                                text = if (isHutang) "HUTANG" else "PIUTANG",
                                                color = if (isHutang) ApexRed else Color(0xFF005321),
                                                fontWeight = FontWeight.Bold,
                                                fontSize = 11.sp,
                                                modifier = Modifier.padding(horizontal = 8.dp, vertical = 3.dp)
                                            )
                                        }

                                        // Status Badge
                                        Surface(
                                            shape = RoundedCornerShape(6.dp),
                                            color = if (isLunas) Color(0xFFD1FAE5) else Color(0xFFFEF3C7),
                                            border = androidx.compose.foundation.BorderStroke(1.dp, if (isLunas) Color(0xFFA7F3D0) else Color(0xFFFDE68A)),
                                            modifier = Modifier.clickable {
                                                if (isLunas) viewModel.toggleHutangPiutangStatus(item.id, false) else pelunasanItem = item
                                            }
                                        ) {
                                            Row(
                                                modifier = Modifier.padding(horizontal = 7.dp, vertical = 3.dp),
                                                verticalAlignment = Alignment.CenterVertically
                                            ) {
                                                Icon(
                                                    if (isLunas) Icons.Default.CheckCircle else Icons.Default.Pending,
                                                    contentDescription = null,
                                                    tint = if (isLunas) Color(0xFF065F46) else Color(0xFF92400E),
                                                    modifier = Modifier.size(11.dp)
                                                )
                                                Spacer(modifier = Modifier.width(4.dp))
                                                Text(
                                                    text = item.status,
                                                    fontSize = 10.sp,
                                                    fontWeight = FontWeight.Bold,
                                                    color = if (isLunas) Color(0xFF065F46) else Color(0xFF92400E)
                                                )
                                            }
                                        }
                                    }

                                    // Tanggal Catatan
                                    Text(
                                        text = item.tanggal,
                                        fontSize = 11.sp,
                                        color = textSecondary
                                    )
                                }

                                Spacer(modifier = Modifier.height(10.dp))

                                // Baris Tengah: Nama Pihak (Kiri) dan Nominal (Kanan)
                                Row(
                                    modifier = Modifier.fillMaxWidth(),
                                    horizontalArrangement = Arrangement.SpaceBetween,
                                    verticalAlignment = Alignment.Top
                                ) {
                                    Column(modifier = Modifier.weight(1f)) {
                                        Text(
                                            text = item.pihak,
                                            fontWeight = FontWeight.Bold,
                                            fontSize = 15.sp,
                                            color = textPrimary,
                                            maxLines = 1,
                                            overflow = TextOverflow.Ellipsis
                                        )
                                        if (item.keterangan.isNotBlank()) {
                                            Spacer(modifier = Modifier.height(3.dp))
                                            Text(
                                                text = item.keterangan,
                                                fontSize = 12.sp,
                                                color = textSecondary,
                                                maxLines = 2,
                                                overflow = TextOverflow.Ellipsis
                                            )
                                        }
                                    }

                                    Spacer(modifier = Modifier.width(12.dp))

                                    Column(horizontalAlignment = Alignment.End) {
                                        Text(
                                            text = Formatters.formatRupiah(item.nominal),
                                            fontFamily = androidx.compose.ui.text.font.FontFamily.Monospace,
                                            fontWeight = FontWeight.Bold,
                                            fontSize = 16.sp,
                                            color = if (isHutang) ApexRed else Color(0xFF005321)
                                        )
                                        if (!item.jatuhTempo.isNullOrBlank()) {
                                            Spacer(modifier = Modifier.height(3.dp))
                                            Row(verticalAlignment = Alignment.CenterVertically) {
                                                Icon(
                                                    Icons.Default.Schedule,
                                                    contentDescription = null,
                                                    tint = if (!isLunas) ApexRed else textSecondary,
                                                    modifier = Modifier.size(11.dp)
                                                )
                                                Spacer(modifier = Modifier.width(3.dp))
                                                Text(
                                                    text = "Tempo: ${item.jatuhTempo}",
                                                    fontSize = 10.sp,
                                                    fontWeight = FontWeight.Medium,
                                                    color = if (!isLunas) ApexRed else textSecondary
                                                )
                                            }
                                        }
                                    }
                                }

                                Spacer(modifier = Modifier.height(10.dp))
                                HorizontalDivider(thickness = 0.5.dp, color = borderCol)
                                Spacer(modifier = Modifier.height(8.dp))

                                if (item.statusFaktur == "MENUNGGU") {
                                    MenungguFakturBanner { lengkapiFakturItem = item }
                                    Spacer(modifier = Modifier.height(8.dp))
                                }

                                // Baris Bawah: Tombol Aksi Cepat (Status Toggle & Buka/Cetak Faktur Invoice)
                                Row(
                                    modifier = Modifier.fillMaxWidth(),
                                    horizontalArrangement = Arrangement.SpaceBetween,
                                    verticalAlignment = Alignment.CenterVertically
                                ) {
                                    OutlinedButton(
                                        onClick = { if (isLunas) viewModel.toggleHutangPiutangStatus(item.id, false) else pelunasanItem = item },
                                        contentPadding = PaddingValues(horizontal = 10.dp, vertical = 4.dp),
                                        shape = RoundedCornerShape(8.dp),
                                        border = androidx.compose.foundation.BorderStroke(1.dp, if (isLunas) Color(0xFFA7F3D0) else borderCol)
                                    ) {
                                        Icon(
                                            if (isLunas) Icons.Default.Replay else Icons.Default.Check,
                                            contentDescription = null,
                                            modifier = Modifier.size(13.dp),
                                            tint = if (isLunas) textSecondary else Color(0xFF065F46)
                                        )
                                        Spacer(modifier = Modifier.width(4.dp))
                                        Text(
                                            text = if (isLunas) "Ubah Belum Lunas" else "Catat Pembayaran",
                                            fontSize = 11.sp,
                                            fontWeight = FontWeight.SemiBold,
                                            color = if (isLunas) textSecondary else Color(0xFF065F46)
                                        )
                                    }

                                    Button(
                                        onClick = {
                                            selectedInvoiceItem = item
                                            showInvoiceGenerator = true
                                        },
                                        contentPadding = PaddingValues(horizontal = 12.dp, vertical = 4.dp),
                                        shape = RoundedCornerShape(8.dp),
                                        colors = ButtonDefaults.buttonColors(
                                            containerColor = if (isHutang) Color(0xFFFEE2E2) else Color(0xFFDCFCE7),
                                            contentColor = if (isHutang) ApexRed else Color(0xFF065F46)
                                        ),
                                        elevation = ButtonDefaults.buttonElevation(defaultElevation = 0.dp)
                                    ) {
                                        Icon(Icons.Default.ReceiptLong, contentDescription = null, modifier = Modifier.size(14.dp))
                                        Spacer(modifier = Modifier.width(5.dp))
                                        Text("Faktur Invoice", fontSize = 11.sp, fontWeight = FontWeight.Bold)
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    if (showAddDialog) {
        var tipeInput by remember { mutableStateOf("HUTANG") }
        var pihakInput by remember { mutableStateOf("") }
        var nominalInput by remember { mutableStateOf("") }
        var ketInput by remember { mutableStateOf("") }
        var jatuhTempoInput by remember { mutableStateOf("") }
        val cal = Calendar.getInstance()
        val datePickerDialog = remember {
            DatePickerDialog(
                context,
                { _, year, month, dayOfMonth ->
                    jatuhTempoInput = String.format("%04d-%02d-%02d", year, month + 1, dayOfMonth)
                },
                cal.get(Calendar.YEAR),
                cal.get(Calendar.MONTH),
                cal.get(Calendar.DAY_OF_MONTH)
            )
        }

        androidx.compose.ui.window.Dialog(onDismissRequest = { showAddDialog = false }) {
            Card(
                shape = RoundedCornerShape(16.dp),
                colors = CardDefaults.cardColors(containerColor = cardBg),
                border = androidx.compose.foundation.BorderStroke(1.dp, borderCol),
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(vertical = 16.dp)
            ) {
                Column(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(20.dp),
                    verticalArrangement = Arrangement.spacedBy(14.dp)
                ) {
                    // Header
                    Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
                        Text(
                            text = "Tambah Catatan Hutang/Piutang",
                            fontWeight = FontWeight.Bold,
                            fontSize = 16.sp,
                            color = textPrimary
                        )
                        Text(
                            text = "Pencatatan kewajiban & piutang berjalan usaha",
                            fontSize = 11.sp,
                            color = textSecondary
                        )
                    }

                    // Symmetrical 50/50 Tabs (Utang vs Piutang)
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.spacedBy(10.dp)
                    ) {
                        val isHutang = tipeInput == "HUTANG"
                        Surface(
                            modifier = Modifier
                                .weight(1f)
                                .height(42.dp)
                                .clickable { tipeInput = "HUTANG" },
                            shape = RoundedCornerShape(10.dp),
                            color = if (isHutang) ApexRed else subCardBg,
                            border = androidx.compose.foundation.BorderStroke(
                                1.dp,
                                if (isHutang) ApexRed else borderCol
                            )
                        ) {
                            Row(
                                modifier = Modifier.fillMaxSize(),
                                horizontalArrangement = Arrangement.Center,
                                verticalAlignment = Alignment.CenterVertically
                            ) {
                                Icon(
                                    Icons.Default.ArrowOutward,
                                    contentDescription = null,
                                    tint = if (isHutang) Color.White else textSecondary,
                                    modifier = Modifier.size(16.dp)
                                )
                                Spacer(modifier = Modifier.width(6.dp))
                                Text(
                                    text = "Hutang",
                                    fontWeight = FontWeight.Bold,
                                    fontSize = 13.sp,
                                    color = if (isHutang) Color.White else textPrimary
                                )
                            }
                        }

                        val isPiutang = tipeInput == "PIUTANG"
                        Surface(
                            modifier = Modifier
                                .weight(1f)
                                .height(42.dp)
                                .clickable { tipeInput = "PIUTANG" },
                            shape = RoundedCornerShape(10.dp),
                            color = if (isPiutang) Color(0xFF005321) else subCardBg,
                            border = androidx.compose.foundation.BorderStroke(
                                1.dp,
                                if (isPiutang) Color(0xFF005321) else borderCol
                            )
                        ) {
                            Row(
                                modifier = Modifier.fillMaxSize(),
                                horizontalArrangement = Arrangement.Center,
                                verticalAlignment = Alignment.CenterVertically
                            ) {
                                Icon(
                                    Icons.Default.ArrowDownward,
                                    contentDescription = null,
                                    tint = if (isPiutang) Color.White else textSecondary,
                                    modifier = Modifier.size(16.dp)
                                )
                                Spacer(modifier = Modifier.width(6.dp))
                                Text(
                                    text = "Piutang",
                                    fontWeight = FontWeight.Bold,
                                    fontSize = 13.sp,
                                    color = if (isPiutang) Color.White else textPrimary
                                )
                            }
                        }
                    }

                    // Form Fields
                    OutlinedTextField(
                        value = pihakInput,
                        onValueChange = { pihakInput = it },
                        label = { Text(if (tipeInput == "HUTANG") "Nama Supplier / Vendor" else "Nama Customer / Mitra", fontSize = 11.sp) },
                        placeholder = { Text(if (tipeInput == "HUTANG") "PT / Rekan Supplier..." else "Nama Customer / Toko...", fontSize = 11.sp) },
                        leadingIcon = {
                            Icon(
                                if (tipeInput == "HUTANG") Icons.Default.Storefront else Icons.Default.Person,
                                contentDescription = null,
                                tint = textSecondary,
                                modifier = Modifier.size(18.dp)
                            )
                        },
                        modifier = Modifier.fillMaxWidth(),
                        singleLine = true,
                        shape = RoundedCornerShape(10.dp)
                    )

                    OutlinedTextField(
                        value = nominalInput,
                        onValueChange = { nominalInput = Formatters.formatInputRibuan(it) },
                        label = { Text("Nominal (Rp)", fontSize = 11.sp) },
                        placeholder = { Text("0", fontSize = 11.sp) },
                        leadingIcon = {
                            Text(
                                "Rp",
                                fontWeight = FontWeight.Bold,
                                fontSize = 13.sp,
                                color = if (tipeInput == "HUTANG") ApexRed else Color(0xFF005321)
                            )
                        },
                        keyboardOptions = androidx.compose.foundation.text.KeyboardOptions(
                            keyboardType = androidx.compose.ui.text.input.KeyboardType.Number
                        ),
                        modifier = Modifier.fillMaxWidth(),
                        singleLine = true,
                        shape = RoundedCornerShape(10.dp)
                    )

                    Box(modifier = Modifier.fillMaxWidth()) {
                        OutlinedTextField(
                            value = jatuhTempoInput,
                            onValueChange = { },
                            readOnly = true,
                            label = { Text("Tgl Jatuh Tempo (Opsional)", fontSize = 11.sp) },
                            placeholder = { Text("Pilih tanggal kalender...", fontSize = 11.sp) },
                            trailingIcon = {
                                IconButton(onClick = { datePickerDialog.show() }) {
                                    Icon(Icons.Default.DateRange, contentDescription = "Pilih Tanggal", tint = textSecondary)
                                }
                            },
                            modifier = Modifier.fillMaxWidth(),
                            singleLine = true,
                            shape = RoundedCornerShape(10.dp)
                        )
                        Box(
                            modifier = Modifier
                                .matchParentSize()
                                .clickable { datePickerDialog.show() }
                        )
                    }

                    OutlinedTextField(
                        value = ketInput,
                        onValueChange = { ketInput = it },
                        label = { Text("Keterangan / Catatan", fontSize = 11.sp) },
                        placeholder = { Text("Contoh: Pembelian biji plastik PP...", fontSize = 11.sp) },
                        modifier = Modifier.fillMaxWidth(),
                        maxLines = 2,
                        shape = RoundedCornerShape(10.dp)
                    )

                    Spacer(modifier = Modifier.height(4.dp))

                    // Symmetrical Action Buttons (50% / 50%)
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.spacedBy(10.dp),
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        OutlinedButton(
                            onClick = { showAddDialog = false },
                            shape = RoundedCornerShape(10.dp),
                            modifier = Modifier
                                .weight(1f)
                                .height(44.dp),
                            border = androidx.compose.foundation.BorderStroke(1.dp, borderCol),
                            contentPadding = PaddingValues(horizontal = 8.dp, vertical = 0.dp)
                        ) {
                            Text("Batal", fontSize = 13.sp, fontWeight = FontWeight.SemiBold, color = textPrimary)
                        }

                        Button(
                            onClick = {
                                val nom = Formatters.parseInputRibuan(nominalInput)
                                if (pihakInput.isBlank() || nom <= 0.0) {
                                    Toast.makeText(context, "Pihak & nominal wajib diisi!", Toast.LENGTH_SHORT).show()
                                    return@Button
                                }
                                viewModel.saveHutangPiutang(
                                    tipe = tipeInput,
                                    pihak = pihakInput.trim(),
                                    keterangan = ketInput.trim(),
                                    nominal = nom,
                                    tanggal = Formatters.getCurrentDateStr(),
                                    jatuhTempo = jatuhTempoInput.ifBlank { null },
                                    onSuccess = {
                                        showAddDialog = false
                                        Toast.makeText(context, "Data tersimpan!", Toast.LENGTH_SHORT).show()
                                    }
                                )
                            },
                            shape = RoundedCornerShape(10.dp),
                            modifier = Modifier
                                .weight(1f)
                                .height(44.dp),
                            colors = ButtonDefaults.buttonColors(
                                containerColor = if (tipeInput == "HUTANG") ApexRed else Color(0xFF005321),
                                contentColor = Color.White
                            ),
                            contentPadding = PaddingValues(horizontal = 8.dp, vertical = 0.dp)
                        ) {
                            Icon(Icons.Default.CheckCircle, contentDescription = null, modifier = Modifier.size(16.dp))
                            Spacer(modifier = Modifier.width(6.dp))
                            Text("Simpan", fontSize = 13.sp, fontWeight = FontWeight.Bold)
                        }
                    }
                }
            }
        }
    }

    lengkapiFakturItem?.let { target ->
        LengkapiFakturDialog(
            item = target,
            onDismiss = { lengkapiFakturItem = null },
            onSave = { nomor, tanggal, biaya, potongan ->
                viewModel.completeSupplierInvoice(target, nomor, tanggal, biaya, potongan) { lengkapiFakturItem = null }
            }
        )
    }

    pelunasanItem?.let { target ->
        PelunasanDialog(
            item = target,
            onDismiss = { pelunasanItem = null },
            onSave = { jumlah, rekening, bukti ->
                viewModel.recordPelunasan(target, jumlah, rekening, bukti) { pelunasanItem = null }
            }
        )
    }

    if (showInvoiceGenerator) {
        HpInvoiceGeneratorDialog(
            initialItem = selectedInvoiceItem,
            onDismiss = {
                showInvoiceGenerator = false
                selectedInvoiceItem = null
            },
            onSaveToLedger = { tipe, pihak, nominal, tanggal, jatuhTempo, keterangan, status ->
                viewModel.saveHutangPiutang(
                    tipe = tipe,
                    pihak = pihak,
                    keterangan = keterangan,
                    nominal = nominal,
                    tanggal = tanggal,
                    jatuhTempo = jatuhTempo,
                    onSuccess = {
                        Toast.makeText(context, "Invoice tersimpan ke buku Hutang Piutang!", Toast.LENGTH_SHORT).show()
                    }
                )
            }
        )
    }
}
