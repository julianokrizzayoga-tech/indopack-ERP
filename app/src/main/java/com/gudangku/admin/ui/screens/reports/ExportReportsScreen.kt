package com.gudangku.admin.ui.screens.reports

import android.content.Intent
import android.widget.Toast
import androidx.compose.animation.core.*
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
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
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.core.content.FileProvider
import androidx.lifecycle.viewmodel.compose.viewModel
import androidx.navigation.NavController
import com.gudangku.admin.ui.theme.*
import kotlinx.coroutines.launch

@Composable
fun ExportReportsScreen(
    navController: NavController,
    viewModel: ReportsViewModel = viewModel()
) {
    val context = LocalContext.current
    val coroutineScope = rememberCoroutineScope()

    val isDark = MaterialTheme.colorScheme.background.red < 0.5f

    val bgPage = MaterialTheme.colorScheme.background
    val cardBg = if (isDark) CardDark else Color.White
    val subCardBg = if (isDark) CardDarkElevated else SurfaceContainerLow
    val borderCol = if (isDark) BorderDark else BorderLight
    val textPrimary = MaterialTheme.colorScheme.onBackground
    val textSecondary = if (isDark) TextSecondary else TextSecondaryLight
    val textTertiary = if (isDark) TextTertiary else TextTertiaryLight

    var selectedReportType by remember { mutableStateOf(4) } // 4: Masterlist Indopack, 1: Rekap Mutasi, 2: Kartu Stok, 3: Cashflow, 0: Master
    var selectedPreset by remember { mutableStateOf("Bulan Ini") }
    var customStart by remember { mutableStateOf<String?>(null) }
    var customEnd by remember { mutableStateOf<String?>(null) }
    var showRangePicker by remember { mutableStateOf(false) }
    var isGenerating by remember { mutableStateOf(false) }
    var isDownloaded by remember { mutableStateOf(false) }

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
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        IconButton(onClick = { navController.popBackStack() }) {
                            Icon(Icons.Default.ArrowBack, contentDescription = "Kembali", tint = textPrimary)
                        }
                        Spacer(modifier = Modifier.width(4.dp))
                        Column {
                            Text(
                                text = "Export Laporan Excel",
                                fontSize = 16.sp,
                                fontWeight = FontWeight.Bold,
                                color = textPrimary
                            )
                            Text(
                                text = "Format Resmi Pembukuan & Audit (.xlsx)",
                                fontSize = 11.sp,
                                color = textSecondary
                            )
                        }
                    }
                }
            }
        },
        containerColor = bgPage
    ) { padding ->
        LazyColumn(
            modifier = Modifier
                .fillMaxSize()
                .padding(padding),
            contentPadding = PaddingValues(bottom = 96.dp)
        ) {
            item {
                OutlinedButton(
                    onClick = { navController.navigate(com.gudangku.admin.ui.navigation.Screen.UmurPiutang.route) },
                    modifier = Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 8.dp)
                ) { Text("Umur Piutang: siapa telat bayar & tagih via WA →") }
                OutlinedButton(
                    onClick = { navController.navigate(com.gudangku.admin.ui.navigation.Screen.RekonsiliasiBank.route) },
                    modifier = Modifier.fillMaxWidth().padding(horizontal = 16.dp)
                ) { Text("Rekonsiliasi Bank: cocokkan mutasi rekening →") }
                OutlinedButton(
                    onClick = { navController.navigate(com.gudangku.admin.ui.navigation.Screen.AnalisisCustomer.route) },
                    modifier = Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 8.dp)
                ) { Text("Analisis per Customer: omzet, laba, lama bayar →") }
                OutlinedButton(
                    onClick = { navController.navigate(com.gudangku.admin.ui.navigation.Screen.HppCustomer.createRoute(null)) },
                    modifier = Modifier.fillMaxWidth().padding(horizontal = 16.dp)
                ) { Text("HPP per Customer →") }
                OutlinedButton(
                    onClick = { navController.navigate(com.gudangku.admin.ui.navigation.Screen.CocokPembelian.route) },
                    modifier = Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 8.dp)
                ) { Text("Cocokkan Pembelian: PO, barang masuk, faktur →") }
                OutlinedButton(
                    onClick = { navController.navigate(com.gudangku.admin.ui.navigation.Screen.StokLambat.route) },
                    modifier = Modifier.fillMaxWidth().padding(horizontal = 16.dp)
                ) { Text("Stok Lambat Laku: modal yang mengendap →") }
            }
            // 0. TUTUP BUKU (Owner): kunci periode yang sudah selesai, seperti lock date Odoo
            if (com.gudangku.admin.auth.FirebaseAuthManager.isOwner()) {
                item {
                    var terkunci by remember { mutableStateOf<String?>(null) }
                    var konfirmasi by remember { mutableStateOf(false) }
                    val akhirBulanLalu = remember { java.time.LocalDate.now().withDayOfMonth(1).minusDays(1).toString() }
                    LaunchedEffect(Unit) { terkunci = viewModel.tanggalTutupBuku() }
                    Card(
                        modifier = Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 8.dp),
                        shape = RoundedCornerShape(14.dp),
                        colors = CardDefaults.cardColors(containerColor = cardBg),
                        border = androidx.compose.foundation.BorderStroke(1.dp, borderCol)
                    ) {
                        Column(modifier = Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                            Text("TUTUP BUKU", fontSize = 11.sp, fontWeight = FontWeight.Bold, color = textSecondary)
                            Text(
                                terkunci?.let { "Terkunci sampai $it" } ?: "Belum ada periode yang ditutup",
                                fontSize = 14.sp,
                                fontWeight = FontWeight.SemiBold,
                                color = textPrimary
                            )
                            Text(
                                "Laporan bulan yang sudah ditutup tidak berubah lagi. Transaksi bertanggal di periode itu tetap bisa dicatat, tapi jurnalnya masuk ke tanggal sesudah tutup buku.",
                                fontSize = 11.sp,
                                color = textSecondary
                            )
                            if (terkunci == null || terkunci!! < akhirBulanLalu) {
                                OutlinedButton(onClick = { konfirmasi = true }) { Text("Tutup buku sampai $akhirBulanLalu") }
                            }
                        }
                    }
                    var laporan by remember { mutableStateOf<com.gudangku.admin.data.repository.LaporanJurnal?>(null) }
                    var bulan by remember { mutableStateOf(java.time.YearMonth.now()) }
                    var pesananBulan by remember { mutableStateOf<List<Pair<com.gudangku.admin.data.local.entities.InvoiceEntity, com.gudangku.admin.data.repository.LabaPesanan>>>(emptyList()) }
                    LaunchedEffect(terkunci, bulan) {
                        laporan = viewModel.laporanBulan(bulan)
                        pesananBulan = viewModel.labaPesananBulan(bulan)
                    }
                    laporan?.let { lj ->
                        val l = lj.laporan
                        val rp = { v: Double -> com.gudangku.admin.utils.Formatters.formatRupiah(v) }
                        Card(
                            modifier = Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 4.dp),
                            shape = RoundedCornerShape(14.dp),
                            colors = CardDefaults.cardColors(containerColor = cardBg),
                            border = androidx.compose.foundation.BorderStroke(1.dp, borderCol)
                        ) {
                            Column(modifier = Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                                Row(verticalAlignment = Alignment.CenterVertically) {
                                    Text("LAPORAN KEUANGAN (DARI JURNAL)", fontSize = 11.sp, fontWeight = FontWeight.Bold, color = textSecondary, modifier = Modifier.weight(1f))
                                    TextButton(onClick = { bulan = bulan.minusMonths(1) }) { Text("‹") }
                                    Text(
                                        bulan.month.getDisplayName(java.time.format.TextStyle.SHORT, java.util.Locale("id", "ID")) + " ${bulan.year}",
                                        fontSize = 12.sp,
                                        fontWeight = FontWeight.SemiBold,
                                        color = textPrimary
                                    )
                                    TextButton(onClick = { bulan = bulan.plusMonths(1) }, enabled = bulan < java.time.YearMonth.now()) { Text("›") }
                                }
                                listOf(
                                    "Pendapatan" to l.pendapatan,
                                    "Beban (HPP, sablon, ongkir, fee, biaya)" to -l.beban,
                                    "Total aset" to l.aset,
                                    "Kewajiban" to l.kewajiban,
                                    "Modal + laba ditahan" to l.ekuitas + l.labaDitahan
                                ).forEach { (label, nilai) ->
                                    Row {
                                        Text(label, fontSize = 12.sp, color = textSecondary, modifier = Modifier.weight(1f))
                                        Text(rp(nilai), fontSize = 12.sp, color = textPrimary)
                                    }
                                }
                                HorizontalDivider(color = borderCol)
                                Row {
                                    Text("Laba bersih", fontSize = 13.sp, fontWeight = FontWeight.Bold, color = textPrimary, modifier = Modifier.weight(1f))
                                    Text(rp(l.labaPeriode), fontSize = 13.sp, fontWeight = FontWeight.Bold, color = if (l.labaPeriode < 0) ApexRed else Color(0xFF059669))
                                }
                                HorizontalDivider(color = borderCol)
                                Text("CEK KONSISTENSI", fontSize = 11.sp, fontWeight = FontWeight.Bold, color = textSecondary)
                                lj.cek.forEach { c ->
                                    Row {
                                        Text(c.nama, fontSize = 12.sp, color = textSecondary, modifier = Modifier.weight(1f))
                                        Text(
                                            if (c.cocok) "Cocok" else "Periksa (${rp(c.selisih)})",
                                            fontSize = 12.sp,
                                            fontWeight = FontWeight.SemiBold,
                                            color = if (c.cocok) Color(0xFF059669) else ApexRed
                                        )
                                    }
                                }
                                Text("Rincian lengkap (neraca saldo, jurnal umum, buku besar) ada di ekspor Buku Kas.", fontSize = 11.sp, color = textSecondary)
                                if (pesananBulan.isNotEmpty()) {
                                    HorizontalDivider(color = borderCol)
                                    Text("LABA PER PESANAN (${pesananBulan.size})", fontSize = 11.sp, fontWeight = FontWeight.Bold, color = textSecondary)
                                    pesananBulan.forEach { (inv, lp) ->
                                        Row {
                                            Text(inv.nomorInvoice, fontSize = 11.sp, fontFamily = androidx.compose.ui.text.font.FontFamily.Monospace, color = ApexRed, modifier = Modifier.weight(1f))
                                            Text(
                                                rp(lp.laba) + String.format(java.util.Locale("id", "ID"), " (%.1f%%)", lp.marginPersen),
                                                fontSize = 11.sp,
                                                color = if (lp.laba < 0) ApexRed else Color(0xFF059669)
                                            )
                                        }
                                    }
                                }
                            }
                        }
                    }
                    if (konfirmasi) {
                        AlertDialog(
                            onDismissRequest = { konfirmasi = false },
                            title = { Text("Tutup buku?") },
                            text = { Text("Periode sampai $akhirBulanLalu dikunci permanen dan tidak bisa dibuka lagi. Pastikan semua transaksi bulan itu sudah dicatat.") },
                            confirmButton = {
                                TextButton(onClick = {
                                    konfirmasi = false
                                    coroutineScope.launch {
                                        try {
                                            viewModel.tutupBuku(akhirBulanLalu)
                                            terkunci = akhirBulanLalu
                                            Toast.makeText(context, "Buku ditutup sampai $akhirBulanLalu", Toast.LENGTH_SHORT).show()
                                        } catch (e: Exception) {
                                            Toast.makeText(context, e.message ?: "Gagal tutup buku", Toast.LENGTH_LONG).show()
                                        }
                                    }
                                }) { Text("Tutup Buku") }
                            },
                            dismissButton = { TextButton(onClick = { konfirmasi = false }) { Text("Batal") } }
                        )
                    }
                }
            }

            // 1. TOP BANNER
            item {
                Column(modifier = Modifier.padding(horizontal = 16.dp, vertical = 8.dp)) {
                    Card(
                        modifier = Modifier.fillMaxWidth(),
                        shape = RoundedCornerShape(12.dp),
                        colors = CardDefaults.cardColors(containerColor = cardBg),
                        border = androidx.compose.foundation.BorderStroke(1.dp, borderCol)
                    ) {
                        Row(
                            modifier = Modifier.padding(14.dp),
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Box(
                                modifier = Modifier
                                    .size(38.dp)
                                    .clip(RoundedCornerShape(8.dp))
                                    .background(ApexRedContainer),
                                contentAlignment = Alignment.Center
                            ) {
                                Icon(Icons.Default.TableView, contentDescription = null, tint = ApexRed, modifier = Modifier.size(20.dp))
                            }
                            Spacer(modifier = Modifier.width(12.dp))
                            Column {
                                Text(
                                    text = "Pusat Rekapitulasi Data Pabrik",
                                    fontSize = 13.sp,
                                    fontWeight = FontWeight.Bold,
                                    color = textPrimary
                                )
                                Text(
                                    text = "Pilih salah satu format laporan di bawah untuk mengunduh file spreadsheet resmi.",
                                    fontSize = 11.sp,
                                    color = textSecondary,
                                    lineHeight = 15.sp
                                )
                            }
                        }
                    }

                    Spacer(modifier = Modifier.height(14.dp))

                    // 2. REPORT SELECTION CARDS
                    Text(
                        text = "1. PILIH JENIS LAPORAN",
                        fontSize = 10.sp,
                        fontWeight = FontWeight.Bold,
                        color = textTertiary,
                        letterSpacing = 1.sp
                    )

                    Spacer(modifier = Modifier.height(8.dp))

                    val reports = listOf(
                        StitchReportItem(4, "Masterlist Order & Analisis HPP", "INDOPACK", "Format resmi Indopack: Modal BOM, Omset, Profit Orderan, & Sisa Piutang.", Icons.Default.Analytics, isRecommended = true),
                        StitchReportItem(1, "Rekap Mutasi Stok", "MUTASI GUDANG", "Ringkasan pergerakan barang: Stok Awal, Masuk, Keluar, Stok Akhir, & Valuasi.", Icons.Default.Warehouse),
                        StitchReportItem(2, "Kartu Stok (Audit Detail)", "AUDIT TRAIL", "Riwayat kronologis mutasi: Tanggal, Waktu, No. Dokumen Ref, Rekanan, & Saldo Berjalan.", Icons.Default.History),
                        StitchReportItem(0, "Master Katalog Barang", "KATALOG PRODUK", "Katalog lengkap 18 atribut: Kode, Nama, Model, Ukuran, Rasio UOM, & Saldo Stok.", Icons.Default.Inventory2),
                        StitchReportItem(3, "Buku Kas & Arus Kas", "BUKU KAS", "Laporan buku kas per bulan: Debit, Kredit, Akun Kas, & Saldo Berjalan Kumulatif.", Icons.Default.Payments),
                        StitchReportItem(5, "Restock Barang Masuk", "RESTOCK & PO", "Riwayat barang masuk dari supplier: No. PO, No. SJ, Jumlah Dus/Pcs, & Tagihan.", Icons.Default.LocalShipping),
                        StitchReportItem(6, "Stock Opname (Audit Fisik)", "STOCK OPNAME", "Audit stok fisik vs sistem: Stok Sistem, Fisik, Selisih, & Dampak Finansial.", Icons.Default.FactCheck),
                        StitchReportItem(7, "Jadwal & Kinerja Operator", "PRODUKSI", "Audit efisiensi produksi: No. SPK, Operator, Target vs Selesai, & Jam Kerja.", Icons.Default.Engineering)
                    )

                    reports.forEach { r ->
                        val isSelected = selectedReportType == r.id
                        Card(
                            modifier = Modifier
                                .fillMaxWidth()
                                .padding(vertical = 4.dp)
                                .clickable { selectedReportType = r.id },
                            shape = RoundedCornerShape(12.dp),
                            colors = CardDefaults.cardColors(
                                containerColor = if (isSelected) ApexRed.copy(alpha = 0.08f) else cardBg
                            ),
                            border = androidx.compose.foundation.BorderStroke(
                                if (isSelected) 1.5.dp else 1.dp,
                                if (isSelected) ApexRed else borderCol
                            )
                        ) {
                            Row(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .padding(12.dp),
                                verticalAlignment = Alignment.CenterVertically
                            ) {
                                Box(
                                    modifier = Modifier
                                        .size(38.dp)
                                        .clip(RoundedCornerShape(8.dp))
                                        .background(if (isSelected) ApexRed else subCardBg),
                                    contentAlignment = Alignment.Center
                                ) {
                                    Icon(
                                        r.icon,
                                        contentDescription = null,
                                        tint = if (isSelected) Color.White else textSecondary,
                                        modifier = Modifier.size(20.dp)
                                    )
                                }

                                Spacer(modifier = Modifier.width(12.dp))

                                Column(modifier = Modifier.weight(1f)) {
                                    Row(
                                        verticalAlignment = Alignment.CenterVertically,
                                        horizontalArrangement = Arrangement.spacedBy(6.dp)
                                    ) {
                                        Text(
                                            text = r.title,
                                            fontSize = 13.sp,
                                            fontWeight = FontWeight.Bold,
                                            color = textPrimary,
                                            modifier = Modifier.weight(1f, fill = false)
                                        )
                                        if (r.isRecommended) {
                                            Surface(
                                                shape = RoundedCornerShape(4.dp),
                                                color = if (isSelected) ApexRed else ApexRedContainer
                                            ) {
                                                Text(
                                                    text = "UTAMA",
                                                    fontSize = 8.sp,
                                                    fontWeight = FontWeight.Bold,
                                                    color = if (isSelected) Color.White else ApexRedDark,
                                                    modifier = Modifier.padding(horizontal = 5.dp, vertical = 2.dp)
                                                )
                                            }
                                        }
                                    }
                                    Spacer(modifier = Modifier.height(2.dp))
                                    Text(
                                        text = r.desc,
                                        fontSize = 10.sp,
                                        color = textSecondary,
                                        lineHeight = 14.sp
                                    )
                                }

                                Spacer(modifier = Modifier.width(8.dp))

                                // Radio circle
                                Box(
                                    modifier = Modifier
                                        .size(20.dp)
                                        .clip(CircleShape)
                                        .background(if (isSelected) ApexRed else Color.Transparent)
                                        .border(1.5.dp, if (isSelected) ApexRed else borderCol, CircleShape),
                                    contentAlignment = Alignment.Center
                                ) {
                                    if (isSelected) {
                                        Icon(Icons.Default.Check, contentDescription = null, tint = Color.White, modifier = Modifier.size(13.dp))
                                    }
                                }
                            }
                        }
                    }

                    Spacer(modifier = Modifier.height(14.dp))

                    // 3. PERIOD FILTER CHIPS
                    if (selectedReportType != 0) {
                        Text(
                            text = "2. PERIODE TRANSAKSI",
                            fontSize = 10.sp,
                            fontWeight = FontWeight.Bold,
                            color = textTertiary,
                            letterSpacing = 1.sp
                        )

                        Spacer(modifier = Modifier.height(8.dp))

                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .horizontalScroll(rememberScrollState()),
                            horizontalArrangement = Arrangement.spacedBy(6.dp)
                        ) {
                            listOf("Bulan Ini", "Bulan Lalu", "7 Hari Terakhir", "Semua Waktu").forEach { p ->
                                val isSelected = selectedPreset == p
                                Surface(
                                    shape = RoundedCornerShape(20.dp),
                                    color = if (isSelected) ApexRed else cardBg,
                                    border = androidx.compose.foundation.BorderStroke(1.dp, if (isSelected) ApexRed else borderCol),
                                    modifier = Modifier.clickable { selectedPreset = p }
                                ) {
                                    Text(
                                        text = p,
                                        fontSize = 11.sp,
                                        fontWeight = if (isSelected) FontWeight.Bold else FontWeight.Medium,
                                        color = if (isSelected) Color.White else textPrimary,
                                        modifier = Modifier.padding(horizontal = 12.dp, vertical = 6.dp)
                                    )
                                }
                            }

                            val isCustomSelected = selectedPreset == "Kustom"
                            Surface(
                                shape = RoundedCornerShape(20.dp),
                                color = if (isCustomSelected) ApexRed else cardBg,
                                border = androidx.compose.foundation.BorderStroke(1.dp, if (isCustomSelected) ApexRed else borderCol),
                                modifier = Modifier.clickable { showRangePicker = true }
                            ) {
                                Row(
                                    modifier = Modifier.padding(horizontal = 12.dp, vertical = 6.dp),
                                    verticalAlignment = Alignment.CenterVertically
                                ) {
                                    Icon(Icons.Default.DateRange, contentDescription = null, modifier = Modifier.size(13.dp), tint = if (isCustomSelected) Color.White else textPrimary)
                                    Spacer(modifier = Modifier.width(4.dp))
                                    Text(
                                        text = if (isCustomSelected && customStart != null && customEnd != null)
                                            com.gudangku.admin.ui.components.formatIsoRange(customStart!!, customEnd!!)
                                        else "Pilih Tanggal",
                                        fontSize = 11.sp,
                                        fontWeight = if (isCustomSelected) FontWeight.Bold else FontWeight.Medium,
                                        color = if (isCustomSelected) Color.White else textPrimary
                                    )
                                }
                            }
                        }

                        if (showRangePicker) {
                            com.gudangku.admin.ui.components.DateRangePickerDialog(
                                initialStartIso = customStart,
                                initialEndIso = customEnd,
                                onDismiss = { showRangePicker = false },
                                onConfirm = { s, e ->
                                    customStart = s
                                    customEnd = e
                                    selectedPreset = "Kustom"
                                    showRangePicker = false
                                }
                            )
                        }

                        Spacer(modifier = Modifier.height(14.dp))
                    }

                    // 3. PREVIEW SHEET SUMMARY
                    Card(
                        modifier = Modifier.fillMaxWidth(),
                        shape = RoundedCornerShape(12.dp),
                        colors = CardDefaults.cardColors(containerColor = subCardBg),
                        border = androidx.compose.foundation.BorderStroke(1.dp, borderCol)
                    ) {
                        Column(modifier = Modifier.padding(12.dp)) {
                            Row(verticalAlignment = Alignment.CenterVertically) {
                                Box(
                                    modifier = Modifier
                                        .size(24.dp)
                                        .clip(RoundedCornerShape(4.dp))
                                        .background(Color(0xFF107C41)),
                                    contentAlignment = Alignment.Center
                                ) {
                                    Text("X", fontSize = 12.sp, fontWeight = FontWeight.Bold, color = Color.White)
                                }
                                Spacer(modifier = Modifier.width(8.dp))
                                val reportTag = when (selectedReportType) {
                                    4 -> "MASTERLIST_HPP_BOM"
                                    1 -> "REKAP_MUTASI_STOK"
                                    2 -> "KARTU_STOK_AUDIT"
                                    0 -> "MASTER_KATALOG_BARANG"
                                    3 -> "BUKU_KAS_ARUS_KAS"
                                    5 -> "RESTOCK_BARANG_MASUK"
                                    6 -> "STOCK_OPNAME"
                                    7 -> "KINERJA_OPERATOR"
                                    else -> "LAPORAN"
                                }
                                val periodStr = (if (selectedPreset == "Kustom" && customStart != null) "${customStart}_sd_${customEnd}" else selectedPreset).replace(" ", "_")
                                Text(
                                    text = "Preview File: [${reportTag}_${periodStr}.xlsx]",
                                    fontFamily = FontFamily.Monospace,
                                    fontSize = 11.sp,
                                    fontWeight = FontWeight.Bold,
                                    color = textPrimary
                                )
                            }
                            Spacer(modifier = Modifier.height(4.dp))
                            val descText = when (selectedReportType) {
                                4 -> "Rincian Analisis HPP BOM, Margin, Omset, & Piutang per Transaksi"
                                1 -> "Rekap Mutasi Stok: Stok Awal + Masuk - Keluar = Stok Akhir"
                                2 -> "Kartu Stok Audit Detail: Kronologi Masuk/Keluar & Saldo Berjalan"
                                0 -> "Master Katalog Produk: Atribut Lengkap, Rasio UOM Dus:Pcs, & Status Stok"
                                3 -> "Buku Kas & Arus Kas: Sheet per bulan, Debit/Kredit, & Saldo Berjalan"
                                5 -> "Restock Masuk: No. PO, Supplier, Jumlah Dus/Pcs, & Pembayaran"
                                6 -> "Stock Opname: Audit Fisik vs Sistem, Selisih, & Dampak Finansial (Rp)"
                                7 -> "Kinerja Operator Produksi: SPK, Target vs Selesai, & Status Task"
                                else -> "Format Standar Excel Polos Bersih"
                            }
                            Text(
                                text = descText,
                                fontSize = 10.5.sp,
                                color = textSecondary
                            )
                        }
                    }

                    Spacer(modifier = Modifier.height(16.dp))

                    // 4. DOWNLOAD CTA BUTTON
                    Button(
                        onClick = {
                            coroutineScope.launch {
                                isGenerating = true
                                isDownloaded = false
                                try {
                                    val file = viewModel.exportReport(
                                        context = context,
                                        reportType = selectedReportType,
                                        presetPeriod = selectedPreset,
                                        customStart = if (selectedPreset == "Kustom") customStart else null,
                                        customEnd = if (selectedPreset == "Kustom") customEnd else null
                                    )
                                    val uri = FileProvider.getUriForFile(context, "${context.packageName}.provider", file)
                                    val intent = Intent(Intent.ACTION_SEND).apply {
                                        type = "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet"
                                        putExtra(Intent.EXTRA_STREAM, uri)
                                        flags = Intent.FLAG_GRANT_READ_URI_PERMISSION
                                    }
                                    isDownloaded = true
                                    context.startActivity(Intent.createChooser(intent, "Bagikan Laporan Excel"))
                                } catch (t: Throwable) {
                                    t.printStackTrace()
                                    Toast.makeText(context, "Gagal mengekspor laporan: ${t.localizedMessage ?: "Terjadi kesalahan"}", Toast.LENGTH_LONG).show()
                                } finally {
                                    isGenerating = false
                                }
                            }
                        },
                        modifier = Modifier.fillMaxWidth(),
                        shape = RoundedCornerShape(12.dp),
                        colors = ButtonDefaults.buttonColors(
                            containerColor = if (isDownloaded) StitchTertiary else ApexRed
                        ),
                        contentPadding = PaddingValues(vertical = 12.dp)
                    ) {
                        if (isGenerating) {
                            CircularProgressIndicator(modifier = Modifier.size(18.dp), color = Color.White, strokeWidth = 2.dp)
                            Spacer(modifier = Modifier.width(8.dp))
                            Text("Menyusun Spreadsheet (.xlsx)...", fontWeight = FontWeight.Bold, fontSize = 13.sp)
                        } else if (isDownloaded) {
                            Icon(Icons.Default.Check, contentDescription = null, modifier = Modifier.size(18.dp))
                            Spacer(modifier = Modifier.width(8.dp))
                            Text("File Excel Berhasil Dibuat!", fontWeight = FontWeight.Bold, fontSize = 13.sp)
                        } else {
                            Icon(Icons.Default.Download, contentDescription = null, modifier = Modifier.size(18.dp))
                            Spacer(modifier = Modifier.width(8.dp))
                            Text("Download File Excel (.xlsx)", fontWeight = FontWeight.Bold, fontSize = 13.sp)
                        }
                    }
                }
            }
        }
    }
}

data class StitchReportItem(
    val id: Int,
    val title: String,
    val tag: String,
    val desc: String,
    val icon: ImageVector,
    val isRecommended: Boolean = false
)
