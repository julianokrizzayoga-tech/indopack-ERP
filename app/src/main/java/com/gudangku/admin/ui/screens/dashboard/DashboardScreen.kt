package com.gudangku.admin.ui.screens.dashboard

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.Image
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.*
import androidx.compose.ui.res.painterResource
import com.gudangku.admin.R
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowForwardIos
import androidx.compose.material.icons.automirrored.filled.TrendingUp
import androidx.compose.material.icons.filled.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.viewmodel.compose.viewModel
import androidx.navigation.NavController
import com.gudangku.admin.ui.navigation.Screen
import com.gudangku.admin.ui.theme.*
import com.gudangku.admin.utils.Formatters

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun DashboardScreen(
    navController: NavController,
    viewModel: DashboardViewModel = viewModel()
) {
    val metrics by viewModel.metrics.collectAsState()
    val recentLogs by viewModel.recentLogs.collectAsState()
    val isLoading by viewModel.isLoading.collectAsState()
    val tindakan by viewModel.tindakan.collectAsState()
    val runningTasks by viewModel.runningProductionTasks.collectAsState()

    var selectedTrendPeriod by remember { mutableStateOf("Mingguan") }

    LaunchedEffect(Unit) {
        viewModel.loadData()
    }

    val context = androidx.compose.ui.platform.LocalContext.current
    val app = context.applicationContext as com.gudangku.admin.GudangKuApp
    val allProducts by app.repository.getAllProductsFlow().collectAsState(initial = emptyList())
    val todayFormatted = remember {
        try {
            java.text.SimpleDateFormat("EEEE, dd MMMM yyyy", java.util.Locale("id", "ID")).format(java.util.Date())
        } catch (e: Exception) {
            Formatters.getCurrentDateStr()
        }
    }
    val totalStokPcs = remember(allProducts) { allProducts.sumOf { it.stockQty.toLong() } }
    val totalStokDus = remember(allProducts) { allProducts.sumOf { (it.stockQty / (it.uomDusToPcs.takeIf { u -> u > 0 } ?: 1000)).toLong() } }
    val criticalProducts = remember(allProducts) { allProducts.filter { it.stockQty <= 1000 } }

    val isDark = MaterialTheme.colorScheme.background.red < 0.5f
    val cardBg = if (isDark) CardDark else Color.White
    val subCardBg = if (isDark) CardDarkElevated else SurfaceContainerLow
    val borderCol = if (isDark) BorderDark else BorderLight
    val textPrimary = if (isDark) TextPrimary else TextPrimaryLight
    val textSecondary = if (isDark) TextSecondary else TextSecondaryLight
    val textTertiary = if (isDark) TextTertiary else TextTertiaryLight

    Scaffold(
        topBar = {
            Column(modifier = Modifier.fillMaxWidth()) {
                TopAppBar(
                    title = {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Image(
                                painter = painterResource(id = R.drawable.logo_ipl_header),
                                contentDescription = "Logo IndoPack Lestari",
                                modifier = Modifier
                                    .size(38.dp)
                                    .clip(RoundedCornerShape(10.dp))
                            )
                            Spacer(modifier = Modifier.width(12.dp))
                            Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
                                Text(
                                    text = "IndoPack Lestari",
                                    style = MaterialTheme.typography.titleMedium.copy(
                                        fontWeight = FontWeight.Bold,
                                        color = MaterialTheme.colorScheme.onBackground,
                                        letterSpacing = (-0.2).sp
                                    )
                                )
                                Text(
                                    text = "Executive Command Center",
                                    style = MaterialTheme.typography.bodySmall.copy(
                                        color = textSecondary,
                                        fontSize = 11.sp
                                    )
                                )
                            }
                        }
                    },
                    actions = {
                        IconButton(onClick = { navController.navigate(Screen.ActivityLog.route) }) {
                            Box(
                                modifier = Modifier
                                    .size(36.dp)
                                    .clip(CircleShape)
                                    .background(subCardBg),
                                contentAlignment = Alignment.Center
                            ) {
                                Icon(
                                    imageVector = Icons.Default.Notifications,
                                    contentDescription = "Notifikasi",
                                    tint = textSecondary,
                                    modifier = Modifier.size(18.dp)
                                )
                            }
                        }
                        IconButton(onClick = { navController.navigate(Screen.Settings.route) }) {
                            Box(
                                modifier = Modifier
                                    .size(36.dp)
                                    .clip(CircleShape)
                                    .background(ApexRed),
                                contentAlignment = Alignment.Center
                            ) {
                                Icon(
                                    imageVector = Icons.Default.Person,
                                    contentDescription = "Profil & Pengaturan",
                                    tint = Color.White,
                                    modifier = Modifier.size(18.dp)
                                )
                            }
                        }
                        Spacer(modifier = Modifier.width(4.dp))
                    },
                    colors = TopAppBarDefaults.topAppBarColors(
                        containerColor = cardBg
                    )
                )
                HorizontalDivider(thickness = 1.dp, color = borderCol)
            }
        },
        containerColor = MaterialTheme.colorScheme.background
    ) { padding ->
        if (isLoading && metrics == null) {
            Box(
                modifier = Modifier
                    .fillMaxSize()
                    .padding(padding),
                contentAlignment = Alignment.Center
            ) {
                CircularProgressIndicator(color = ApexRed)
            }
        } else {
            val m = metrics
            LazyColumn(
                modifier = Modifier
                    .fillMaxSize()
                    .padding(padding),
                contentPadding = PaddingValues(horizontal = 16.dp, vertical = 16.dp),
                verticalArrangement = Arrangement.spacedBy(16.dp)
            ) {
                // ==================== PERLU TINDAKAN ====================
                if (tindakan.isNotEmpty()) {
                    item {
                        Surface(
                            shape = RoundedCornerShape(14.dp),
                            color = if (isDark) CardDark else Color.White,
                            border = androidx.compose.foundation.BorderStroke(1.dp, AccentAmber),
                            modifier = Modifier.fillMaxWidth()
                        ) {
                            Column(
                                modifier = Modifier.padding(16.dp),
                                verticalArrangement = Arrangement.spacedBy(10.dp)
                            ) {
                                Row(verticalAlignment = Alignment.CenterVertically) {
                                    Box(
                                        modifier = Modifier
                                            .size(8.dp)
                                            .clip(CircleShape)
                                            .background(AccentAmber)
                                    )
                                    Spacer(modifier = Modifier.width(8.dp))
                                    Text(
                                        text = "PERLU TINDAKAN SEGERA",
                                        style = StitchType.bodySm.copy(
                                            fontSize = 11.sp,
                                            fontWeight = FontWeight.Bold,
                                            color = if (isDark) AccentAmber else AccentAmberDark,
                                            letterSpacing = 0.6.sp
                                        )
                                    )
                                }
                                tindakan.forEach { t ->
                                    Surface(
                                        shape = RoundedCornerShape(10.dp),
                                        color = if (isDark) CardDarkElevated else AccentAmberContainer.copy(alpha = 0.45f),
                                        modifier = Modifier
                                            .fillMaxWidth()
                                            .clickable { navController.navigate(t.rute) }
                                    ) {
                                        Row(
                                            modifier = Modifier
                                                .fillMaxWidth()
                                                .padding(horizontal = 12.dp, vertical = 10.dp),
                                            verticalAlignment = Alignment.CenterVertically
                                        ) {
                                            Box(
                                                modifier = Modifier
                                                    .size(32.dp)
                                                    .clip(RoundedCornerShape(8.dp))
                                                    .background(AccentAmber.copy(alpha = 0.2f)),
                                                contentAlignment = Alignment.Center
                                            ) {
                                                Text(
                                                    text = t.jumlah.toString(),
                                                    style = StitchType.bodySm.copy(
                                                        fontWeight = FontWeight.Bold,
                                                        color = if (isDark) TextPrimary else AccentAmberDark
                                                    )
                                                )
                                            }
                                            Spacer(modifier = Modifier.width(12.dp))
                                            Column(modifier = Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                                                Text(
                                                    text = t.judul,
                                                    style = StitchType.bodyMd.copy(
                                                        fontWeight = FontWeight.Bold,
                                                        color = textPrimary
                                                    )
                                                )
                                                Text(
                                                    text = t.keterangan,
                                                    style = StitchType.bodySm.copy(
                                                        fontSize = 11.sp,
                                                        color = textSecondary
                                                    )
                                                )
                                            }
                                            Icon(
                                                imageVector = Icons.AutoMirrored.Filled.ArrowForwardIos,
                                                contentDescription = null,
                                                tint = AccentAmber,
                                                modifier = Modifier.size(14.dp)
                                            )
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                // ==================== RUNNING TASK ALERT: PRODUKSI OPERATOR ====================
                if (runningTasks.isNotEmpty()) {
                    item {
                        Surface(
                            shape = RoundedCornerShape(14.dp),
                            color = cardBg,
                            border = androidx.compose.foundation.BorderStroke(1.dp, borderCol),
                            modifier = Modifier
                                .fillMaxWidth()
                                .clickable { navController.navigate(Screen.Production.route) }
                        ) {
                            Row(
                                modifier = Modifier.padding(horizontal = 16.dp, vertical = 12.dp),
                                verticalAlignment = Alignment.CenterVertically
                            ) {
                                Box(
                                    modifier = Modifier
                                        .size(38.dp)
                                        .clip(RoundedCornerShape(10.dp))
                                        .background(StitchTertiaryContainer),
                                    contentAlignment = Alignment.Center
                                ) {
                                    Icon(
                                        imageVector = Icons.Default.PrecisionManufacturing,
                                        contentDescription = null,
                                        tint = StitchTertiaryDark,
                                        modifier = Modifier.size(18.dp)
                                    )
                                }
                                Spacer(modifier = Modifier.width(12.dp))
                                Column(modifier = Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                                    Row(verticalAlignment = Alignment.CenterVertically) {
                                        Box(
                                            modifier = Modifier
                                                .size(7.dp)
                                                .clip(CircleShape)
                                                .background(StitchTertiary)
                                        )
                                        Spacer(modifier = Modifier.width(6.dp))
                                        Text(
                                            text = "${runningTasks.size} SPK Sedang Dikerjakan",
                                            fontSize = 13.sp,
                                            fontWeight = FontWeight.Bold,
                                            color = textPrimary
                                        )
                                    }
                                    Text(
                                        text = runningTasks.joinToString(" • ") { "${it.namaBarang} (${it.operator ?: "Op"})" },
                                        fontSize = 11.sp,
                                        color = textSecondary,
                                        maxLines = 1,
                                        overflow = TextOverflow.Ellipsis
                                    )
                                }
                                Icon(
                                    imageVector = Icons.Default.ChevronRight,
                                    contentDescription = "Lihat",
                                    tint = textTertiary,
                                    modifier = Modifier.size(20.dp)
                                )
                            }
                        }
                    }
                }

                // ==================== SMART ALERT: PERINGATAN STOK KRITIS ====================
                if (criticalProducts.isNotEmpty()) {
                    item {
                        Surface(
                            shape = RoundedCornerShape(14.dp),
                            color = if (isDark) ApexRedDark.copy(alpha = 0.25f) else ApexRedContainer.copy(alpha = 0.65f),
                            border = androidx.compose.foundation.BorderStroke(1.dp, ApexRed.copy(alpha = 0.45f)),
                            modifier = Modifier
                                .fillMaxWidth()
                                .clickable { navController.navigate(Screen.Stock.route) }
                        ) {
                            Row(
                                modifier = Modifier.padding(horizontal = 16.dp, vertical = 12.dp),
                                verticalAlignment = Alignment.CenterVertically
                            ) {
                                Box(
                                    modifier = Modifier
                                        .size(38.dp)
                                        .clip(RoundedCornerShape(10.dp))
                                        .background(ApexRed.copy(alpha = 0.15f)),
                                    contentAlignment = Alignment.Center
                                ) {
                                    Icon(
                                        imageVector = Icons.Default.WarningAmber,
                                        contentDescription = null,
                                        tint = if (isDark) ApexRedLight else ApexRedDark,
                                        modifier = Modifier.size(20.dp)
                                    )
                                }
                                Spacer(modifier = Modifier.width(12.dp))
                                Column(modifier = Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                                    Text(
                                        text = "Peringatan: ${criticalProducts.size} SKU Stok Kritis!",
                                        style = StitchType.bodyMd.copy(
                                            fontWeight = FontWeight.Bold,
                                            color = if (isDark) ApexRedLight else ApexRedDark
                                        )
                                    )
                                    Text(
                                        text = "Stok <= 1.000 pcs (${criticalProducts.take(2).joinToString { it.namaBarang }}${if (criticalProducts.size > 2) "..." else ""}). Segera restock.",
                                        style = StitchType.bodySm.copy(
                                            fontSize = 11.sp,
                                            color = textSecondary
                                        ),
                                        maxLines = 1,
                                        overflow = TextOverflow.Ellipsis
                                    )
                                }
                                Spacer(modifier = Modifier.width(8.dp))
                                Text(
                                    text = "Lihat →",
                                    fontSize = 11.sp,
                                    fontWeight = FontWeight.Bold,
                                    color = if (isDark) ApexRedLight else ApexRed
                                )
                            }
                        }
                    }
                }

                // ==================== 1. GREETING & WAREHOUSE HERO CARD ====================
                item {
                    Card(
                        modifier = Modifier.fillMaxWidth(),
                        shape = RoundedCornerShape(16.dp),
                        elevation = CardDefaults.cardElevation(defaultElevation = 0.dp),
                        colors = CardDefaults.cardColors(containerColor = cardBg),
                        border = androidx.compose.foundation.BorderStroke(1.dp, borderCol)
                    ) {
                        Column(
                            modifier = Modifier.padding(16.dp),
                            verticalArrangement = Arrangement.spacedBy(14.dp)
                        ) {
                            Row(
                                modifier = Modifier.fillMaxWidth(),
                                horizontalArrangement = Arrangement.SpaceBetween,
                                verticalAlignment = Alignment.Top
                            ) {
                                Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                                    Row(verticalAlignment = Alignment.CenterVertically) {
                                        Text(
                                            text = "Halo Admin Gudang",
                                            style = MaterialTheme.typography.titleMedium.copy(
                                                fontWeight = FontWeight.Bold,
                                                color = textPrimary
                                            )
                                        )
                                        Spacer(modifier = Modifier.width(6.dp))
                                        Icon(
                                            imageVector = Icons.Default.Verified,
                                            contentDescription = null,
                                            tint = ApexRed,
                                            modifier = Modifier.size(16.dp)
                                        )
                                    }
                                    Row(verticalAlignment = Alignment.CenterVertically) {
                                        Icon(
                                            imageVector = Icons.Default.CalendarToday,
                                            contentDescription = null,
                                            tint = textSecondary,
                                            modifier = Modifier.size(13.dp)
                                        )
                                        Spacer(modifier = Modifier.width(6.dp))
                                        Text(
                                            text = "$todayFormatted • Operasional Aktif",
                                            fontSize = 11.sp,
                                            color = textSecondary
                                        )
                                    }
                                }
                            }

                            // Ikhtisar Stok Gudang Riil & Pemindai Barcode Cepat (Fungsional)
                            Surface(
                                shape = RoundedCornerShape(12.dp),
                                color = subCardBg,
                                border = androidx.compose.foundation.BorderStroke(1.dp, borderCol),
                                modifier = Modifier.fillMaxWidth()
                            ) {
                                Row(
                                    modifier = Modifier.padding(14.dp),
                                    verticalAlignment = Alignment.CenterVertically,
                                    horizontalArrangement = Arrangement.SpaceBetween
                                ) {
                                    Column(
                                        modifier = Modifier.weight(1f),
                                        verticalArrangement = Arrangement.spacedBy(4.dp)
                                    ) {
                                        Text(
                                            text = "IKHTISAR STOK GUDANG AKTIF",
                                            fontSize = 10.sp,
                                            fontWeight = FontWeight.Bold,
                                            color = ApexRed,
                                            letterSpacing = 0.6.sp
                                        )
                                        Text(
                                            text = "${Formatters.formatNumber(totalStokPcs.toInt())} Pcs (${Formatters.formatNumber(totalStokDus.toInt())} Dus)",
                                            fontFamily = JetBrainsMono,
                                            fontSize = 15.sp,
                                            fontWeight = FontWeight.Bold,
                                            color = textPrimary
                                        )
                                        Text(
                                            text = "${allProducts.size} Jenis Produk • Valuasi: ${Formatters.formatRupiah(m?.nilaiStokGudang ?: 0.0)}",
                                            fontSize = 11.sp,
                                            color = textSecondary
                                        )
                                    }

                                    Spacer(modifier = Modifier.width(12.dp))

                                    Surface(
                                        shape = CircleShape,
                                        color = Color.White,
                                        shadowElevation = 0.dp,
                                        border = androidx.compose.foundation.BorderStroke(1.dp, borderCol),
                                        modifier = Modifier
                                            .size(46.dp)
                                            .clip(CircleShape)
                                            .clickable {
                                                android.widget.Toast.makeText(
                                                    context,
                                                    "PT IndoPack Lestari • Trusted Packaging & Cup Partner",
                                                    android.widget.Toast.LENGTH_SHORT
                                                ).show()
                                            }
                                    ) {
                                        Image(
                                            painter = painterResource(id = R.drawable.logo_ipl_icon),
                                            contentDescription = "Logo IndoPack Lestari",
                                            modifier = Modifier
                                                .fillMaxSize()
                                                .padding(3.dp)
                                                .clip(CircleShape)
                                        )
                                    }
                                }
                            }
                        }
                    }
                }

                // ==================== 2. AKSI CEPAT OPERASIONAL ====================
                item {
                    Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                        Text(
                            text = "AKSI CEPAT OPERASIONAL",
                            fontSize = 11.sp,
                            fontWeight = FontWeight.Bold,
                            color = textSecondary,
                            letterSpacing = 0.6.sp
                        )

                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .horizontalScroll(rememberScrollState()),
                            horizontalArrangement = Arrangement.spacedBy(10.dp)
                        ) {
                            // 1. Buat Invoice (Primary Brand Red)
                            Card(
                                modifier = Modifier
                                    .width(84.dp)
                                    .height(82.dp)
                                    .clickable { navController.navigate(Screen.CreateInvoice.createRoute()) },
                                shape = RoundedCornerShape(14.dp),
                                elevation = CardDefaults.cardElevation(defaultElevation = 0.dp),
                                colors = CardDefaults.cardColors(containerColor = ApexRed)
                            ) {
                                Column(
                                    modifier = Modifier
                                        .fillMaxSize()
                                        .padding(8.dp),
                                    horizontalAlignment = Alignment.CenterHorizontally,
                                    verticalArrangement = Arrangement.Center
                                ) {
                                    Box(
                                        modifier = Modifier
                                            .size(32.dp)
                                            .clip(RoundedCornerShape(9.dp))
                                            .background(Color.White.copy(alpha = 0.2f)),
                                        contentAlignment = Alignment.Center
                                    ) {
                                        Icon(Icons.Default.NoteAdd, contentDescription = null, tint = Color.White, modifier = Modifier.size(18.dp))
                                    }
                                    Spacer(modifier = Modifier.height(6.dp))
                                    Text("Buat Invoice", fontSize = 10.sp, fontWeight = FontWeight.Bold, color = Color.White, textAlign = TextAlign.Center, maxLines = 1)
                                }
                            }

                            // 2. Masterlist BOM & Analisis HPP
                            Card(
                                modifier = Modifier
                                    .width(84.dp)
                                    .height(82.dp)
                                    .clickable { navController.navigate(Screen.MasterListBom.route) },
                                shape = RoundedCornerShape(14.dp),
                                elevation = CardDefaults.cardElevation(defaultElevation = 0.dp),
                                colors = CardDefaults.cardColors(containerColor = cardBg),
                                border = androidx.compose.foundation.BorderStroke(1.dp, borderCol)
                            ) {
                                Column(
                                    modifier = Modifier
                                        .fillMaxSize()
                                        .padding(8.dp),
                                    horizontalAlignment = Alignment.CenterHorizontally,
                                    verticalArrangement = Arrangement.Center
                                ) {
                                    Box(
                                        modifier = Modifier
                                            .size(32.dp)
                                            .clip(RoundedCornerShape(9.dp))
                                            .background(StitchTertiaryContainer),
                                        contentAlignment = Alignment.Center
                                    ) {
                                        Icon(Icons.Default.TableView, contentDescription = null, tint = StitchTertiaryDark, modifier = Modifier.size(18.dp))
                                    }
                                    Spacer(modifier = Modifier.height(6.dp))
                                    Text("Masterlist", fontSize = 10.sp, fontWeight = FontWeight.SemiBold, color = textPrimary, textAlign = TextAlign.Center, maxLines = 1)
                                }
                            }

                            // 3. Utang & Piutang
                            Card(
                                modifier = Modifier
                                    .width(84.dp)
                                    .height(82.dp)
                                    .clickable { navController.navigate(Screen.HutangPiutang.route) },
                                shape = RoundedCornerShape(14.dp),
                                elevation = CardDefaults.cardElevation(defaultElevation = 0.dp),
                                colors = CardDefaults.cardColors(containerColor = cardBg),
                                border = androidx.compose.foundation.BorderStroke(1.dp, borderCol)
                            ) {
                                Column(
                                    modifier = Modifier
                                        .fillMaxSize()
                                        .padding(8.dp),
                                    horizontalAlignment = Alignment.CenterHorizontally,
                                    verticalArrangement = Arrangement.Center
                                ) {
                                    Box(
                                        modifier = Modifier
                                            .size(32.dp)
                                            .clip(RoundedCornerShape(9.dp))
                                            .background(AccentAmberContainer),
                                        contentAlignment = Alignment.Center
                                    ) {
                                        Icon(Icons.Default.ReceiptLong, contentDescription = null, tint = AccentAmberDark, modifier = Modifier.size(18.dp))
                                    }
                                    Spacer(modifier = Modifier.height(6.dp))
                                    Text("Utang Piutang", fontSize = 10.sp, fontWeight = FontWeight.SemiBold, color = textPrimary, textAlign = TextAlign.Center, maxLines = 1)
                                }
                            }

                            // 4. Daftar Customer
                            Card(
                                modifier = Modifier
                                    .width(84.dp)
                                    .height(82.dp)
                                    .clickable { navController.navigate(Screen.CustomerList.route) },
                                shape = RoundedCornerShape(14.dp),
                                elevation = CardDefaults.cardElevation(defaultElevation = 0.dp),
                                colors = CardDefaults.cardColors(containerColor = cardBg),
                                border = androidx.compose.foundation.BorderStroke(1.dp, borderCol)
                            ) {
                                Column(
                                    modifier = Modifier
                                        .fillMaxSize()
                                        .padding(8.dp),
                                    horizontalAlignment = Alignment.CenterHorizontally,
                                    verticalArrangement = Arrangement.Center
                                ) {
                                    Box(
                                        modifier = Modifier
                                            .size(32.dp)
                                            .clip(RoundedCornerShape(9.dp))
                                            .background(AccentInfoContainer),
                                        contentAlignment = Alignment.Center
                                    ) {
                                        Icon(Icons.Default.People, contentDescription = null, tint = AccentInfoDark, modifier = Modifier.size(18.dp))
                                    }
                                    Spacer(modifier = Modifier.height(6.dp))
                                    Text("Customer", fontSize = 10.sp, fontWeight = FontWeight.SemiBold, color = textPrimary, textAlign = TextAlign.Center, maxLines = 1)
                                }
                            }

                            // 5. Restock Masuk
                            Card(
                                modifier = Modifier
                                    .width(84.dp)
                                    .height(82.dp)
                                    .clickable { navController.navigate(Screen.Restock.route) },
                                shape = RoundedCornerShape(14.dp),
                                elevation = CardDefaults.cardElevation(defaultElevation = 0.dp),
                                colors = CardDefaults.cardColors(containerColor = cardBg),
                                border = androidx.compose.foundation.BorderStroke(1.dp, borderCol)
                            ) {
                                Column(
                                    modifier = Modifier
                                        .fillMaxSize()
                                        .padding(8.dp),
                                    horizontalAlignment = Alignment.CenterHorizontally,
                                    verticalArrangement = Arrangement.Center
                                ) {
                                    Box(
                                        modifier = Modifier
                                            .size(32.dp)
                                            .clip(RoundedCornerShape(9.dp))
                                            .background(StitchTertiaryContainer),
                                        contentAlignment = Alignment.Center
                                    ) {
                                        Icon(Icons.Default.Unarchive, contentDescription = null, tint = StitchTertiaryDark, modifier = Modifier.size(18.dp))
                                    }
                                    Spacer(modifier = Modifier.height(6.dp))
                                    Text("Restock", fontSize = 10.sp, fontWeight = FontWeight.SemiBold, color = textPrimary, textAlign = TextAlign.Center, maxLines = 1)
                                }
                            }

                            // 6. Surat Jalan
                            Card(
                                modifier = Modifier
                                    .width(84.dp)
                                    .height(82.dp)
                                    .clickable { navController.navigate(Screen.SuratJalan.route) },
                                shape = RoundedCornerShape(14.dp),
                                elevation = CardDefaults.cardElevation(defaultElevation = 0.dp),
                                colors = CardDefaults.cardColors(containerColor = cardBg),
                                border = androidx.compose.foundation.BorderStroke(1.dp, borderCol)
                            ) {
                                Column(
                                    modifier = Modifier
                                        .fillMaxSize()
                                        .padding(8.dp),
                                    horizontalAlignment = Alignment.CenterHorizontally,
                                    verticalArrangement = Arrangement.Center
                                ) {
                                    Box(
                                        modifier = Modifier
                                            .size(32.dp)
                                            .clip(RoundedCornerShape(9.dp))
                                            .background(subCardBg),
                                        contentAlignment = Alignment.Center
                                    ) {
                                        Icon(Icons.Default.LocalShipping, contentDescription = null, tint = ApexRed, modifier = Modifier.size(18.dp))
                                    }
                                    Spacer(modifier = Modifier.height(6.dp))
                                    Text("Surat Jalan", fontSize = 10.sp, fontWeight = FontWeight.SemiBold, color = textPrimary, textAlign = TextAlign.Center, maxLines = 1)
                                }
                            }

                            // 7. Cashflow
                            Card(
                                modifier = Modifier
                                    .width(84.dp)
                                    .height(82.dp)
                                    .clickable { navController.navigate(Screen.Cashflow.route) },
                                shape = RoundedCornerShape(14.dp),
                                elevation = CardDefaults.cardElevation(defaultElevation = 0.dp),
                                colors = CardDefaults.cardColors(containerColor = cardBg),
                                border = androidx.compose.foundation.BorderStroke(1.dp, borderCol)
                            ) {
                                Column(
                                    modifier = Modifier
                                        .fillMaxSize()
                                        .padding(8.dp),
                                    horizontalAlignment = Alignment.CenterHorizontally,
                                    verticalArrangement = Arrangement.Center
                                ) {
                                    Box(
                                        modifier = Modifier
                                            .size(32.dp)
                                            .clip(RoundedCornerShape(9.dp))
                                            .background(ApexRedContainer),
                                        contentAlignment = Alignment.Center
                                    ) {
                                        Icon(Icons.Default.Payments, contentDescription = null, tint = ApexRedDark, modifier = Modifier.size(18.dp))
                                    }
                                    Spacer(modifier = Modifier.height(6.dp))
                                    Text("Cashflow", fontSize = 10.sp, fontWeight = FontWeight.SemiBold, color = textPrimary, textAlign = TextAlign.Center, maxLines = 1)
                                }
                            }
                        }
                    }
                }

                // ==================== 3. TOTAL OMSET BULAN INI & PROGRESS PENAGIHAN ====================
                item {
                    Card(
                        modifier = Modifier.fillMaxWidth(),
                        shape = RoundedCornerShape(16.dp),
                        elevation = CardDefaults.cardElevation(defaultElevation = 0.dp),
                        colors = CardDefaults.cardColors(containerColor = cardBg),
                        border = androidx.compose.foundation.BorderStroke(1.dp, borderCol)
                    ) {
                        Column(
                            modifier = Modifier.padding(16.dp),
                            verticalArrangement = Arrangement.spacedBy(14.dp)
                        ) {
                            Row(
                                modifier = Modifier.fillMaxWidth(),
                                horizontalArrangement = Arrangement.SpaceBetween,
                                verticalAlignment = Alignment.Top
                            ) {
                                Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                                    Text(
                                        text = "TOTAL OMSET BULAN INI",
                                        fontSize = 11.sp,
                                        fontWeight = FontWeight.Bold,
                                        color = textSecondary,
                                        letterSpacing = 0.6.sp
                                    )
                                    Text(
                                        text = Formatters.formatRupiah(m?.totalOmset ?: 0.0),
                                        fontFamily = JetBrainsMono,
                                        fontSize = 24.sp,
                                        fontWeight = FontWeight.Bold,
                                        color = textPrimary
                                    )
                                }
                                Surface(
                                    shape = RoundedCornerShape(20.dp),
                                    color = StitchTertiaryContainer
                                ) {
                                    Row(
                                        modifier = Modifier.padding(horizontal = 10.dp, vertical = 5.dp),
                                        verticalAlignment = Alignment.CenterVertically
                                    ) {
                                        Icon(
                                            imageVector = Icons.AutoMirrored.Filled.TrendingUp,
                                            contentDescription = null,
                                            tint = StitchTertiaryDark,
                                            modifier = Modifier.size(14.dp)
                                        )
                                        Spacer(modifier = Modifier.width(4.dp))
                                        Text(
                                            text = "+12.4%",
                                            fontSize = 11.sp,
                                            fontWeight = FontWeight.Bold,
                                            color = StitchTertiaryDark
                                        )
                                    }
                                }
                            }

                            // Progress Bar Tracker
                            val lunasRatio = if ((m?.totalOmset ?: 0.0) > 0) {
                                ((m?.omsetLunas ?: 0.0) / (m?.totalOmset ?: 1.0)).toFloat().coerceIn(0f, 1f)
                            } else 0f
                            val lunasPercentage = (lunasRatio * 100).toInt()

                            Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                                Row(
                                    modifier = Modifier.fillMaxWidth(),
                                    horizontalArrangement = Arrangement.SpaceBetween,
                                    verticalAlignment = Alignment.CenterVertically
                                ) {
                                    Text(
                                        "Status Penagihan Invoice",
                                        fontSize = 11.sp,
                                        color = textSecondary
                                    )
                                    Text(
                                        text = "$lunasPercentage% Terkumpul",
                                        fontSize = 11.sp,
                                        fontWeight = FontWeight.Bold,
                                        color = textPrimary
                                    )
                                }

                                Row(
                                    modifier = Modifier
                                        .fillMaxWidth()
                                        .height(10.dp)
                                        .clip(CircleShape)
                                        .background(if (isDark) CardDarkElevated else SurfaceContainer)
                                ) {
                                    Box(
                                        modifier = Modifier
                                            .fillMaxHeight()
                                            .weight(lunasRatio.coerceAtLeast(0.05f))
                                            .background(StitchTertiary)
                                    )
                                    Box(
                                        modifier = Modifier
                                            .fillMaxHeight()
                                            .weight((1f - lunasRatio).coerceAtLeast(0.05f))
                                            .background(AccentAmber)
                                    )
                                }

                                Row(
                                    modifier = Modifier.fillMaxWidth(),
                                    horizontalArrangement = Arrangement.spacedBy(10.dp)
                                ) {
                                    Surface(
                                        shape = RoundedCornerShape(10.dp),
                                        color = subCardBg,
                                        border = androidx.compose.foundation.BorderStroke(1.dp, borderCol),
                                        modifier = Modifier.weight(1f)
                                    ) {
                                        Row(
                                            modifier = Modifier.padding(10.dp),
                                            verticalAlignment = Alignment.CenterVertically
                                        ) {
                                            Box(modifier = Modifier.size(8.dp).clip(CircleShape).background(StitchTertiary))
                                            Spacer(modifier = Modifier.width(8.dp))
                                            Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
                                                Text("Lunas ($lunasPercentage%)", fontSize = 10.sp, color = textSecondary)
                                                Text(Formatters.formatRupiah(m?.omsetLunas ?: 0.0), fontFamily = JetBrainsMono, fontSize = 12.sp, fontWeight = FontWeight.Bold, color = textPrimary)
                                            }
                                        }
                                    }

                                    Surface(
                                        shape = RoundedCornerShape(10.dp),
                                        color = subCardBg,
                                        border = androidx.compose.foundation.BorderStroke(1.dp, borderCol),
                                        modifier = Modifier.weight(1f)
                                    ) {
                                        Row(
                                            modifier = Modifier.padding(10.dp),
                                            verticalAlignment = Alignment.CenterVertically
                                        ) {
                                            Box(modifier = Modifier.size(8.dp).clip(CircleShape).background(AccentAmber))
                                            Spacer(modifier = Modifier.width(8.dp))
                                            Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
                                                Text("Tempo / Sisa (${100 - lunasPercentage}%)", fontSize = 10.sp, color = textSecondary)
                                                Text(Formatters.formatRupiah(m?.omsetBelumLunas ?: 0.0), fontFamily = JetBrainsMono, fontSize = 12.sp, fontWeight = FontWeight.Bold, color = textPrimary)
                                            }
                                        }
                                    }
                                }

                                HorizontalDivider(
                                    color = borderCol,
                                    thickness = 1.dp
                                )

                                // ==================== REKAP FISIK LEMBAR INVOICE ====================
                                Row(
                                    modifier = Modifier.fillMaxWidth(),
                                    horizontalArrangement = Arrangement.SpaceBetween,
                                    verticalAlignment = Alignment.CenterVertically
                                ) {
                                    Text(
                                        text = "REKAPITULASI FAKTUR & INVOICE",
                                        fontSize = 10.sp,
                                        fontWeight = FontWeight.Bold,
                                        color = textSecondary,
                                        letterSpacing = 0.6.sp
                                    )
                                    Surface(
                                        shape = RoundedCornerShape(6.dp),
                                        color = subCardBg,
                                        border = androidx.compose.foundation.BorderStroke(1.dp, borderCol)
                                    ) {
                                        Text(
                                            text = "Total ${m?.totalInvoices ?: 0} Faktur",
                                            fontSize = 10.sp,
                                            fontWeight = FontWeight.Bold,
                                            color = textPrimary,
                                            modifier = Modifier.padding(horizontal = 8.dp, vertical = 3.dp)
                                        )
                                    }
                                }

                                Row(
                                    modifier = Modifier.fillMaxWidth(),
                                    horizontalArrangement = Arrangement.spacedBy(10.dp)
                                ) {
                                    // 1. Belum Lunas (Perlu Ditagih)
                                    Surface(
                                        shape = RoundedCornerShape(10.dp),
                                        color = if (isDark) CardDarkElevated else AccentAmberContainer.copy(alpha = 0.55f),
                                        border = androidx.compose.foundation.BorderStroke(1.dp, AccentAmber.copy(alpha = 0.35f)),
                                        modifier = Modifier
                                            .weight(1f)
                                            .clickable { navController.navigate(Screen.Invoices.route) }
                                    ) {
                                        Row(
                                            modifier = Modifier.padding(10.dp),
                                            verticalAlignment = Alignment.CenterVertically
                                        ) {
                                            Box(
                                                modifier = Modifier
                                                    .size(30.dp)
                                                    .clip(RoundedCornerShape(8.dp))
                                                    .background(AccentAmber.copy(alpha = 0.18f)),
                                                contentAlignment = Alignment.Center
                                            ) {
                                                Icon(
                                                    imageVector = Icons.Default.PendingActions,
                                                    contentDescription = null,
                                                    tint = if (isDark) AccentAmber else AccentAmberDark,
                                                    modifier = Modifier.size(16.dp)
                                                )
                                            }
                                            Spacer(modifier = Modifier.width(8.dp))
                                            Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
                                                Text(
                                                    text = "Belum Lunas",
                                                    fontSize = 10.sp,
                                                    fontWeight = FontWeight.Medium,
                                                    color = if (isDark) TextSecondary else AccentAmberDark
                                                )
                                                Text(
                                                    text = "${m?.totalInvoicesBelumLunas ?: 0} Faktur",
                                                    fontSize = 13.sp,
                                                    fontWeight = FontWeight.Bold,
                                                    color = if (isDark) AccentAmber else AccentAmberDark
                                                )
                                            }
                                        }
                                    }

                                    // 2. Sudah Lunas
                                    Surface(
                                        shape = RoundedCornerShape(10.dp),
                                        color = if (isDark) CardDarkElevated else StitchTertiaryContainer.copy(alpha = 0.55f),
                                        border = androidx.compose.foundation.BorderStroke(1.dp, StitchTertiary.copy(alpha = 0.35f)),
                                        modifier = Modifier
                                            .weight(1f)
                                            .clickable { navController.navigate(Screen.Invoices.route) }
                                    ) {
                                        Row(
                                            modifier = Modifier.padding(10.dp),
                                            verticalAlignment = Alignment.CenterVertically
                                        ) {
                                            Box(
                                                modifier = Modifier
                                                    .size(30.dp)
                                                    .clip(RoundedCornerShape(8.dp))
                                                    .background(StitchTertiary.copy(alpha = 0.18f)),
                                                contentAlignment = Alignment.Center
                                            ) {
                                                Icon(
                                                    imageVector = Icons.Default.CheckCircle,
                                                    contentDescription = null,
                                                    tint = if (isDark) StitchTertiaryLight else StitchTertiaryDark,
                                                    modifier = Modifier.size(16.dp)
                                                )
                                            }
                                            Spacer(modifier = Modifier.width(8.dp))
                                            Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
                                                Text(
                                                    text = "Sudah Lunas",
                                                    fontSize = 10.sp,
                                                    fontWeight = FontWeight.Medium,
                                                    color = if (isDark) TextSecondary else StitchTertiaryDark
                                                )
                                                Text(
                                                    text = "${m?.totalInvoicesLunas ?: 0} Faktur",
                                                    fontSize = 13.sp,
                                                    fontWeight = FontWeight.Bold,
                                                    color = if (isDark) StitchTertiaryLight else StitchTertiaryDark
                                                )
                                            }
                                        }
                                    }
                                }

                                // Keterangan Rincian Sumber Faktur (Cup vs Utang Piutang)
                                Row(
                                    modifier = Modifier.fillMaxWidth(),
                                    horizontalArrangement = Arrangement.SpaceBetween,
                                    verticalAlignment = Alignment.CenterVertically
                                ) {
                                    Text(
                                        text = "Rincian: ${m?.cupInvoicesCount ?: 0} Cup • ${m?.hpInvoicesCount ?: 0} Utang Piutang",
                                        fontSize = 10.sp,
                                        color = textSecondary
                                    )
                                    Text(
                                        text = "Lihat Invoices →",
                                        fontSize = 11.sp,
                                        fontWeight = FontWeight.Bold,
                                        color = ApexRed,
                                        modifier = Modifier.clickable { navController.navigate(Screen.Invoices.route) }
                                    )
                                }
                            }
                        }
                    }
                }

                // ==================== 4. 8 METRIK KEUANGAN UTAMA ====================
                item {
                    val currentRole = com.gudangku.admin.auth.FirebaseAuthManager.getCurrentRole(context)

                    if (currentRole == com.gudangku.admin.auth.UserRole.OPERATOR) {
                        Surface(
                            shape = RoundedCornerShape(14.dp),
                            color = cardBg,
                            border = androidx.compose.foundation.BorderStroke(1.dp, borderCol),
                            modifier = Modifier.fillMaxWidth()
                        ) {
                            Row(
                                modifier = Modifier.padding(16.dp),
                                verticalAlignment = Alignment.CenterVertically
                            ) {
                                Icon(
                                    imageVector = Icons.Default.Lock,
                                    contentDescription = null,
                                    tint = ApexRed,
                                    modifier = Modifier.size(24.dp)
                                )
                                Spacer(modifier = Modifier.width(12.dp))
                                Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
                                    Text(
                                        text = "Akses Terbatas: Operator",
                                        fontWeight = FontWeight.Bold,
                                        fontSize = 13.sp,
                                        color = textPrimary
                                    )
                                    Text(
                                        text = "Informasi omset & kas dikunci. Silakan gunakan menu Stok, Produksi/SPK, dan Invoices.",
                                        fontSize = 11.sp,
                                        color = textSecondary
                                    )
                                }
                            }
                        }
                    } else {
                        Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                            Row(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .padding(vertical = 2.dp),
                                horizontalArrangement = Arrangement.SpaceBetween,
                                verticalAlignment = Alignment.CenterVertically
                            ) {
                                Text(
                                    text = "METRIK KEUANGAN & KAS",
                                    fontSize = 11.sp,
                                    fontWeight = FontWeight.Bold,
                                    color = textSecondary,
                                    letterSpacing = 0.6.sp,
                                    modifier = Modifier.weight(1f)
                                )
                                Surface(
                                    shape = RoundedCornerShape(20.dp),
                                    color = ApexRedContainer,
                                    modifier = Modifier.clickable { navController.navigate(Screen.Cashflow.route) }
                                ) {
                                    Row(
                                        modifier = Modifier.padding(horizontal = 10.dp, vertical = 5.dp),
                                        verticalAlignment = Alignment.CenterVertically
                                    ) {
                                        Text(
                                            text = "Buka Cashflow",
                                            fontSize = 11.sp,
                                            fontWeight = FontWeight.Bold,
                                            color = ApexRedDark
                                        )
                                        Spacer(modifier = Modifier.width(4.dp))
                                        Icon(
                                            imageVector = Icons.Default.ArrowForward,
                                            contentDescription = null,
                                            tint = ApexRedDark,
                                            modifier = Modifier.size(13.dp)
                                        )
                                    }
                                }
                            }

                            // Metrik 1 & 2: Total Uang Masuk (Invoice) vs Total DP Real Masuk
                            Row(
                                modifier = Modifier.fillMaxWidth(),
                                horizontalArrangement = Arrangement.spacedBy(10.dp)
                            ) {
                                // 1. Total Uang Masuk (Invoice) - Di Atas Kertas
                                Card(
                                    modifier = Modifier
                                        .weight(1f)
                                        .clickable { navController.navigate(Screen.Invoices.route) },
                                    shape = RoundedCornerShape(14.dp),
                                    elevation = CardDefaults.cardElevation(defaultElevation = 0.dp),
                                    colors = CardDefaults.cardColors(containerColor = cardBg),
                                    border = androidx.compose.foundation.BorderStroke(1.dp, borderCol)
                                ) {
                                    Column(
                                        modifier = Modifier.padding(12.dp),
                                        verticalArrangement = Arrangement.spacedBy(4.dp)
                                    ) {
                                        Row(
                                            modifier = Modifier.fillMaxWidth(),
                                            horizontalArrangement = Arrangement.SpaceBetween,
                                            verticalAlignment = Alignment.CenterVertically
                                        ) {
                                            Box(
                                                modifier = Modifier
                                                    .size(30.dp)
                                                    .clip(RoundedCornerShape(8.dp))
                                                    .background(AccentInfoContainer),
                                                contentAlignment = Alignment.Center
                                            ) {
                                                Icon(Icons.Default.ReceiptLong, contentDescription = null, tint = AccentInfoDark, modifier = Modifier.size(16.dp))
                                            }
                                            Surface(
                                                shape = RoundedCornerShape(6.dp),
                                                color = AccentInfoContainer
                                            ) {
                                                Text("DI ATAS KERTAS", fontSize = 8.sp, fontWeight = FontWeight.Bold, color = AccentInfoDark, modifier = Modifier.padding(horizontal = 6.dp, vertical = 2.dp))
                                            }
                                        }
                                        Spacer(modifier = Modifier.height(4.dp))
                                        Text("1. Total Uang Masuk (Invoice)", fontSize = 10.sp, fontWeight = FontWeight.SemiBold, color = textSecondary, maxLines = 1, overflow = TextOverflow.Ellipsis)
                                        Text(
                                            Formatters.formatRupiah(m?.totalUangMasukInvoice ?: 0.0),
                                            fontFamily = JetBrainsMono,
                                            fontSize = 14.sp,
                                            fontWeight = FontWeight.Bold,
                                            color = textPrimary
                                        )
                                        Text("Nilai invoice dibuat", fontSize = 9.sp, color = textTertiary)
                                    }
                                }

                                // 2. Total DP Real Masuk - Beneran Masuk
                                Card(
                                    modifier = Modifier
                                        .weight(1f)
                                        .clickable { navController.navigate(Screen.Cashflow.route) },
                                    shape = RoundedCornerShape(14.dp),
                                    elevation = CardDefaults.cardElevation(defaultElevation = 0.dp),
                                    colors = CardDefaults.cardColors(containerColor = cardBg),
                                    border = androidx.compose.foundation.BorderStroke(1.dp, borderCol)
                                ) {
                                    Column(
                                        modifier = Modifier.padding(12.dp),
                                        verticalArrangement = Arrangement.spacedBy(4.dp)
                                    ) {
                                        Row(
                                            modifier = Modifier.fillMaxWidth(),
                                            horizontalArrangement = Arrangement.SpaceBetween,
                                            verticalAlignment = Alignment.CenterVertically
                                        ) {
                                            Box(
                                                modifier = Modifier
                                                    .size(30.dp)
                                                    .clip(RoundedCornerShape(8.dp))
                                                    .background(StitchTertiaryContainer),
                                                contentAlignment = Alignment.Center
                                            ) {
                                                Icon(Icons.Default.Payments, contentDescription = null, tint = StitchTertiaryDark, modifier = Modifier.size(16.dp))
                                            }
                                            Surface(
                                                shape = RoundedCornerShape(6.dp),
                                                color = StitchTertiaryContainer
                                            ) {
                                                Text("KAS RIIL", fontSize = 8.sp, fontWeight = FontWeight.Bold, color = StitchTertiaryDark, modifier = Modifier.padding(horizontal = 6.dp, vertical = 2.dp))
                                            }
                                        }
                                        Spacer(modifier = Modifier.height(4.dp))
                                        Text("2. Total DP Real Masuk", fontSize = 10.sp, fontWeight = FontWeight.SemiBold, color = textSecondary, maxLines = 1, overflow = TextOverflow.Ellipsis)
                                        Text(
                                            Formatters.formatRupiah(m?.totalDPRealMasuk ?: 0.0),
                                            fontFamily = JetBrainsMono,
                                            fontSize = 14.sp,
                                            fontWeight = FontWeight.Bold,
                                            color = if (isDark) StitchTertiaryLight else StitchTertiaryDark
                                        )
                                        Text("Kas DP & pelunasan riil", fontSize = 9.sp, color = textTertiary)
                                    }
                                }
                            }

                            // Metrik 3 & 4: Total Uang Keluar vs LABA (DP - Keluar)
                            Row(
                                modifier = Modifier.fillMaxWidth(),
                                horizontalArrangement = Arrangement.spacedBy(10.dp)
                            ) {
                                // 3. Total Uang Keluar
                                Card(
                                    modifier = Modifier
                                        .weight(1f)
                                        .clickable { navController.navigate(Screen.Cashflow.route) },
                                    shape = RoundedCornerShape(14.dp),
                                    elevation = CardDefaults.cardElevation(defaultElevation = 0.dp),
                                    colors = CardDefaults.cardColors(containerColor = cardBg),
                                    border = androidx.compose.foundation.BorderStroke(1.dp, borderCol)
                                ) {
                                    Column(
                                        modifier = Modifier.padding(12.dp),
                                        verticalArrangement = Arrangement.spacedBy(4.dp)
                                    ) {
                                        Row(
                                            modifier = Modifier.fillMaxWidth(),
                                            horizontalArrangement = Arrangement.SpaceBetween,
                                            verticalAlignment = Alignment.CenterVertically
                                        ) {
                                            Box(
                                                modifier = Modifier
                                                    .size(30.dp)
                                                    .clip(RoundedCornerShape(8.dp))
                                                    .background(ApexRedContainer),
                                                contentAlignment = Alignment.Center
                                            ) {
                                                Icon(Icons.Default.ArrowOutward, contentDescription = null, tint = ApexRedDark, modifier = Modifier.size(16.dp))
                                            }
                                            Surface(
                                                shape = RoundedCornerShape(6.dp),
                                                color = ApexRedContainer
                                            ) {
                                                Text("PENGELUARAN", fontSize = 8.sp, fontWeight = FontWeight.Bold, color = ApexRedDark, modifier = Modifier.padding(horizontal = 6.dp, vertical = 2.dp))
                                            }
                                        }
                                        Spacer(modifier = Modifier.height(4.dp))
                                        Text("3. Total Uang Keluar", fontSize = 10.sp, fontWeight = FontWeight.SemiBold, color = textSecondary, maxLines = 1, overflow = TextOverflow.Ellipsis)
                                        Text(
                                            Formatters.formatRupiah(m?.totalUangKeluar ?: 0.0),
                                            fontFamily = JetBrainsMono,
                                            fontSize = 14.sp,
                                            fontWeight = FontWeight.Bold,
                                            color = if (isDark) ApexRedLight else ApexRed
                                        )
                                        Text("Pengeluaran kas operasional", fontSize = 9.sp, color = textTertiary)
                                    }
                                }

                                // 4. LABA (DP - Keluar)
                                val labaReal = m?.labaCashBasis ?: ((m?.totalDPRealMasuk ?: 0.0) - (m?.totalUangKeluar ?: 0.0))
                                val isLabaRealPositive = labaReal >= 0
                                val labaRealColor = if (isLabaRealPositive) (if (isDark) StitchTertiaryLight else StitchTertiaryDark) else (if (isDark) ApexRedLight else ApexRed)
                                val labaRealBadgeTextCol = if (isLabaRealPositive) StitchTertiaryDark else ApexRedDark
                                val labaRealBg = if (isLabaRealPositive) StitchTertiaryContainer else ApexRedContainer
                                val labaRealBadgeText = if (isLabaRealPositive) "SURPLUS" else "DEFISIT"

                                Card(
                                    modifier = Modifier
                                        .weight(1f)
                                        .clickable { navController.navigate(Screen.Cashflow.route) },
                                    shape = RoundedCornerShape(14.dp),
                                    elevation = CardDefaults.cardElevation(defaultElevation = 0.dp),
                                    colors = CardDefaults.cardColors(containerColor = cardBg),
                                    border = androidx.compose.foundation.BorderStroke(1.dp, borderCol)
                                ) {
                                    Column(
                                        modifier = Modifier.padding(12.dp),
                                        verticalArrangement = Arrangement.spacedBy(4.dp)
                                    ) {
                                        Row(
                                            modifier = Modifier.fillMaxWidth(),
                                            horizontalArrangement = Arrangement.SpaceBetween,
                                            verticalAlignment = Alignment.CenterVertically
                                        ) {
                                            Box(
                                                modifier = Modifier
                                                    .size(30.dp)
                                                    .clip(RoundedCornerShape(8.dp))
                                                    .background(labaRealBg),
                                                contentAlignment = Alignment.Center
                                            ) {
                                                Icon(
                                                    imageVector = if (isLabaRealPositive) Icons.Default.TrendingUp else Icons.Default.TrendingDown,
                                                    contentDescription = null,
                                                    tint = labaRealBadgeTextCol,
                                                    modifier = Modifier.size(16.dp)
                                                )
                                            }
                                            Surface(
                                                shape = RoundedCornerShape(6.dp),
                                                color = labaRealBg
                                            ) {
                                                Text(
                                                    text = labaRealBadgeText,
                                                    fontSize = 8.sp,
                                                    fontWeight = FontWeight.Bold,
                                                    color = labaRealBadgeTextCol,
                                                    modifier = Modifier.padding(horizontal = 6.dp, vertical = 2.dp)
                                                )
                                            }
                                        }
                                        Spacer(modifier = Modifier.height(4.dp))
                                        Text("4. LABA (DP - Keluar)", fontSize = 10.sp, fontWeight = FontWeight.SemiBold, color = textSecondary, maxLines = 1, overflow = TextOverflow.Ellipsis)
                                        Text(
                                            Formatters.formatRupiah(labaReal),
                                            fontFamily = JetBrainsMono,
                                            fontSize = 14.sp,
                                            fontWeight = FontWeight.Bold,
                                            color = labaRealColor
                                        )
                                        Text("DP Real Masuk - Kas Keluar", fontSize = 9.sp, color = textTertiary)
                                    }
                                }
                            }

                            // Metrik 5 & 6: Total Piutang vs Total Hutang
                            Row(
                                modifier = Modifier.fillMaxWidth(),
                                horizontalArrangement = Arrangement.spacedBy(10.dp)
                            ) {
                                // 5. Total Piutang
                                Card(
                                    modifier = Modifier
                                        .weight(1f)
                                        .clickable { navController.navigate(Screen.HutangPiutang.route) },
                                    shape = RoundedCornerShape(14.dp),
                                    elevation = CardDefaults.cardElevation(defaultElevation = 0.dp),
                                    colors = CardDefaults.cardColors(containerColor = cardBg),
                                    border = androidx.compose.foundation.BorderStroke(1.dp, borderCol)
                                ) {
                                    Column(
                                        modifier = Modifier.padding(12.dp),
                                        verticalArrangement = Arrangement.spacedBy(4.dp)
                                    ) {
                                        Row(
                                            modifier = Modifier.fillMaxWidth(),
                                            horizontalArrangement = Arrangement.SpaceBetween,
                                            verticalAlignment = Alignment.CenterVertically
                                        ) {
                                            Box(
                                                modifier = Modifier
                                                    .size(30.dp)
                                                    .clip(RoundedCornerShape(8.dp))
                                                    .background(AccentAmberContainer),
                                                contentAlignment = Alignment.Center
                                            ) {
                                                Icon(Icons.Default.HourglassTop, contentDescription = null, tint = AccentAmberDark, modifier = Modifier.size(16.dp))
                                            }
                                            Surface(
                                                shape = RoundedCornerShape(6.dp),
                                                color = AccentAmberContainer
                                            ) {
                                                Text("TAGIHAN", fontSize = 8.sp, fontWeight = FontWeight.Bold, color = AccentAmberDark, modifier = Modifier.padding(horizontal = 6.dp, vertical = 2.dp))
                                            }
                                        }
                                        Spacer(modifier = Modifier.height(4.dp))
                                        Text("5. Total Piutang", fontSize = 10.sp, fontWeight = FontWeight.SemiBold, color = textSecondary, maxLines = 1, overflow = TextOverflow.Ellipsis)
                                        Text(
                                            Formatters.formatRupiah(m?.totalPiutang ?: 0.0),
                                            fontFamily = JetBrainsMono,
                                            fontSize = 14.sp,
                                            fontWeight = FontWeight.Bold,
                                            color = if (isDark) AccentAmber else AccentAmberDark
                                        )
                                        Text("Sisa tagihan invoice", fontSize = 9.sp, color = textTertiary)
                                    }
                                }

                                // 6. Total Hutang
                                Card(
                                    modifier = Modifier
                                        .weight(1f)
                                        .clickable { navController.navigate(Screen.HutangPiutang.route) },
                                    shape = RoundedCornerShape(14.dp),
                                    elevation = CardDefaults.cardElevation(defaultElevation = 0.dp),
                                    colors = CardDefaults.cardColors(containerColor = cardBg),
                                    border = androidx.compose.foundation.BorderStroke(1.dp, borderCol)
                                ) {
                                    Column(
                                        modifier = Modifier.padding(12.dp),
                                        verticalArrangement = Arrangement.spacedBy(4.dp)
                                    ) {
                                        Row(
                                            modifier = Modifier.fillMaxWidth(),
                                            horizontalArrangement = Arrangement.SpaceBetween,
                                            verticalAlignment = Alignment.CenterVertically
                                        ) {
                                            Box(
                                                modifier = Modifier
                                                    .size(30.dp)
                                                    .clip(RoundedCornerShape(8.dp))
                                                    .background(ApexRedContainer),
                                                contentAlignment = Alignment.Center
                                            ) {
                                                Icon(Icons.Default.PendingActions, contentDescription = null, tint = ApexRedDark, modifier = Modifier.size(16.dp))
                                            }
                                            Surface(
                                                shape = RoundedCornerShape(6.dp),
                                                color = ApexRedContainer
                                            ) {
                                                Text("KEWAJIBAN", fontSize = 8.sp, fontWeight = FontWeight.Bold, color = ApexRedDark, modifier = Modifier.padding(horizontal = 6.dp, vertical = 2.dp))
                                            }
                                        }
                                        Spacer(modifier = Modifier.height(4.dp))
                                        Text("6. Total Hutang", fontSize = 10.sp, fontWeight = FontWeight.SemiBold, color = textSecondary, maxLines = 1, overflow = TextOverflow.Ellipsis)
                                        Text(
                                            Formatters.formatRupiah(m?.totalHutang ?: 0.0),
                                            fontFamily = JetBrainsMono,
                                            fontSize = 14.sp,
                                            fontWeight = FontWeight.Bold,
                                            color = if (isDark) ApexRedLight else ApexRed
                                        )
                                        Text("Hutang supplier / belanja tempo", fontSize = 9.sp, color = textTertiary)
                                    }
                                }
                            }

                            // Metrik 7 & 8: Nilai Stok Cup (Aset Fisik) vs Laba Akrual (Margin HPP)
                            Row(
                                modifier = Modifier.fillMaxWidth(),
                                horizontalArrangement = Arrangement.spacedBy(10.dp)
                            ) {
                                // 7. Nilai Stok Cup (Aset Fisik)
                                Card(
                                    modifier = Modifier
                                        .weight(1f)
                                        .clickable { navController.navigate(Screen.Stock.route) },
                                    shape = RoundedCornerShape(14.dp),
                                    elevation = CardDefaults.cardElevation(defaultElevation = 0.dp),
                                    colors = CardDefaults.cardColors(containerColor = cardBg),
                                    border = androidx.compose.foundation.BorderStroke(1.dp, borderCol)
                                ) {
                                    Column(
                                        modifier = Modifier.padding(12.dp),
                                        verticalArrangement = Arrangement.spacedBy(4.dp)
                                    ) {
                                        Row(
                                            modifier = Modifier.fillMaxWidth(),
                                            horizontalArrangement = Arrangement.SpaceBetween,
                                            verticalAlignment = Alignment.CenterVertically
                                        ) {
                                            Box(
                                                modifier = Modifier
                                                    .size(30.dp)
                                                    .clip(RoundedCornerShape(8.dp))
                                                    .background(AccentInfoContainer),
                                                contentAlignment = Alignment.Center
                                            ) {
                                                Icon(Icons.Default.Warehouse, contentDescription = null, tint = AccentInfoDark, modifier = Modifier.size(16.dp))
                                            }
                                            Surface(
                                                shape = RoundedCornerShape(6.dp),
                                                color = AccentInfoContainer
                                            ) {
                                                Text("ASET MODAL", fontSize = 8.sp, fontWeight = FontWeight.Bold, color = AccentInfoDark, modifier = Modifier.padding(horizontal = 6.dp, vertical = 2.dp))
                                            }
                                        }
                                        Spacer(modifier = Modifier.height(4.dp))
                                        Text("7. Nilai Stok Cup", fontSize = 10.sp, fontWeight = FontWeight.SemiBold, color = textSecondary, maxLines = 1, overflow = TextOverflow.Ellipsis)
                                        Text(
                                            Formatters.formatRupiah(m?.nilaiStokGudang ?: 0.0),
                                            fontFamily = JetBrainsMono,
                                            fontSize = 14.sp,
                                            fontWeight = FontWeight.Bold,
                                            color = textPrimary
                                        )
                                        Text("Valuasi stok fisik gudang", fontSize = 9.sp, color = textTertiary)
                                    }
                                }

                                // 8. Laba Akrual (Margin HPP)
                                val accrualProfit = m?.totalProfitAccrual ?: 0.0
                                val isAccrualPositive = accrualProfit >= 0
                                val accrualColor = if (isAccrualPositive) (if (isDark) StitchTertiaryLight else StitchTertiaryDark) else (if (isDark) ApexRedLight else ApexRed)
                                val accrualBadgeCol = if (isAccrualPositive) StitchTertiaryDark else ApexRedDark
                                val accrualBg = if (isAccrualPositive) StitchTertiaryContainer else ApexRedContainer
                                val accrualBadgeText = if (isAccrualPositive) "AKRUAL" else "DEFISIT"

                                Card(
                                    modifier = Modifier
                                        .weight(1f)
                                        .clickable { navController.navigate(Screen.MasterListBom.route) },
                                    shape = RoundedCornerShape(14.dp),
                                    elevation = CardDefaults.cardElevation(defaultElevation = 0.dp),
                                    colors = CardDefaults.cardColors(containerColor = cardBg),
                                    border = androidx.compose.foundation.BorderStroke(1.dp, borderCol)
                                ) {
                                    Column(
                                        modifier = Modifier.padding(12.dp),
                                        verticalArrangement = Arrangement.spacedBy(4.dp)
                                    ) {
                                        Row(
                                            modifier = Modifier.fillMaxWidth(),
                                            horizontalArrangement = Arrangement.SpaceBetween,
                                            verticalAlignment = Alignment.CenterVertically
                                        ) {
                                            Box(
                                                modifier = Modifier
                                                    .size(30.dp)
                                                    .clip(RoundedCornerShape(8.dp))
                                                    .background(accrualBg),
                                                contentAlignment = Alignment.Center
                                            ) {
                                                Icon(
                                                    imageVector = if (isAccrualPositive) Icons.Default.TrendingUp else Icons.Default.TrendingDown,
                                                    contentDescription = null,
                                                    tint = accrualBadgeCol,
                                                    modifier = Modifier.size(16.dp)
                                                )
                                            }
                                            Surface(
                                                shape = RoundedCornerShape(6.dp),
                                                color = accrualBg
                                            ) {
                                                Text(
                                                    text = accrualBadgeText,
                                                    fontSize = 8.sp,
                                                    fontWeight = FontWeight.Bold,
                                                    color = accrualBadgeCol,
                                                    modifier = Modifier.padding(horizontal = 6.dp, vertical = 2.dp)
                                                )
                                            }
                                        }
                                        Spacer(modifier = Modifier.height(4.dp))
                                        Text("8. Laba Akrual (HPP)", fontSize = 10.sp, fontWeight = FontWeight.SemiBold, color = textSecondary, maxLines = 1, overflow = TextOverflow.Ellipsis)
                                        Text(
                                            Formatters.formatRupiah(accrualProfit),
                                            fontFamily = JetBrainsMono,
                                            fontSize = 14.sp,
                                            fontWeight = FontWeight.Bold,
                                            color = accrualColor
                                        )
                                        Text("Margin Omset - Harga Beli", fontSize = 9.sp, color = textTertiary)
                                    }
                                }
                            }
                        }
                    }
                }

                // ==================== 5. IKHTISAR PERFORMA OPERASIONAL & DISTRIBUSI ====================
                item {
                    Card(
                        modifier = Modifier.fillMaxWidth(),
                        shape = RoundedCornerShape(16.dp),
                        elevation = CardDefaults.cardElevation(defaultElevation = 0.dp),
                        colors = CardDefaults.cardColors(containerColor = cardBg),
                        border = androidx.compose.foundation.BorderStroke(1.dp, borderCol)
                    ) {
                        Column(
                            modifier = Modifier.padding(16.dp),
                            verticalArrangement = Arrangement.spacedBy(12.dp)
                        ) {
                            Row(
                                modifier = Modifier.fillMaxWidth(),
                                horizontalArrangement = Arrangement.SpaceBetween,
                                verticalAlignment = Alignment.CenterVertically
                            ) {
                                Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
                                    Text("Ikhtisar Performa Gudang", fontSize = 14.sp, fontWeight = FontWeight.Bold, color = textPrimary)
                                    Text("Monitoring distribusi & efisiensi armada", fontSize = 11.sp, color = textSecondary)
                                }
                                Surface(
                                    shape = RoundedCornerShape(6.dp),
                                    color = StitchTertiaryContainer
                                ) {
                                    Text(
                                        text = "LIVE",
                                        fontSize = 9.sp,
                                        fontWeight = FontWeight.Bold,
                                        color = StitchTertiaryDark,
                                        modifier = Modifier.padding(horizontal = 8.dp, vertical = 3.dp)
                                    )
                                }
                            }

                            // 3 Kotak Ringkas Horizontal
                            Row(
                                modifier = Modifier.fillMaxWidth(),
                                horizontalArrangement = Arrangement.spacedBy(10.dp)
                            ) {
                                // Kotak 1: Total SKU Aktif
                                Surface(
                                    shape = RoundedCornerShape(12.dp),
                                    color = subCardBg,
                                    border = androidx.compose.foundation.BorderStroke(1.dp, borderCol),
                                    modifier = Modifier
                                        .weight(1f)
                                        .clickable { navController.navigate(Screen.Stock.route) }
                                ) {
                                    Column(
                                        modifier = Modifier.padding(12.dp),
                                        verticalArrangement = Arrangement.spacedBy(4.dp)
                                    ) {
                                        Text("KATALOG SKU", fontSize = 9.sp, fontWeight = FontWeight.Bold, color = textSecondary)
                                        Text("${allProducts.size} SKU", fontFamily = JetBrainsMono, fontSize = 15.sp, fontWeight = FontWeight.Bold, color = textPrimary)
                                        Text("Terdaftar", fontSize = 10.sp, color = textTertiary)
                                    }
                                }

                                // Kotak 2: Pengiriman Berjalan / Faktur Tempo
                                Surface(
                                    shape = RoundedCornerShape(12.dp),
                                    color = subCardBg,
                                    border = androidx.compose.foundation.BorderStroke(1.dp, borderCol),
                                    modifier = Modifier
                                        .weight(1f)
                                        .clickable { navController.navigate(Screen.Invoices.route) }
                                ) {
                                    Column(
                                        modifier = Modifier.padding(12.dp),
                                        verticalArrangement = Arrangement.spacedBy(4.dp)
                                    ) {
                                        Text("FAKTUR TEMPO", fontSize = 9.sp, fontWeight = FontWeight.Bold, color = if (isDark) AccentAmber else AccentAmberDark)
                                        Text("${m?.totalInvoicesBelumLunas ?: 0} Faktur", fontFamily = JetBrainsMono, fontSize = 15.sp, fontWeight = FontWeight.Bold, color = if (isDark) AccentAmber else AccentAmberDark)
                                        Text("Belum Lunas", fontSize = 10.sp, color = textTertiary)
                                    }
                                }

                                // Kotak 3: Kesehatan Stok
                                val safeStockPercent = if (allProducts.isNotEmpty()) {
                                    ((allProducts.count { it.stockQty > 1000 }.toFloat() / allProducts.size) * 100).toInt()
                                } else 100
                                val safeCol = if (safeStockPercent >= 80) (if (isDark) StitchTertiaryLight else StitchTertiaryDark) else (if (isDark) ApexRedLight else ApexRed)
                                Surface(
                                    shape = RoundedCornerShape(12.dp),
                                    color = subCardBg,
                                    border = androidx.compose.foundation.BorderStroke(1.dp, borderCol),
                                    modifier = Modifier
                                        .weight(1f)
                                        .clickable { navController.navigate(Screen.Stock.route) }
                                ) {
                                    Column(
                                        modifier = Modifier.padding(12.dp),
                                        verticalArrangement = Arrangement.spacedBy(4.dp)
                                    ) {
                                        Text("STOK AMAN", fontSize = 9.sp, fontWeight = FontWeight.Bold, color = safeCol)
                                        Text("$safeStockPercent%", fontFamily = JetBrainsMono, fontSize = 15.sp, fontWeight = FontWeight.Bold, color = safeCol)
                                        Text("Kondisi Prima", fontSize = 10.sp, color = textTertiary)
                                    }
                                }
                            }

                            Row(
                                modifier = Modifier.fillMaxWidth(),
                                horizontalArrangement = Arrangement.SpaceBetween,
                                verticalAlignment = Alignment.CenterVertically
                            ) {
                                Text("Pencatatan data real-time", fontSize = 10.sp, color = textSecondary)
                                Text(
                                    "Buka Laporan Lengkap →",
                                    fontSize = 11.sp,
                                    fontWeight = FontWeight.Bold,
                                    color = ApexRed,
                                    modifier = Modifier.clickable { navController.navigate(Screen.Reports.route) }
                                )
                            }
                        }
                    }
                }

                // ==================== 6. PRODUK TERLARIS (3 TERATAS) ====================
                item {
                    Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            horizontalArrangement = Arrangement.SpaceBetween,
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Row(verticalAlignment = Alignment.CenterVertically) {
                                Icon(Icons.Default.WorkspacePremium, contentDescription = null, tint = ApexRed, modifier = Modifier.size(18.dp))
                                Spacer(modifier = Modifier.width(8.dp))
                                Text("Produk Terlaris", fontSize = 14.sp, fontWeight = FontWeight.Bold, color = textPrimary)
                            }
                            Text("3 Teratas", fontSize = 11.sp, fontWeight = FontWeight.Medium, color = textSecondary)
                        }

                        val topProds = metrics?.topProducts.orEmpty().take(3)
                        if (topProds.isEmpty()) {
                            Card(
                                modifier = Modifier.fillMaxWidth(),
                                shape = RoundedCornerShape(14.dp),
                                elevation = CardDefaults.cardElevation(defaultElevation = 0.dp),
                                colors = CardDefaults.cardColors(containerColor = cardBg),
                                border = androidx.compose.foundation.BorderStroke(1.dp, borderCol)
                            ) {
                                Column(
                                    modifier = Modifier
                                        .fillMaxWidth()
                                        .padding(20.dp),
                                    horizontalAlignment = Alignment.CenterHorizontally,
                                    verticalArrangement = Arrangement.spacedBy(6.dp)
                                ) {
                                    Icon(
                                        Icons.Default.Inventory2,
                                        contentDescription = null,
                                        tint = textTertiary,
                                        modifier = Modifier.size(28.dp)
                                    )
                                    Text(
                                        "Belum Ada Data Penjualan",
                                        fontSize = 13.sp,
                                        fontWeight = FontWeight.Bold,
                                        color = textPrimary
                                    )
                                    Text(
                                        "Peringkat produk terlaris akan otomatis terdata saat invoice diterbitkan.",
                                        fontSize = 11.sp,
                                        color = textSecondary,
                                        textAlign = androidx.compose.ui.text.style.TextAlign.Center
                                    )
                                }
                            }
                        } else {
                            topProds.forEachIndexed { index, (kode, totalTerjual) ->
                                val rank = (index + 1).toString()
                                Card(
                                    modifier = Modifier.fillMaxWidth(),
                                    shape = RoundedCornerShape(14.dp),
                                    elevation = CardDefaults.cardElevation(defaultElevation = 0.dp),
                                    colors = CardDefaults.cardColors(containerColor = cardBg),
                                    border = androidx.compose.foundation.BorderStroke(1.dp, borderCol)
                                ) {
                                    Row(
                                        modifier = Modifier.padding(12.dp),
                                        verticalAlignment = Alignment.CenterVertically
                                    ) {
                                        Box(
                                            modifier = Modifier
                                                .size(34.dp)
                                                .clip(RoundedCornerShape(8.dp))
                                                .background(if (rank == "1") ApexRedContainer else subCardBg),
                                            contentAlignment = Alignment.Center
                                        ) {
                                            Text(
                                                text = rank,
                                                fontFamily = JetBrainsMono,
                                                fontSize = 14.sp,
                                                fontWeight = FontWeight.Bold,
                                                color = if (rank == "1") ApexRedDark else textPrimary
                                            )
                                        }
                                        Spacer(modifier = Modifier.width(12.dp))
                                        Column(
                                            modifier = Modifier.weight(1f),
                                            verticalArrangement = Arrangement.spacedBy(2.dp)
                                        ) {
                                            Text(
                                                kode,
                                                fontSize = 13.sp,
                                                fontWeight = FontWeight.Bold,
                                                color = textPrimary
                                            )
                                            Text(
                                                "Total terjual: ${Formatters.formatNumber(totalTerjual)} pcs",
                                                fontSize = 11.sp,
                                                color = textSecondary
                                            )
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                item {
                    Spacer(modifier = Modifier.height(16.dp))
                }
            }
        }
    }
}
