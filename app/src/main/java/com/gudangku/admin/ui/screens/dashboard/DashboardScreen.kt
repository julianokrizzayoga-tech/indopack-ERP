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
            TopAppBar(
                title = {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Image(
                            painter = painterResource(id = R.drawable.logo_ipl_header),
                            contentDescription = "Logo IndoPack Lestari",
                            modifier = Modifier
                                .size(36.dp)
                                .clip(RoundedCornerShape(9.dp))
                        )
                        Spacer(modifier = Modifier.width(10.dp))
                        Column {
                            Row(verticalAlignment = Alignment.CenterVertically) {
                                Text(
                                    text = "IndoPack Lestari",
                                    style = MaterialTheme.typography.titleMedium.copy(
                                        fontWeight = FontWeight.Bold,
                                        color = MaterialTheme.colorScheme.onBackground
                                    )
                                )
                            }
                            Text(
                                text = "Dashboard",
                                style = MaterialTheme.typography.bodySmall.copy(
                                    color = if (isDark) TextSecondary else TextSecondaryLight,
                                    fontSize = 11.sp
                                )
                            )
                        }
                    }
                },
                actions = {
                    IconButton(onClick = { navController.navigate(Screen.ActivityLog.route) }) {
                        Icon(
                            imageVector = Icons.Default.Notifications,
                            contentDescription = "Notifikasi",
                            tint = if (isDark) TextSecondary else TextSecondaryLight
                        )
                    }
                    IconButton(onClick = { navController.navigate(Screen.Settings.route) }) {
                        Box(
                            modifier = Modifier
                                .size(32.dp)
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
                },
                colors = TopAppBarDefaults.topAppBarColors(
                    containerColor = MaterialTheme.colorScheme.background
                )
            )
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
                    .padding(padding)
                    .padding(horizontal = 16.dp),
                verticalArrangement = Arrangement.spacedBy(14.dp)
            ) {
                item { Spacer(modifier = Modifier.height(2.dp)) }

                // ==================== PERLU TINDAKAN ====================
                if (tindakan.isNotEmpty()) {
                    item {
                        Surface(
                            shape = RoundedCornerShape(14.dp),
                            color = Color.White,
                            border = androidx.compose.foundation.BorderStroke(1.dp, AccentAmber),
                            modifier = Modifier.fillMaxWidth()
                        ) {
                            Column(modifier = Modifier.padding(horizontal = 14.dp, vertical = 10.dp)) {
                                Text(
                                    text = "PERLU TINDAKAN",
                                    style = StitchType.bodySm.copy(fontSize = 11.sp, fontWeight = FontWeight.Bold, color = TextSecondaryLight)
                                )
                                tindakan.forEach { t ->
                                    Row(
                                        modifier = Modifier
                                            .fillMaxWidth()
                                            .heightIn(min = 48.dp)
                                            .clickable { navController.navigate(t.rute) },
                                        verticalAlignment = Alignment.CenterVertically
                                    ) {
                                        Box(
                                            modifier = Modifier
                                                .size(32.dp)
                                                .clip(CircleShape)
                                                .background(AccentAmber.copy(alpha = 0.18f)),
                                            contentAlignment = Alignment.Center
                                        ) {
                                            Text(
                                                text = t.jumlah.toString(),
                                                style = StitchType.bodySm.copy(fontWeight = FontWeight.Bold, color = TextPrimaryLight)
                                            )
                                        }
                                        Spacer(modifier = Modifier.width(12.dp))
                                        Column(modifier = Modifier.weight(1f)) {
                                            Text(
                                                text = t.judul,
                                                style = StitchType.bodyMd.copy(fontWeight = FontWeight.Bold, color = TextPrimaryLight)
                                            )
                                            Text(
                                                text = t.keterangan,
                                                style = StitchType.bodySm.copy(fontSize = 11.sp, color = TextSecondaryLight)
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

                // ==================== RUNNING TASK ALERT: PRODUKSI OPERATOR ====================
                if (runningTasks.isNotEmpty()) {
                    item {
                        Surface(
                            shape = RoundedCornerShape(12.dp),
                            color = cardBg,
                            border = androidx.compose.foundation.BorderStroke(1.dp, borderCol),
                            modifier = Modifier
                                .fillMaxWidth()
                                .clickable { navController.navigate(Screen.Production.route) }
                        ) {
                            Row(
                                modifier = Modifier.padding(horizontal = 14.dp, vertical = 11.dp),
                                verticalAlignment = Alignment.CenterVertically
                            ) {
                                Box(
                                    modifier = Modifier
                                        .size(36.dp)
                                        .clip(CircleShape)
                                        .background(ApexRedContainer),
                                    contentAlignment = Alignment.Center
                                ) {
                                    Icon(
                                        imageVector = Icons.Default.PrecisionManufacturing,
                                        contentDescription = null,
                                        tint = ApexRed,
                                        modifier = Modifier.size(18.dp)
                                    )
                                }
                                Spacer(modifier = Modifier.width(12.dp))
                                Column(modifier = Modifier.weight(1f)) {
                                    Row(verticalAlignment = Alignment.CenterVertically) {
                                        Box(
                                            modifier = Modifier
                                                .size(6.dp)
                                                .clip(CircleShape)
                                                .background(Color(0xFF059669))
                                        )
                                        Spacer(modifier = Modifier.width(6.dp))
                                        Text(
                                            text = "${runningTasks.size} SPK Sedang Dikerjakan",
                                            fontSize = 13.sp,
                                            fontWeight = FontWeight.Bold,
                                            color = textPrimary
                                        )
                                    }
                                    Spacer(modifier = Modifier.height(2.dp))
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
                            shape = RoundedCornerShape(12.dp),
                            color = ApexRedContainer.copy(alpha = 0.7f),
                            border = androidx.compose.foundation.BorderStroke(1.dp, ApexRed.copy(alpha = 0.4f)),
                            modifier = Modifier
                                .fillMaxWidth()
                                .clickable { navController.navigate(Screen.Stock.route) }
                        ) {
                            Row(
                                modifier = Modifier.padding(horizontal = 14.dp, vertical = 10.dp),
                                verticalAlignment = Alignment.CenterVertically
                            ) {
                                Box(
                                    modifier = Modifier
                                        .size(36.dp)
                                        .clip(CircleShape)
                                        .background(ApexRed.copy(alpha = 0.15f)),
                                    contentAlignment = Alignment.Center
                                ) {
                                    Icon(
                                        imageVector = Icons.Default.WarningAmber,
                                        contentDescription = null,
                                        tint = ApexRedDark,
                                        modifier = Modifier.size(20.dp)
                                    )
                                }
                                Spacer(modifier = Modifier.width(12.dp))
                                Column(modifier = Modifier.weight(1f)) {
                                    Text(
                                        text = "Peringatan: ${criticalProducts.size} SKU Stok Kritis!",
                                        style = StitchType.bodyMd.copy(fontWeight = FontWeight.Bold, color = ApexRedDark)
                                    )
                                    Text(
                                        text = "Stok <= 1.000 pcs (${criticalProducts.take(2).joinToString { it.namaBarang }}${if (criticalProducts.size > 2) "..." else ""}). Segera restock.",
                                        style = StitchType.bodySm.copy(fontSize = 11.sp, color = if (isDark) TextSecondary else TextSecondaryLight),
                                        maxLines = 1,
                                        overflow = TextOverflow.Ellipsis
                                    )
                                }
                                Text(
                                    text = "Lihat →",
                                    fontSize = 11.sp,
                                    fontWeight = FontWeight.Bold,
                                    color = ApexRed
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
                                verticalAlignment = Alignment.Top
                            ) {
                                Column {
                                    Row(verticalAlignment = Alignment.CenterVertically) {
                                        Text(
                                            text = "Halo Admin Gudang",
                                            style = MaterialTheme.typography.titleMedium.copy(
                                                fontWeight = FontWeight.Bold,
                                                color = MaterialTheme.colorScheme.onBackground
                                            )
                                        )
                                        Spacer(modifier = Modifier.width(4.dp))
                                        Icon(
                                            imageVector = Icons.Default.Verified,
                                            contentDescription = null,
                                            tint = ApexRed,
                                            modifier = Modifier.size(16.dp)
                                        )
                                    }
                                    Spacer(modifier = Modifier.height(2.dp))
                                    Row(verticalAlignment = Alignment.CenterVertically) {
                                        Icon(
                                            imageVector = Icons.Default.CalendarToday,
                                            contentDescription = null,
                                            tint = if (isDark) TextSecondary else TextSecondaryLight,
                                            modifier = Modifier.size(13.dp)
                                        )
                                        Spacer(modifier = Modifier.width(4.dp))
                                        Text(
                                            text = "$todayFormatted • Operasional Aktif",
                                            fontSize = 11.sp,
                                            color = if (isDark) TextSecondary else TextSecondaryLight
                                        )
                                    }
                                }
                            }

                            // Ikhtisar Stok Gudang Riil & Pemindai Barcode Cepat (Fungsional)
                            Surface(
                                shape = RoundedCornerShape(12.dp),
                                color = if (isDark) CardDarkElevated else SurfaceContainer,
                                modifier = Modifier.fillMaxWidth()
                            ) {
                                Row(
                                    modifier = Modifier.padding(12.dp),
                                    verticalAlignment = Alignment.CenterVertically,
                                    horizontalArrangement = Arrangement.SpaceBetween
                                ) {
                                    Column(modifier = Modifier.weight(1f)) {
                                        Text(
                                            text = "IKHTISAR STOK GUDANG AKTIF",
                                            fontSize = 9.sp,
                                            fontWeight = FontWeight.Bold,
                                            color = ApexRed,
                                            letterSpacing = 0.5.sp
                                        )
                                        Text(
                                            text = "${Formatters.formatNumber(totalStokPcs.toInt())} Pcs (${Formatters.formatNumber(totalStokDus.toInt())} Dus)",
                                            fontSize = 14.sp,
                                            fontWeight = FontWeight.Bold,
                                            color = MaterialTheme.colorScheme.onBackground
                                        )
                                        Text(
                                            text = "${allProducts.size} Jenis Produk • Valuasi: ${Formatters.formatRupiah(m?.nilaiStokGudang ?: 0.0)}",
                                            fontSize = 11.sp,
                                            color = if (isDark) TextSecondary else TextSecondaryLight
                                        )
                                    }

                                    Surface(
                                        shape = CircleShape,
                                        color = Color.White,
                                        shadowElevation = 2.dp,
                                        border = androidx.compose.foundation.BorderStroke(1.5.dp, ApexRed.copy(alpha = 0.25f)),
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
                                                .padding(2.dp)
                                                .clip(CircleShape)
                                        )
                                    }
                                }
                            }
                        }
                    }
                }

                // ==================== 2. AKSI CEPAT OPERASIONAL (4 BUTTONS) ====================
                item {
                    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                        Text(
                            text = "AKSI CEPAT OPERASIONAL",
                            fontSize = 11.sp,
                            fontWeight = FontWeight.Bold,
                            color = if (isDark) TextSecondary else TextSecondaryLight,
                            letterSpacing = 0.5.sp
                        )

                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .horizontalScroll(rememberScrollState()),
                            horizontalArrangement = Arrangement.spacedBy(8.dp)
                        ) {
                            // 1. Buat Invoice (Primary Red)
                            Card(
                                modifier = Modifier
                                    .width(78.dp)
                                    .height(78.dp)
                                    .clickable { navController.navigate(Screen.CreateInvoice.createRoute()) },
                                shape = RoundedCornerShape(12.dp),
                                colors = CardDefaults.cardColors(containerColor = ApexRed)
                            ) {
                                Column(
                                    modifier = Modifier
                                        .fillMaxSize()
                                        .padding(6.dp),
                                    horizontalAlignment = Alignment.CenterHorizontally,
                                    verticalArrangement = Arrangement.Center
                                ) {
                                    Box(
                                        modifier = Modifier
                                            .size(28.dp)
                                            .clip(CircleShape)
                                            .background(Color.White.copy(alpha = 0.2f)),
                                        contentAlignment = Alignment.Center
                                    ) {
                                        Icon(Icons.Default.NoteAdd, contentDescription = null, tint = Color.White, modifier = Modifier.size(16.dp))
                                    }
                                    Spacer(modifier = Modifier.height(4.dp))
                                    Text("Buat Invoice", fontSize = 10.sp, fontWeight = FontWeight.Bold, color = Color.White, textAlign = TextAlign.Center)
                                }
                            }

                            // 2. Masterlist BOM & Analisis HPP
                            Card(
                                modifier = Modifier
                                    .width(78.dp)
                                    .height(78.dp)
                                    .clickable { navController.navigate(Screen.MasterListBom.route) },
                                shape = RoundedCornerShape(12.dp),
                                colors = CardDefaults.cardColors(containerColor = cardBg),
                                border = androidx.compose.foundation.BorderStroke(1.dp, borderCol)
                            ) {
                                Column(
                                    modifier = Modifier
                                        .fillMaxSize()
                                        .padding(6.dp),
                                    horizontalAlignment = Alignment.CenterHorizontally,
                                    verticalArrangement = Arrangement.Center
                                ) {
                                    Box(
                                        modifier = Modifier
                                            .size(28.dp)
                                            .clip(CircleShape)
                                            .background(Color(0xFFD1FAE5)),
                                        contentAlignment = Alignment.Center
                                    ) {
                                        Icon(Icons.Default.TableView, contentDescription = null, tint = Color(0xFF047857), modifier = Modifier.size(16.dp))
                                    }
                                    Spacer(modifier = Modifier.height(4.dp))
                                    Text("Masterlist", fontSize = 10.sp, fontWeight = FontWeight.SemiBold, color = MaterialTheme.colorScheme.onBackground, textAlign = TextAlign.Center)
                                }
                            }

                            // 3. Utang & Piutang (Faktur Non-Cup & Buku Tagihan)
                            Card(
                                modifier = Modifier
                                    .width(78.dp)
                                    .height(78.dp)
                                    .clickable { navController.navigate(Screen.HutangPiutang.route) },
                                shape = RoundedCornerShape(12.dp),
                                colors = CardDefaults.cardColors(containerColor = cardBg),
                                border = androidx.compose.foundation.BorderStroke(1.dp, borderCol)
                            ) {
                                Column(
                                    modifier = Modifier
                                        .fillMaxSize()
                                        .padding(6.dp),
                                    horizontalAlignment = Alignment.CenterHorizontally,
                                    verticalArrangement = Arrangement.Center
                                ) {
                                    Box(
                                        modifier = Modifier
                                            .size(28.dp)
                                            .clip(CircleShape)
                                            .background(Color(0xFFFEF3C7)),
                                        contentAlignment = Alignment.Center
                                    ) {
                                        Icon(Icons.Default.ReceiptLong, contentDescription = null, tint = Color(0xFFB45309), modifier = Modifier.size(16.dp))
                                    }
                                    Spacer(modifier = Modifier.height(4.dp))
                                    Text("Utang Piutang", fontSize = 10.sp, fontWeight = FontWeight.SemiBold, color = MaterialTheme.colorScheme.onBackground, textAlign = TextAlign.Center)
                                }
                            }

                            // 3. Daftar Customer
                            Card(
                                modifier = Modifier
                                    .width(78.dp)
                                    .height(78.dp)
                                    .clickable { navController.navigate(Screen.CustomerList.route) },
                                shape = RoundedCornerShape(12.dp),
                                colors = CardDefaults.cardColors(containerColor = cardBg),
                                border = androidx.compose.foundation.BorderStroke(1.dp, borderCol)
                            ) {
                                Column(
                                    modifier = Modifier
                                        .fillMaxSize()
                                        .padding(6.dp),
                                    horizontalAlignment = Alignment.CenterHorizontally,
                                    verticalArrangement = Arrangement.Center
                                ) {
                                    Box(
                                        modifier = Modifier
                                            .size(28.dp)
                                            .clip(CircleShape)
                                            .background(Color(0xFFE0E7FF)),
                                        contentAlignment = Alignment.Center
                                    ) {
                                        Icon(Icons.Default.People, contentDescription = null, tint = Color(0xFF3730A3), modifier = Modifier.size(16.dp))
                                    }
                                    Spacer(modifier = Modifier.height(4.dp))
                                    Text("Customer", fontSize = 10.sp, fontWeight = FontWeight.SemiBold, color = MaterialTheme.colorScheme.onBackground, textAlign = TextAlign.Center)
                                }
                            }

                            // 3. Restock Masuk
                            Card(
                                modifier = Modifier
                                    .width(78.dp)
                                    .height(78.dp)
                                    .clickable { navController.navigate(Screen.Restock.route) },
                                shape = RoundedCornerShape(12.dp),
                                colors = CardDefaults.cardColors(containerColor = cardBg),
                                border = androidx.compose.foundation.BorderStroke(1.dp, borderCol)
                            ) {
                                Column(
                                    modifier = Modifier
                                        .fillMaxSize()
                                        .padding(6.dp),
                                    horizontalAlignment = Alignment.CenterHorizontally,
                                    verticalArrangement = Arrangement.Center
                                ) {
                                    Box(
                                        modifier = Modifier
                                            .size(28.dp)
                                            .clip(CircleShape)
                                            .background(StitchTertiaryContainer),
                                        contentAlignment = Alignment.Center
                                    ) {
                                        Icon(Icons.Default.Unarchive, contentDescription = null, tint = Color(0xFF121C2A), modifier = Modifier.size(16.dp))
                                    }
                                    Spacer(modifier = Modifier.height(4.dp))
                                    Text("Restock", fontSize = 10.sp, fontWeight = FontWeight.SemiBold, color = MaterialTheme.colorScheme.onBackground, textAlign = TextAlign.Center)
                                }
                            }

                            // 4. Surat Jalan
                            Card(
                                modifier = Modifier
                                    .width(78.dp)
                                    .height(78.dp)
                                    .clickable { navController.navigate(Screen.SuratJalan.route) },
                                shape = RoundedCornerShape(12.dp),
                                colors = CardDefaults.cardColors(containerColor = cardBg),
                                border = androidx.compose.foundation.BorderStroke(1.dp, borderCol)
                            ) {
                                Column(
                                    modifier = Modifier
                                        .fillMaxSize()
                                        .padding(6.dp),
                                    horizontalAlignment = Alignment.CenterHorizontally,
                                    verticalArrangement = Arrangement.Center
                                ) {
                                    Box(
                                        modifier = Modifier
                                            .size(28.dp)
                                            .clip(CircleShape)
                                            .background(subCardBg),
                                        contentAlignment = Alignment.Center
                                    ) {
                                        Icon(Icons.Default.LocalShipping, contentDescription = null, tint = ApexRed, modifier = Modifier.size(16.dp))
                                    }
                                    Spacer(modifier = Modifier.height(4.dp))
                                    Text("Surat Jalan", fontSize = 10.sp, fontWeight = FontWeight.SemiBold, color = MaterialTheme.colorScheme.onBackground, textAlign = TextAlign.Center)
                                }
                            }

                            // 5. Cashflow
                            Card(
                                modifier = Modifier
                                    .width(78.dp)
                                    .height(78.dp)
                                    .clickable { navController.navigate(Screen.Cashflow.route) },
                                shape = RoundedCornerShape(12.dp),
                                colors = CardDefaults.cardColors(containerColor = cardBg),
                                border = androidx.compose.foundation.BorderStroke(1.dp, borderCol)
                            ) {
                                Column(
                                    modifier = Modifier
                                        .fillMaxSize()
                                        .padding(6.dp),
                                    horizontalAlignment = Alignment.CenterHorizontally,
                                    verticalArrangement = Arrangement.Center
                                ) {
                                    Box(
                                        modifier = Modifier
                                            .size(28.dp)
                                            .clip(CircleShape)
                                            .background(ApexRedContainer),
                                        contentAlignment = Alignment.Center
                                    ) {
                                        Icon(Icons.Default.Payments, contentDescription = null, tint = ApexRedDark, modifier = Modifier.size(16.dp))
                                    }
                                    Spacer(modifier = Modifier.height(4.dp))
                                    Text("Cashflow", fontSize = 10.sp, fontWeight = FontWeight.SemiBold, color = MaterialTheme.colorScheme.onBackground, textAlign = TextAlign.Center)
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
                        colors = CardDefaults.cardColors(containerColor = cardBg),
                        border = androidx.compose.foundation.BorderStroke(1.dp, borderCol)
                    ) {
                        Column(modifier = Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                            Row(
                                modifier = Modifier.fillMaxWidth(),
                                horizontalArrangement = Arrangement.SpaceBetween,
                                verticalAlignment = Alignment.Top
                            ) {
                                Column {
                                    Text(
                                        text = "TOTAL OMSET BULAN INI",
                                        fontSize = 11.sp,
                                        fontWeight = FontWeight.Bold,
                                        color = if (isDark) TextSecondary else TextSecondaryLight,
                                        letterSpacing = 0.5.sp
                                    )
                                    Spacer(modifier = Modifier.height(2.dp))
                                    Text(
                                        text = Formatters.formatRupiah(m?.totalOmset ?: 0.0),
                                        fontFamily = JetBrainsMono,
                                        fontSize = 22.sp,
                                        fontWeight = FontWeight.Bold,
                                        color = MaterialTheme.colorScheme.onBackground
                                    )
                                }
                                Surface(
                                    shape = RoundedCornerShape(20.dp),
                                    color = StitchTertiary.copy(alpha = 0.12f)
                                ) {
                                    Row(
                                        modifier = Modifier.padding(horizontal = 8.dp, vertical = 4.dp),
                                        verticalAlignment = Alignment.CenterVertically
                                    ) {
                                        Icon(
                                            imageVector = Icons.AutoMirrored.Filled.TrendingUp,
                                            contentDescription = null,
                                            tint = StitchTertiary,
                                            modifier = Modifier.size(14.dp)
                                        )
                                        Spacer(modifier = Modifier.width(4.dp))
                                        Text(
                                            text = "+12.4%",
                                            fontSize = 11.sp,
                                            fontWeight = FontWeight.Bold,
                                            color = StitchTertiary
                                        )
                                    }
                                }
                            }

                            // Progress Bar Tracker
                            val lunasRatio = if ((m?.totalOmset ?: 0.0) > 0) {
                                ((m?.omsetLunas ?: 0.0) / (m?.totalOmset ?: 1.0)).toFloat().coerceIn(0f, 1f)
                            } else 0f
                            val lunasPercentage = (lunasRatio * 100).toInt()

                            Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                                Row(
                                    modifier = Modifier.fillMaxWidth(),
                                    horizontalArrangement = Arrangement.SpaceBetween
                                ) {
                                    Text(
                                        "Status Penagihan Invoice",
                                        fontSize = 11.sp,
                                        color = if (isDark) TextSecondary else TextSecondaryLight
                                    )
                                    Text(
                                        text = "$lunasPercentage% Terkumpul",
                                        fontSize = 10.sp,
                                        fontWeight = FontWeight.Bold,
                                        color = MaterialTheme.colorScheme.onBackground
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
                                            .background(ApexRed)
                                    )
                                    Box(
                                        modifier = Modifier
                                            .fillMaxHeight()
                                            .weight((1f - lunasRatio).coerceAtLeast(0.05f))
                                            .background(ApexRedContainer)
                                    )
                                }

                                Row(
                                    modifier = Modifier.fillMaxWidth(),
                                    horizontalArrangement = Arrangement.spacedBy(8.dp)
                                ) {
                                    Surface(
                                        shape = RoundedCornerShape(8.dp),
                                        color = subCardBg,
                                        modifier = Modifier.weight(1f)
                                    ) {
                                        Row(
                                            modifier = Modifier.padding(8.dp),
                                            verticalAlignment = Alignment.CenterVertically
                                        ) {
                                            Box(modifier = Modifier.size(8.dp).clip(CircleShape).background(ApexRed))
                                            Spacer(modifier = Modifier.width(6.dp))
                                            Column {
                                                Text("Lunas ($lunasPercentage%)", fontSize = 10.sp, color = if (isDark) TextSecondary else TextSecondaryLight)
                                                Text(Formatters.formatRupiah(m?.omsetLunas ?: 0.0), fontFamily = JetBrainsMono, fontSize = 11.sp, fontWeight = FontWeight.Bold, color = MaterialTheme.colorScheme.onBackground)
                                            }
                                        }
                                    }

                                    Surface(
                                        shape = RoundedCornerShape(8.dp),
                                        color = subCardBg,
                                        modifier = Modifier.weight(1f)
                                    ) {
                                        Row(
                                            modifier = Modifier.padding(8.dp),
                                            verticalAlignment = Alignment.CenterVertically
                                        ) {
                                            Box(modifier = Modifier.size(8.dp).clip(CircleShape).background(ApexRedLight))
                                            Spacer(modifier = Modifier.width(6.dp))
                                            Column {
                                                Text("Tempo / Sisa (${100 - lunasPercentage}%)", fontSize = 10.sp, color = if (isDark) TextSecondary else TextSecondaryLight)
                                                Text(Formatters.formatRupiah(m?.omsetBelumLunas ?: 0.0), fontFamily = JetBrainsMono, fontSize = 11.sp, fontWeight = FontWeight.Bold, color = MaterialTheme.colorScheme.onBackground)
                                            }
                                        }
                                    }
                                }

                                HorizontalDivider(
                                    color = borderCol.copy(alpha = 0.5f),
                                    thickness = 1.dp
                                )

                                // ==================== REKAP FISIK LEMBAR INVOICE (TERMASUK UTANG PIUTANG) ====================
                                Row(
                                    modifier = Modifier.fillMaxWidth(),
                                    horizontalArrangement = Arrangement.SpaceBetween,
                                    verticalAlignment = Alignment.CenterVertically
                                ) {
                                    Text(
                                        text = "REKAPITULASI FAKTUR & INVOICE",
                                        fontSize = 10.sp,
                                        fontWeight = FontWeight.Bold,
                                        color = if (isDark) TextSecondary else TextSecondaryLight,
                                        letterSpacing = 0.5.sp
                                    )
                                    Surface(
                                        shape = RoundedCornerShape(6.dp),
                                        color = subCardBg
                                    ) {
                                        Text(
                                            text = "Total ${m?.totalInvoices ?: 0} Faktur",
                                            fontSize = 10.sp,
                                            fontWeight = FontWeight.Bold,
                                            color = MaterialTheme.colorScheme.onBackground,
                                            modifier = Modifier.padding(horizontal = 6.dp, vertical = 2.dp)
                                        )
                                    }
                                }

                                Row(
                                    modifier = Modifier.fillMaxWidth(),
                                    horizontalArrangement = Arrangement.spacedBy(8.dp)
                                ) {
                                    // 1. Belum Lunas (Perlu Ditagih)
                                    Surface(
                                        shape = RoundedCornerShape(8.dp),
                                        color = ApexRedContainer.copy(alpha = 0.6f),
                                        modifier = Modifier
                                            .weight(1f)
                                            .clickable { navController.navigate(Screen.Invoices.route) }
                                    ) {
                                        Row(
                                            modifier = Modifier.padding(8.dp),
                                            verticalAlignment = Alignment.CenterVertically
                                        ) {
                                            Box(
                                                modifier = Modifier
                                                    .size(26.dp)
                                                    .clip(CircleShape)
                                                    .background(ApexRed.copy(alpha = 0.15f)),
                                                contentAlignment = Alignment.Center
                                            ) {
                                                Icon(
                                                    imageVector = Icons.Default.PendingActions,
                                                    contentDescription = null,
                                                    tint = ApexRed,
                                                    modifier = Modifier.size(15.dp)
                                                )
                                            }
                                            Spacer(modifier = Modifier.width(6.dp))
                                            Column {
                                                Text(
                                                    text = "Belum Lunas",
                                                    fontSize = 9.sp,
                                                    fontWeight = FontWeight.Medium,
                                                    color = ApexRedDark
                                                )
                                                Text(
                                                    text = "${m?.totalInvoicesBelumLunas ?: 0} Faktur",
                                                    fontSize = 12.sp,
                                                    fontWeight = FontWeight.Bold,
                                                    color = ApexRedDark
                                                )
                                            }
                                        }
                                    }

                                    // 2. Sudah Lunas
                                    Surface(
                                        shape = RoundedCornerShape(8.dp),
                                        color = StitchTertiaryContainer.copy(alpha = 0.6f),
                                        modifier = Modifier
                                            .weight(1f)
                                            .clickable { navController.navigate(Screen.Invoices.route) }
                                    ) {
                                        Row(
                                            modifier = Modifier.padding(8.dp),
                                            verticalAlignment = Alignment.CenterVertically
                                        ) {
                                            Box(
                                                modifier = Modifier
                                                    .size(26.dp)
                                                    .clip(CircleShape)
                                                    .background(StitchTertiary.copy(alpha = 0.15f)),
                                                contentAlignment = Alignment.Center
                                            ) {
                                                Icon(
                                                    imageVector = Icons.Default.CheckCircle,
                                                    contentDescription = null,
                                                    tint = StitchTertiaryDark,
                                                    modifier = Modifier.size(15.dp)
                                                )
                                            }
                                            Spacer(modifier = Modifier.width(6.dp))
                                            Column {
                                                Text(
                                                    text = "Sudah Lunas",
                                                    fontSize = 9.sp,
                                                    fontWeight = FontWeight.Medium,
                                                    color = StitchTertiaryDark
                                                )
                                                Text(
                                                    text = "${m?.totalInvoicesLunas ?: 0} Faktur",
                                                    fontSize = 12.sp,
                                                    fontWeight = FontWeight.Bold,
                                                    color = StitchTertiaryDark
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
                                        fontSize = 9.5.sp,
                                        color = if (isDark) TextSecondary else TextSecondaryLight
                                    )
                                    Text(
                                        text = "Lihat Invoices →",
                                        fontSize = 10.sp,
                                        fontWeight = FontWeight.SemiBold,
                                        color = ApexRed,
                                        modifier = Modifier.clickable { navController.navigate(Screen.Invoices.route) }
                                    )
                                }
                            }
                        }
                    }
                }

                // ==================== 4. 7 METRIK KEUANGAN UTAMA (SESUAI SPEK OWNER) ====================
                item {
                    val context = androidx.compose.ui.platform.LocalContext.current
                    val currentRole = com.gudangku.admin.auth.FirebaseAuthManager.getCurrentRole(context)
                    val textPrimary = MaterialTheme.colorScheme.onBackground
                    val textSecondary = if (isDark) TextSecondary else TextSecondaryLight
                    val textTertiary = if (isDark) TextTertiary else TextTertiaryLight

                    if (currentRole == com.gudangku.admin.auth.UserRole.OPERATOR) {
                        Surface(
                            shape = RoundedCornerShape(14.dp),
                            color = cardBg,
                            border = androidx.compose.foundation.BorderStroke(1.dp, borderCol),
                            modifier = Modifier.fillMaxWidth()
                        ) {
                            Row(
                                modifier = Modifier.padding(14.dp),
                                verticalAlignment = Alignment.CenterVertically
                            ) {
                                Icon(
                                    imageVector = Icons.Default.Lock,
                                    contentDescription = null,
                                    tint = ApexRed,
                                    modifier = Modifier.size(24.dp)
                                )
                                Spacer(modifier = Modifier.width(12.dp))
                                Column {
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
                        Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .padding(vertical = 4.dp),
                            horizontalArrangement = Arrangement.SpaceBetween,
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Text(
                                text = "METRIK KEUANGAN & KAS",
                                fontSize = 11.sp,
                                fontWeight = FontWeight.Bold,
                                color = if (isDark) TextSecondary else TextSecondaryLight,
                                letterSpacing = 0.5.sp,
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
                            horizontalArrangement = Arrangement.spacedBy(8.dp)
                        ) {
                            // 1. Total Uang Masuk (Invoice) - Di Atas Kertas
                            Card(
                                modifier = Modifier
                                    .weight(1f)
                                    .clickable { navController.navigate(Screen.Invoices.route) },
                                shape = RoundedCornerShape(12.dp),
                                colors = CardDefaults.cardColors(containerColor = cardBg),
                                border = androidx.compose.foundation.BorderStroke(1.dp, borderCol)
                            ) {
                                Column(modifier = Modifier.padding(10.dp)) {
                                    Row(
                                        modifier = Modifier.fillMaxWidth(),
                                        horizontalArrangement = Arrangement.SpaceBetween,
                                        verticalAlignment = Alignment.CenterVertically
                                    ) {
                                        Box(
                                            modifier = Modifier
                                                .size(28.dp)
                                                .clip(RoundedCornerShape(8.dp))
                                                .background(ApexRedContainer),
                                            contentAlignment = Alignment.Center
                                        ) {
                                            Icon(Icons.Default.ReceiptLong, contentDescription = null, tint = ApexRedDark, modifier = Modifier.size(16.dp))
                                        }
                                        Surface(
                                            shape = RoundedCornerShape(4.dp),
                                            color = subCardBg
                                        ) {
                                            Text("DI ATAS KERTAS", fontSize = 8.sp, fontWeight = FontWeight.Bold, color = if (isDark) TextSecondary else TextSecondaryLight, modifier = Modifier.padding(horizontal = 4.dp, vertical = 2.dp))
                                        }
                                    }
                                    Spacer(modifier = Modifier.height(6.dp))
                                    Text("1. Total Uang Masuk (Invoice)", fontSize = 10.sp, fontWeight = FontWeight.Bold, color = textPrimary)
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
                                shape = RoundedCornerShape(12.dp),
                                colors = CardDefaults.cardColors(containerColor = cardBg),
                                border = androidx.compose.foundation.BorderStroke(1.dp, borderCol)
                            ) {
                                Column(modifier = Modifier.padding(10.dp)) {
                                    Row(
                                        modifier = Modifier.fillMaxWidth(),
                                        horizontalArrangement = Arrangement.SpaceBetween,
                                        verticalAlignment = Alignment.CenterVertically
                                    ) {
                                        Box(
                                            modifier = Modifier
                                                .size(28.dp)
                                                .clip(RoundedCornerShape(8.dp))
                                                .background(StitchTertiaryContainer),
                                            contentAlignment = Alignment.Center
                                        ) {
                                            Icon(Icons.Default.Payments, contentDescription = null, tint = StitchTertiaryDark, modifier = Modifier.size(16.dp))
                                        }
                                        Surface(
                                            shape = RoundedCornerShape(4.dp),
                                            color = StitchTertiaryContainer
                                        ) {
                                            Text("KAS RIIL", fontSize = 8.sp, fontWeight = FontWeight.Bold, color = StitchTertiaryDark, modifier = Modifier.padding(horizontal = 4.dp, vertical = 2.dp))
                                        }
                                    }
                                    Spacer(modifier = Modifier.height(6.dp))
                                    Text("2. Total DP Real Masuk", fontSize = 10.sp, fontWeight = FontWeight.Bold, color = textPrimary)
                                    Text(
                                        Formatters.formatRupiah(m?.totalDPRealMasuk ?: 0.0),
                                        fontFamily = JetBrainsMono,
                                        fontSize = 14.sp,
                                        fontWeight = FontWeight.Bold,
                                        color = StitchTertiaryDark
                                    )
                                    Text("Kas DP & pelunasan riil", fontSize = 9.sp, color = StitchTertiaryDark)
                                }
                            }
                        }

                        // Metrik 3 & 4: Total Uang Keluar vs LABA (DP - Keluar)
                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            horizontalArrangement = Arrangement.spacedBy(8.dp)
                        ) {
                            // 3. Total Uang Keluar
                            Card(
                                modifier = Modifier
                                    .weight(1f)
                                    .clickable { navController.navigate(Screen.Cashflow.route) },
                                shape = RoundedCornerShape(12.dp),
                                colors = CardDefaults.cardColors(containerColor = cardBg),
                                border = androidx.compose.foundation.BorderStroke(1.dp, borderCol)
                            ) {
                                Column(modifier = Modifier.padding(10.dp)) {
                                    Row(
                                        modifier = Modifier.fillMaxWidth(),
                                        horizontalArrangement = Arrangement.SpaceBetween,
                                        verticalAlignment = Alignment.CenterVertically
                                    ) {
                                        Box(
                                            modifier = Modifier
                                                .size(28.dp)
                                                .clip(RoundedCornerShape(8.dp))
                                                .background(ApexRedContainer),
                                            contentAlignment = Alignment.Center
                                        ) {
                                            Icon(Icons.Default.ArrowOutward, contentDescription = null, tint = ApexRedDark, modifier = Modifier.size(16.dp))
                                        }
                                        Surface(
                                            shape = RoundedCornerShape(4.dp),
                                            color = ApexRedContainer
                                        ) {
                                            Text("PENGELUARAN", fontSize = 8.sp, fontWeight = FontWeight.Bold, color = ApexRedDark, modifier = Modifier.padding(horizontal = 4.dp, vertical = 2.dp))
                                        }
                                    }
                                    Spacer(modifier = Modifier.height(6.dp))
                                    Text("3. Total Uang Keluar", fontSize = 10.sp, fontWeight = FontWeight.Bold, color = textPrimary)
                                    Text(
                                        Formatters.formatRupiah(m?.totalUangKeluar ?: 0.0),
                                        fontFamily = JetBrainsMono,
                                        fontSize = 14.sp,
                                        fontWeight = FontWeight.Bold,
                                        color = ApexRed
                                    )
                                    Text("Pengeluaran kas operasional", fontSize = 9.sp, color = textTertiary)
                                }
                            }

                            // 4. LABA (DP - Keluar)
                            val labaReal = m?.labaCashBasis ?: ((m?.totalDPRealMasuk ?: 0.0) - (m?.totalUangKeluar ?: 0.0))
                            val isLabaRealPositive = labaReal >= 0
                            val labaRealColor = if (isLabaRealPositive) StitchTertiaryDark else ApexRed
                            val labaRealBg = if (isLabaRealPositive) StitchTertiaryContainer else ApexRedContainer
                            val labaRealBadgeText = if (isLabaRealPositive) "SURPLUS" else "DEFISIT"

                            Card(
                                modifier = Modifier
                                    .weight(1f)
                                    .clickable { navController.navigate(Screen.Cashflow.route) },
                                shape = RoundedCornerShape(12.dp),
                                colors = CardDefaults.cardColors(containerColor = cardBg),
                                border = androidx.compose.foundation.BorderStroke(1.dp, borderCol)
                            ) {
                                Column(modifier = Modifier.padding(10.dp)) {
                                    Row(
                                        modifier = Modifier.fillMaxWidth(),
                                        horizontalArrangement = Arrangement.SpaceBetween,
                                        verticalAlignment = Alignment.CenterVertically
                                    ) {
                                        Box(
                                            modifier = Modifier
                                                .size(28.dp)
                                                .clip(RoundedCornerShape(8.dp))
                                                .background(labaRealBg),
                                            contentAlignment = Alignment.Center
                                        ) {
                                            Icon(
                                                imageVector = if (isLabaRealPositive) Icons.Default.TrendingUp else Icons.Default.TrendingDown,
                                                contentDescription = null,
                                                tint = labaRealColor,
                                                modifier = Modifier.size(16.dp)
                                            )
                                        }
                                        Surface(
                                            shape = RoundedCornerShape(4.dp),
                                            color = labaRealBg
                                        ) {
                                            Text(
                                                text = labaRealBadgeText,
                                                fontSize = 8.sp,
                                                fontWeight = FontWeight.Bold,
                                                color = labaRealColor,
                                                modifier = Modifier.padding(horizontal = 4.dp, vertical = 2.dp)
                                            )
                                        }
                                    }
                                    Spacer(modifier = Modifier.height(6.dp))
                                    Text("4. LABA (DP - Keluar)", fontSize = 10.sp, fontWeight = FontWeight.Bold, color = textPrimary)
                                    Text(
                                        Formatters.formatRupiah(labaReal),
                                        fontFamily = JetBrainsMono,
                                        fontSize = 14.sp,
                                        fontWeight = FontWeight.Bold,
                                        color = labaRealColor
                                    )
                                    Text("DP Real Masuk - Kas Keluar", fontSize = 9.sp, color = labaRealColor)
                                }
                            }
                        }

                        // Metrik 5 & 6: Total Piutang vs Total Hutang
                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            horizontalArrangement = Arrangement.spacedBy(8.dp)
                        ) {
                            // 5. Total Piutang
                            Card(
                                modifier = Modifier
                                    .weight(1f)
                                    .clickable { navController.navigate(Screen.HutangPiutang.route) },
                                shape = RoundedCornerShape(12.dp),
                                colors = CardDefaults.cardColors(containerColor = cardBg),
                                border = androidx.compose.foundation.BorderStroke(1.dp, borderCol)
                            ) {
                                Column(modifier = Modifier.padding(10.dp)) {
                                    Row(
                                        modifier = Modifier.fillMaxWidth(),
                                        horizontalArrangement = Arrangement.SpaceBetween,
                                        verticalAlignment = Alignment.CenterVertically
                                    ) {
                                        Box(
                                            modifier = Modifier
                                                .size(28.dp)
                                                .clip(RoundedCornerShape(8.dp))
                                                .background(Color(0xFFFEF3C7)),
                                            contentAlignment = Alignment.Center
                                        ) {
                                            Icon(Icons.Default.HourglassTop, contentDescription = null, tint = Color(0xFFB45309), modifier = Modifier.size(16.dp))
                                        }
                                        Surface(
                                            shape = RoundedCornerShape(4.dp),
                                            color = Color(0xFFFEF3C7)
                                        ) {
                                            Text("TAGIHAN", fontSize = 8.sp, fontWeight = FontWeight.Bold, color = Color(0xFFB45309), modifier = Modifier.padding(horizontal = 4.dp, vertical = 2.dp))
                                        }
                                    }
                                    Spacer(modifier = Modifier.height(6.dp))
                                    Text("5. Total Piutang", fontSize = 10.sp, fontWeight = FontWeight.Bold, color = textPrimary)
                                    Text(
                                        Formatters.formatRupiah(m?.totalPiutang ?: 0.0),
                                        fontFamily = JetBrainsMono,
                                        fontSize = 14.sp,
                                        fontWeight = FontWeight.Bold,
                                        color = Color(0xFFB45309)
                                    )
                                    Text("Sisa tagihan invoice", fontSize = 9.sp, color = textTertiary)
                                }
                            }

                            // 6. Total Hutang
                            Card(
                                modifier = Modifier
                                    .weight(1f)
                                    .clickable { navController.navigate(Screen.HutangPiutang.route) },
                                shape = RoundedCornerShape(12.dp),
                                colors = CardDefaults.cardColors(containerColor = cardBg),
                                border = androidx.compose.foundation.BorderStroke(1.dp, borderCol)
                            ) {
                                Column(modifier = Modifier.padding(10.dp)) {
                                    Row(
                                        modifier = Modifier.fillMaxWidth(),
                                        horizontalArrangement = Arrangement.SpaceBetween,
                                        verticalAlignment = Alignment.CenterVertically
                                    ) {
                                        Box(
                                            modifier = Modifier
                                                .size(28.dp)
                                                .clip(RoundedCornerShape(8.dp))
                                                .background(ApexRedContainer),
                                            contentAlignment = Alignment.Center
                                        ) {
                                            Icon(Icons.Default.PendingActions, contentDescription = null, tint = ApexRedDark, modifier = Modifier.size(16.dp))
                                        }
                                        Surface(
                                            shape = RoundedCornerShape(4.dp),
                                            color = ApexRedContainer
                                        ) {
                                            Text("KEWAJIBAN", fontSize = 8.sp, fontWeight = FontWeight.Bold, color = ApexRedDark, modifier = Modifier.padding(horizontal = 4.dp, vertical = 2.dp))
                                        }
                                    }
                                    Spacer(modifier = Modifier.height(6.dp))
                                    Text("6. Total Hutang", fontSize = 10.sp, fontWeight = FontWeight.Bold, color = textPrimary)
                                    Text(
                                        Formatters.formatRupiah(m?.totalHutang ?: 0.0),
                                        fontFamily = JetBrainsMono,
                                        fontSize = 14.sp,
                                        fontWeight = FontWeight.Bold,
                                        color = ApexRed
                                    )
                                    Text("Hutang supplier / belanja tempo", fontSize = 9.sp, color = textTertiary)
                                }
                            }
                        }

                        // Metrik 7 & 8: Nilai Stok Cup (Aset Fisik) vs Laba Akrual (Margin HPP)
                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            horizontalArrangement = Arrangement.spacedBy(8.dp)
                        ) {
                            // 7. Nilai Stok Cup (Aset Fisik)
                            Card(
                                modifier = Modifier
                                    .weight(1f)
                                    .clickable { navController.navigate(Screen.Stock.route) },
                                shape = RoundedCornerShape(12.dp),
                                colors = CardDefaults.cardColors(containerColor = cardBg),
                                border = androidx.compose.foundation.BorderStroke(1.dp, borderCol)
                            ) {
                                Column(modifier = Modifier.padding(10.dp)) {
                                    Row(
                                        modifier = Modifier.fillMaxWidth(),
                                        horizontalArrangement = Arrangement.SpaceBetween,
                                        verticalAlignment = Alignment.CenterVertically
                                    ) {
                                        Box(
                                            modifier = Modifier
                                                .size(28.dp)
                                                .clip(RoundedCornerShape(8.dp))
                                                .background(ApexRedContainer),
                                            contentAlignment = Alignment.Center
                                        ) {
                                            Icon(Icons.Default.Warehouse, contentDescription = null, tint = ApexRedDark, modifier = Modifier.size(16.dp))
                                        }
                                        Surface(
                                            shape = RoundedCornerShape(4.dp),
                                            color = subCardBg
                                        ) {
                                            Text("ASET MODAL", fontSize = 8.sp, fontWeight = FontWeight.Bold, color = if (isDark) TextSecondary else TextSecondaryLight, modifier = Modifier.padding(horizontal = 4.dp, vertical = 2.dp))
                                        }
                                    }
                                    Spacer(modifier = Modifier.height(6.dp))
                                    Text("7. Nilai Stok Cup", fontSize = 10.sp, fontWeight = FontWeight.Bold, color = textPrimary)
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
                            val accrualColor = if (isAccrualPositive) StitchTertiaryDark else ApexRed
                            val accrualBg = if (isAccrualPositive) StitchTertiaryContainer else ApexRedContainer
                            val accrualBadgeText = if (isAccrualPositive) "AKRUAL" else "DEFISIT"

                            Card(
                                modifier = Modifier
                                    .weight(1f)
                                    .clickable { navController.navigate(Screen.MasterListBom.route) },
                                shape = RoundedCornerShape(12.dp),
                                colors = CardDefaults.cardColors(containerColor = cardBg),
                                border = androidx.compose.foundation.BorderStroke(1.dp, borderCol)
                            ) {
                                Column(modifier = Modifier.padding(10.dp)) {
                                    Row(
                                        modifier = Modifier.fillMaxWidth(),
                                        horizontalArrangement = Arrangement.SpaceBetween,
                                        verticalAlignment = Alignment.CenterVertically
                                    ) {
                                        Box(
                                            modifier = Modifier
                                                .size(28.dp)
                                                .clip(RoundedCornerShape(8.dp))
                                                .background(accrualBg),
                                            contentAlignment = Alignment.Center
                                        ) {
                                            Icon(
                                                imageVector = if (isAccrualPositive) Icons.Default.TrendingUp else Icons.Default.TrendingDown,
                                                contentDescription = null,
                                                tint = accrualColor,
                                                modifier = Modifier.size(16.dp)
                                            )
                                        }
                                        Surface(
                                            shape = RoundedCornerShape(4.dp),
                                            color = accrualBg
                                        ) {
                                            Text(
                                                text = accrualBadgeText,
                                                fontSize = 8.sp,
                                                fontWeight = FontWeight.Bold,
                                                color = accrualColor,
                                                modifier = Modifier.padding(horizontal = 4.dp, vertical = 2.dp)
                                            )
                                        }
                                    }
                                    Spacer(modifier = Modifier.height(6.dp))
                                    Text("8. Laba Akrual (HPP)", fontSize = 10.sp, fontWeight = FontWeight.Bold, color = textPrimary)
                                    Text(
                                        Formatters.formatRupiah(accrualProfit),
                                        fontFamily = JetBrainsMono,
                                        fontSize = 14.sp,
                                        fontWeight = FontWeight.Bold,
                                        color = accrualColor
                                    )
                                    Text("Margin Omset - Harga Beli", fontSize = 9.sp, color = accrualColor)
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
                        colors = CardDefaults.cardColors(containerColor = cardBg),
                        border = androidx.compose.foundation.BorderStroke(1.dp, borderCol)
                    ) {
                        Column(modifier = Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                            Row(
                                modifier = Modifier.fillMaxWidth(),
                                horizontalArrangement = Arrangement.SpaceBetween,
                                verticalAlignment = Alignment.CenterVertically
                            ) {
                                Column {
                                    Text("Ikhtisar Performa Gudang", fontSize = 13.sp, fontWeight = FontWeight.Bold, color = MaterialTheme.colorScheme.onBackground)
                                    Text("Monitoring distribusi & efisiensi armada", fontSize = 10.sp, color = if (isDark) TextSecondary else TextSecondaryLight)
                                }
                                Surface(
                                    shape = RoundedCornerShape(6.dp),
                                    color = StitchTertiaryContainer
                                ) {
                                    Text(
                                        text = "LIVE",
                                        fontSize = 9.sp,
                                        fontWeight = FontWeight.Bold,
                                        color = StitchTertiary,
                                        modifier = Modifier.padding(horizontal = 6.dp, vertical = 2.dp)
                                    )
                                }
                            }

                            // 3 Kotak Ringkas Horizontal
                            Row(
                                modifier = Modifier.fillMaxWidth(),
                                horizontalArrangement = Arrangement.spacedBy(8.dp)
                            ) {
                                // Kotak 1: Total SKU Aktif
                                Surface(
                                    shape = RoundedCornerShape(10.dp),
                                    color = subCardBg,
                                    border = androidx.compose.foundation.BorderStroke(1.dp, borderCol),
                                    modifier = Modifier
                                        .weight(1f)
                                        .clickable { navController.navigate(Screen.Stock.route) }
                                ) {
                                    Column(modifier = Modifier.padding(10.dp)) {
                                        Text("KATALOG SKU", fontSize = 8.sp, fontWeight = FontWeight.Bold, color = if (isDark) TextSecondary else TextSecondaryLight)
                                        Spacer(modifier = Modifier.height(4.dp))
                                        Text("${allProducts.size} SKU", fontSize = 14.sp, fontWeight = FontWeight.Bold, color = MaterialTheme.colorScheme.onBackground)
                                        Text("Terdaftar", fontSize = 9.sp, color = if (isDark) TextSecondary else TextSecondaryLight)
                                    }
                                }

                                // Kotak 2: Pengiriman Berjalan
                                Surface(
                                    shape = RoundedCornerShape(10.dp),
                                    color = subCardBg,
                                    border = androidx.compose.foundation.BorderStroke(1.dp, borderCol),
                                    modifier = Modifier
                                        .weight(1f)
                                        .clickable { navController.navigate(Screen.Invoices.route) }
                                ) {
                                    Column(modifier = Modifier.padding(10.dp)) {
                                        Text("FAKTUR TEMPO", fontSize = 8.sp, fontWeight = FontWeight.Bold, color = StitchTertiary)
                                        Spacer(modifier = Modifier.height(4.dp))
                                        Text("${m?.totalInvoicesBelumLunas ?: 0} Faktur", fontSize = 14.sp, fontWeight = FontWeight.Bold, color = StitchTertiary)
                                        Text("Belum Lunas", fontSize = 9.sp, color = if (isDark) TextSecondary else TextSecondaryLight)
                                    }
                                }

                                // Kotak 3: Kesehatan Stok
                                val safeStockPercent = if (allProducts.isNotEmpty()) {
                                    ((allProducts.count { it.stockQty > 1000 }.toFloat() / allProducts.size) * 100).toInt()
                                } else 100
                                Surface(
                                    shape = RoundedCornerShape(10.dp),
                                    color = subCardBg,
                                    border = androidx.compose.foundation.BorderStroke(1.dp, borderCol),
                                    modifier = Modifier
                                        .weight(1f)
                                        .clickable { navController.navigate(Screen.Stock.route) }
                                ) {
                                    Column(modifier = Modifier.padding(10.dp)) {
                                        Text("STOK AMAN", fontSize = 8.sp, fontWeight = FontWeight.Bold, color = if (safeStockPercent >= 80) Color(0xFF059669) else ApexRed)
                                        Spacer(modifier = Modifier.height(4.dp))
                                        Text("$safeStockPercent%", fontSize = 14.sp, fontWeight = FontWeight.Bold, color = if (safeStockPercent >= 80) Color(0xFF059669) else ApexRed)
                                        Text("Kondisi Prima", fontSize = 9.sp, color = if (isDark) TextSecondary else TextSecondaryLight)
                                    }
                                }
                            }

                            Row(
                                modifier = Modifier.fillMaxWidth(),
                                horizontalArrangement = Arrangement.SpaceBetween,
                                verticalAlignment = Alignment.CenterVertically
                            ) {
                                Text("Pencatatan data real-time", fontSize = 10.sp, color = if (isDark) TextSecondary else TextSecondaryLight)
                                Text(
                                    "Buka Laporan Lengkap →",
                                    fontSize = 10.sp,
                                    fontWeight = FontWeight.SemiBold,
                                    color = ApexRed,
                                    modifier = Modifier.clickable { navController.navigate(Screen.Reports.route) }
                                )
                            }
                        }
                    }
                }

                // ==================== 6. PRODUK TERLARIS (3 TERATAS) ====================
                item {
                    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            horizontalArrangement = Arrangement.SpaceBetween,
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Row(verticalAlignment = Alignment.CenterVertically) {
                                Icon(Icons.Default.WorkspacePremium, contentDescription = null, tint = ApexRed, modifier = Modifier.size(18.dp))
                                Spacer(modifier = Modifier.width(6.dp))
                                Text("Produk Terlaris", fontSize = 13.sp, fontWeight = FontWeight.Bold, color = MaterialTheme.colorScheme.onBackground)
                            }
                            Text("3 Teratas", fontSize = 10.sp, color = if (isDark) TextSecondary else TextSecondaryLight)
                        }

                        val topProds = metrics?.topProducts.orEmpty().take(3)
                        if (topProds.isEmpty()) {
                            Card(
                                modifier = Modifier.fillMaxWidth(),
                                shape = RoundedCornerShape(12.dp),
                                colors = CardDefaults.cardColors(containerColor = cardBg),
                                border = androidx.compose.foundation.BorderStroke(1.dp, borderCol)
                            ) {
                                Column(
                                    modifier = Modifier
                                        .fillMaxWidth()
                                        .padding(16.dp),
                                    horizontalAlignment = Alignment.CenterHorizontally
                                ) {
                                    Icon(
                                        Icons.Default.Inventory2,
                                        contentDescription = null,
                                        tint = if (isDark) TextTertiary else TextTertiaryLight,
                                        modifier = Modifier.size(28.dp)
                                    )
                                    Spacer(modifier = Modifier.height(6.dp))
                                    Text(
                                        "Belum Ada Data Penjualan",
                                        fontSize = 12.sp,
                                        fontWeight = FontWeight.SemiBold,
                                        color = MaterialTheme.colorScheme.onBackground
                                    )
                                    Text(
                                        "Peringkat produk terlaris akan otomatis terdata saat invoice diterbitkan.",
                                        fontSize = 10.sp,
                                        color = if (isDark) TextSecondary else TextSecondaryLight,
                                        textAlign = androidx.compose.ui.text.style.TextAlign.Center
                                    )
                                }
                            }
                        } else {
                            topProds.forEachIndexed { index, (kode, totalTerjual) ->
                                val rank = (index + 1).toString()
                                Card(
                                    modifier = Modifier.fillMaxWidth(),
                                    shape = RoundedCornerShape(12.dp),
                                    colors = CardDefaults.cardColors(containerColor = cardBg),
                                    border = androidx.compose.foundation.BorderStroke(1.dp, borderCol)
                                ) {
                                    Row(
                                        modifier = Modifier.padding(10.dp),
                                        verticalAlignment = Alignment.CenterVertically
                                    ) {
                                        Box(
                                            modifier = Modifier
                                                .size(32.dp)
                                                .clip(RoundedCornerShape(8.dp))
                                                .background(if (rank == "1") ApexRedContainer else subCardBg),
                                            contentAlignment = Alignment.Center
                                        ) {
                                            Text(
                                                text = rank,
                                                fontSize = 14.sp,
                                                fontWeight = FontWeight.Bold,
                                                color = if (rank == "1") ApexRedDark else MaterialTheme.colorScheme.onBackground
                                            )
                                        }
                                        Spacer(modifier = Modifier.width(10.dp))
                                        Column(modifier = Modifier.weight(1f)) {
                                            Text(
                                                kode,
                                                fontSize = 12.sp,
                                                fontWeight = FontWeight.Bold,
                                                color = MaterialTheme.colorScheme.onBackground
                                            )
                                            Text(
                                                "Total terjual: ${Formatters.formatNumber(totalTerjual)} pcs",
                                                fontSize = 10.sp,
                                                color = if (isDark) TextSecondary else TextSecondaryLight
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
