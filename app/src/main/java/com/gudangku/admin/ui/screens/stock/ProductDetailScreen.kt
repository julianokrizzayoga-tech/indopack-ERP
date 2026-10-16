package com.gudangku.admin.ui.screens.stock

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.viewmodel.compose.viewModel
import androidx.navigation.NavController
import com.gudangku.admin.data.local.entities.PriceHistoryEntity
import com.gudangku.admin.data.local.entities.ProductBomEntity
import com.gudangku.admin.data.local.entities.StockMovementEntity
import com.gudangku.admin.ui.components.IndopackTopBar
import com.gudangku.admin.ui.components.StatusBadge
import com.gudangku.admin.ui.theme.*
import com.gudangku.admin.utils.Formatters

@Composable
fun ProductDetailScreen(
    kodeBarang: String,
    navController: NavController,
    viewModel: StockViewModel = viewModel()
) {
    val isDark = MaterialTheme.colorScheme.background.red < 0.5f
    val bgPage = MaterialTheme.colorScheme.background
    val cardBg = if (isDark) CardDark else Color.White
    val subCardBg = if (isDark) CardDarkElevated else SurfaceContainerLow
    val borderCol = if (isDark) BorderDark else BorderLight
    val textPrimary = MaterialTheme.colorScheme.onBackground
    val textSecondary = if (isDark) TextSecondary else TextSecondaryLight
    val textTertiary = if (isDark) TextTertiary else TextTertiaryLight

    val currentProduct by viewModel.currentProduct.collectAsState()
    val movements by viewModel.stockMovements.collectAsState()
    val priceHistory by viewModel.getPriceHistory(kodeBarang).collectAsState(initial = emptyList())
    val bomState by viewModel.getProductBomFlow(kodeBarang).collectAsState(initial = null)

    // Lookup data for edit dialog dropdowns
    val materialOptions by viewModel.materialLookups.collectAsState()
    val warnaOptions by viewModel.warnaLookups.collectAsState()
    val bottomTypeOptions by viewModel.bottomTypeLookups.collectAsState()
    val merkOptions by viewModel.merkLookups.collectAsState()
    val ukuranOptions by viewModel.ukuranLookups.collectAsState()
    val modelOptions by viewModel.modelLookups.collectAsState()
    val kategoriOptions by viewModel.kategoriLookups.collectAsState()

    var showEditDialog by remember { mutableStateOf(false) }
    var showDeleteConfirm by remember { mutableStateOf(false) }
    var showQuickPriceDialog by remember { mutableStateOf(false) }
    var showBomDialog by remember { mutableStateOf(false) }

    LaunchedEffect(kodeBarang) {
        viewModel.loadProductDetail(kodeBarang)
    }

    Scaffold(
        topBar = {
            IndopackTopBar(
                title = "Detail Kemasan",
                subtitle = kodeBarang,
                onBackClick = { navController.popBackStack() },
                actions = {
                    IconButton(onClick = { showQuickPriceDialog = true }) {
                        Icon(Icons.Default.PriceChange, contentDescription = "Ubah Harga", tint = ApexRed)
                    }
                    IconButton(onClick = { showEditDialog = true }) {
                        Icon(Icons.Default.Edit, contentDescription = "Edit", tint = textPrimary)
                    }
                    IconButton(onClick = { showDeleteConfirm = true }) {
                        Icon(Icons.Default.Delete, contentDescription = "Hapus", tint = ApexRed)
                    }
                }
            )
        },
        containerColor = bgPage
    ) { padding ->
        val product = currentProduct
        if (product == null) {
            Box(
                modifier = Modifier
                    .fillMaxSize()
                    .padding(padding),
                contentAlignment = Alignment.Center
            ) {
                CircularProgressIndicator(color = ApexRed)
            }
        } else {
            LazyColumn(
                modifier = Modifier
                    .fillMaxSize()
                    .padding(padding)
                    .padding(horizontal = 16.dp),
                verticalArrangement = Arrangement.spacedBy(16.dp),
                contentPadding = PaddingValues(vertical = 16.dp)
            ) {
                // Main Header Card
                item {
                    Card(
                        modifier = Modifier.fillMaxWidth(),
                        shape = RoundedCornerShape(12.dp),
                        colors = CardDefaults.cardColors(containerColor = cardBg),
                        border = CardDefaults.outlinedCardBorder().copy(brush = androidx.compose.ui.graphics.SolidColor(borderCol))
                    ) {
                        Column(modifier = Modifier.padding(16.dp)) {
                            Row(
                                modifier = Modifier.fillMaxWidth(),
                                horizontalArrangement = Arrangement.SpaceBetween,
                                verticalAlignment = Alignment.CenterVertically
                            ) {
                                Text(
                                    text = product.kodeBarang,
                                    style = MaterialTheme.typography.titleMedium.copy(
                                        fontWeight = FontWeight.Bold,
                                        fontFamily = FontFamily.Monospace,
                                        color = ApexRed
                                    )
                                )
                                StatusBadge(status = product.kategori)
                            }
                            Spacer(modifier = Modifier.height(6.dp))
                            Text(
                                text = product.namaBarang,
                                style = MaterialTheme.typography.headlineSmall.copy(
                                    fontWeight = FontWeight.Bold,
                                    color = textPrimary
                                )
                            )
                            Spacer(modifier = Modifier.height(16.dp))
                            HorizontalDivider(color = borderCol, thickness = 0.8.dp)
                            Spacer(modifier = Modifier.height(16.dp))

                            val hBeli = product.hargaBeli
                            val hJual = product.hargaJual.takeIf { it > 0 } ?: product.harga
                            val margin = hJual - hBeli

                            Row(
                                modifier = Modifier.fillMaxWidth(),
                                horizontalArrangement = Arrangement.SpaceBetween
                            ) {
                                Column {
                                    Text("Harga Beli (Modal)", style = MaterialTheme.typography.bodySmall.copy(color = textSecondary))
                                    Text(
                                        text = "${Formatters.formatRupiah(hBeli)} / ${product.unit}",
                                        style = MaterialTheme.typography.titleMedium.copy(fontWeight = FontWeight.Bold, color = textPrimary, fontFamily = JetBrainsMono)
                                    )
                                }
                                Column(horizontalAlignment = Alignment.End) {
                                    Text("Harga Jual (Customer)", style = MaterialTheme.typography.bodySmall.copy(color = textSecondary))
                                    Text(
                                        text = "${Formatters.formatRupiah(hJual)} / ${product.unit}",
                                        style = MaterialTheme.typography.titleMedium.copy(fontWeight = FontWeight.Bold, color = StitchPrimary, fontFamily = JetBrainsMono)
                                    )
                                }
                            }

                            Spacer(modifier = Modifier.height(10.dp))

                            Row(
                                modifier = Modifier.fillMaxWidth(),
                                horizontalArrangement = Arrangement.SpaceBetween,
                                verticalAlignment = Alignment.CenterVertically
                            ) {
                                Surface(
                                    shape = RoundedCornerShape(6.dp),
                                    color = if (margin >= 0) BadgeSuccessBg else BadgeRedBg
                                ) {
                                    Text(
                                        text = "Margin: ${Formatters.formatRupiah(margin)} / ${product.unit}",
                                        fontSize = 11.sp,
                                        fontWeight = FontWeight.Bold,
                                        fontFamily = JetBrainsMono,
                                        color = if (margin >= 0) BadgeSuccessText else BadgeRedText,
                                        modifier = Modifier.padding(horizontal = 8.dp, vertical = 4.dp)
                                    )
                                }
                                Column(horizontalAlignment = Alignment.End) {
                                    Text("Stok Fisik Tersedia", style = MaterialTheme.typography.bodySmall.copy(color = textSecondary))
                                    Text(
                                        text = "${Formatters.formatNumber(product.stockQty)} ${product.unit}",
                                        style = MaterialTheme.typography.titleLarge.copy(
                                            fontWeight = FontWeight.Bold,
                                            fontFamily = JetBrainsMono,
                                            color = if (product.stockQty > 1000) AccentEmerald else AccentAmber
                                        )
                                    )
                                }
                            }

                            if (product.isHargaBeliEstimasi || product.hargaBeli <= 0.0 || (product.hargaJual > 0 && product.hargaBeli == product.hargaJual)) {
                                Spacer(modifier = Modifier.height(12.dp))
                                Surface(
                                    shape = RoundedCornerShape(8.dp),
                                    color = ApexRedContainer.copy(alpha = 0.5f),
                                    modifier = Modifier.fillMaxWidth()
                                ) {
                                    Row(
                                        modifier = Modifier.padding(horizontal = 10.dp, vertical = 6.dp),
                                        verticalAlignment = Alignment.CenterVertically
                                    ) {
                                        Icon(
                                            Icons.Default.Warning,
                                            contentDescription = null,
                                            tint = ApexRed,
                                            modifier = Modifier.size(16.dp)
                                        )
                                        Spacer(modifier = Modifier.width(6.dp))
                                        Text(
                                            text = "⚠️ Harga Beli estimasi, verifikasi manual",
                                            fontSize = 11.sp,
                                            fontWeight = FontWeight.Bold,
                                            color = ApexRedDark
                                        )
                                    }
                                }
                            }
                        }
                    }
                }

                // Bill of Materials (BOM) & HPP Modular Card
                item {
                    val bom = bomState
                    val hJual = product.hargaJual.takeIf { it > 0 } ?: product.harga
                    val effectiveHpp = bom?.totalHpp ?: product.hargaBeli
                    val marginPcs = hJual - effectiveHpp
                    val marginDus = marginPcs * product.uomDusToPcs
                    val marginPct = if (hJual > 0) (marginPcs / hJual) * 100 else 0.0
                    val isMarginKritis = hJual > 0 && marginPct < 15.0

                    Card(
                        modifier = Modifier.fillMaxWidth(),
                        shape = RoundedCornerShape(12.dp),
                        colors = CardDefaults.cardColors(containerColor = cardBg),
                        border = CardDefaults.outlinedCardBorder().copy(brush = androidx.compose.ui.graphics.SolidColor(borderCol))
                    ) {
                        Column(modifier = Modifier.padding(16.dp)) {
                            Row(
                                modifier = Modifier.fillMaxWidth(),
                                horizontalArrangement = Arrangement.SpaceBetween,
                                verticalAlignment = Alignment.CenterVertically
                            ) {
                                Row(verticalAlignment = Alignment.CenterVertically) {
                                    Icon(
                                        Icons.Default.Layers,
                                        contentDescription = null,
                                        tint = ApexRed,
                                        modifier = Modifier.size(20.dp)
                                    )
                                    Spacer(modifier = Modifier.width(8.dp))
                                    Text(
                                        text = "RINCIAN HPP & BIAYA PRODUKSI (BOM)",
                                        style = MaterialTheme.typography.labelSmall.copy(
                                            color = textSecondary,
                                            fontWeight = FontWeight.Bold,
                                            letterSpacing = 0.5.sp
                                        )
                                    )
                                }
                            }

                            Spacer(modifier = Modifier.height(12.dp))

                            // Rincian 5 Pilar Biaya Standar + Pilar Tambahan Kustom
                            SpecRow("1. Modal Cup / Polos", "${Formatters.formatRupiah(bom?.modalCup ?: product.hargaBeli)} / ${product.unit}", textSecondary, textPrimary, borderCol)
                            SpecRow("2. Modal Tutup", "${Formatters.formatRupiah(bom?.modalTutup ?: 0.0)} / ${product.unit}", textSecondary, textPrimary, borderCol)
                            SpecRow("3. Modal Sablon / Tinta", "${Formatters.formatRupiah(bom?.modalSablon ?: 0.0)} / ${product.unit}", textSecondary, textPrimary, borderCol)
                            SpecRow("4. Fee Marketing", "${Formatters.formatRupiah(bom?.feeMarketing ?: 0.0)} / ${product.unit}", textSecondary, textPrimary, borderCol)
                            SpecRow("5. Estimasi Ongkir Pabrik", "${Formatters.formatRupiah(bom?.ongkirEst ?: 0.0)} / ${product.unit}", textSecondary, textPrimary, borderCol)

                            val parsedBomData = remember(bom?.catatan) {
                                com.gudangku.admin.utils.BomPillarHelper.parseCustomPillars(bom?.catatan)
                            }
                            parsedBomData.second.forEachIndexed { idx, pillar ->
                                SpecRow("${6 + idx}. ${pillar.name}", "${Formatters.formatRupiah(pillar.amount)} / ${product.unit}", textSecondary, textPrimary, borderCol)
                            }

                            if ((bom?.diskon ?: 0.0) > 0.0) {
                                SpecRow("Diskon / Potongan", "-${Formatters.formatRupiah(bom!!.diskon)} / ${product.unit}", textSecondary, AccentEmerald, borderCol)
                            }

                            Spacer(modifier = Modifier.height(10.dp))
                            HorizontalDivider(color = borderCol, thickness = 0.8.dp)
                            Spacer(modifier = Modifier.height(10.dp))

                            // Total HPP & Margin
                            Row(
                                modifier = Modifier.fillMaxWidth(),
                                horizontalArrangement = Arrangement.SpaceBetween
                            ) {
                                Column {
                                    Text("Total HPP / Pcs", style = MaterialTheme.typography.bodySmall.copy(color = textSecondary))
                                    Text(
                                        text = "${Formatters.formatRupiah(effectiveHpp)} / ${product.unit}",
                                        style = MaterialTheme.typography.titleMedium.copy(fontWeight = FontWeight.Bold, color = textPrimary, fontFamily = JetBrainsMono)
                                    )
                                }
                                Column(horizontalAlignment = Alignment.End) {
                                    Text("HPP / Dus (${Formatters.formatNumber(product.uomDusToPcs)} pcs)", style = MaterialTheme.typography.bodySmall.copy(color = textSecondary))
                                    Text(
                                        text = Formatters.formatRupiah(effectiveHpp * product.uomDusToPcs),
                                        style = MaterialTheme.typography.titleMedium.copy(fontWeight = FontWeight.Bold, color = textPrimary, fontFamily = JetBrainsMono)
                                    )
                                }
                            }

                            Spacer(modifier = Modifier.height(8.dp))

                            Row(
                                modifier = Modifier.fillMaxWidth(),
                                horizontalArrangement = Arrangement.SpaceBetween,
                                verticalAlignment = Alignment.CenterVertically
                            ) {
                                Column {
                                    Text("Laba Kotor (Gross Margin)", style = MaterialTheme.typography.bodySmall.copy(color = textSecondary))
                                    Text(
                                        text = "${Formatters.formatRupiah(marginPcs)}/pcs (${Formatters.formatRupiah(marginDus)}/dus)",
                                        style = MaterialTheme.typography.bodyMedium.copy(
                                            fontWeight = FontWeight.Bold,
                                            fontFamily = JetBrainsMono,
                                            color = if (marginPcs >= 0) AccentEmerald else ApexRed
                                        )
                                    )
                                }
                                Surface(
                                    shape = RoundedCornerShape(6.dp),
                                    color = if (isMarginKritis) BadgeRedBg else if (marginPct >= 20.0) BadgeSuccessBg else BadgeAmberBg
                                ) {
                                    Text(
                                        text = "${String.format(java.util.Locale.US, "%.1f", marginPct)}% Margin",
                                        fontSize = 11.sp,
                                        fontWeight = FontWeight.Bold,
                                        fontFamily = JetBrainsMono,
                                        color = if (isMarginKritis) BadgeRedText else if (marginPct >= 20.0) BadgeSuccessText else BadgeAmberText,
                                        modifier = Modifier.padding(horizontal = 8.dp, vertical = 4.dp)
                                    )
                                }
                            }

                            if (isMarginKritis) {
                                Spacer(modifier = Modifier.height(10.dp))
                                Surface(
                                    shape = RoundedCornerShape(8.dp),
                                    color = ApexRedContainer.copy(alpha = 0.6f),
                                    modifier = Modifier.fillMaxWidth()
                                ) {
                                    Row(
                                        modifier = Modifier.padding(10.dp),
                                        verticalAlignment = Alignment.CenterVertically
                                    ) {
                                        Icon(
                                            Icons.Default.Warning,
                                            contentDescription = null,
                                            tint = ApexRed,
                                            modifier = Modifier.size(16.dp)
                                        )
                                        Spacer(modifier = Modifier.width(6.dp))
                                        Text(
                                            text = "⚠️ Margin Kritis (< 15%)! Hati-hati ongkir kirim atau fee marketing bisa mengakibatkan tekor.",
                                            fontSize = 11.sp,
                                            fontWeight = FontWeight.Bold,
                                            color = ApexRedDark
                                        )
                                    }
                                }
                            }

                            Spacer(modifier = Modifier.height(12.dp))

                            OutlinedButton(
                                onClick = { showBomDialog = true },
                                modifier = Modifier.fillMaxWidth(),
                                shape = RoundedCornerShape(8.dp),
                                colors = ButtonDefaults.outlinedButtonColors(contentColor = ApexRed),
                                border = androidx.compose.foundation.BorderStroke(1.dp, ApexRed.copy(alpha = 0.5f))
                            ) {
                                Icon(Icons.Default.Tune, contentDescription = null, modifier = Modifier.size(16.dp))
                                Spacer(modifier = Modifier.width(8.dp))
                                Text(
                                    text = if (bom != null) "Edit Rincian HPP / Komposisi Biaya" else "Atur Rincian HPP / Komposisi Biaya",
                                    fontSize = 12.sp,
                                    fontWeight = FontWeight.Bold
                                )
                            }
                        }
                    }
                }

                // Specification Grid Card
                item {
                    Card(
                        modifier = Modifier.fillMaxWidth(),
                        shape = RoundedCornerShape(12.dp),
                        colors = CardDefaults.cardColors(containerColor = cardBg),
                        border = CardDefaults.outlinedCardBorder().copy(brush = androidx.compose.ui.graphics.SolidColor(borderCol))
                    ) {
                        Column(modifier = Modifier.padding(16.dp)) {
                            Text(
                                text = "SPESIFIKASI PRODUK LENGKAP",
                                style = MaterialTheme.typography.labelSmall.copy(
                                    color = textSecondary,
                                    fontWeight = FontWeight.Bold,
                                    letterSpacing = 1.sp
                                )
                            )
                            Spacer(modifier = Modifier.height(12.dp))

                            SpecRow("Merk Kemasan", product.merk, textSecondary, textPrimary, borderCol)
                            SpecRow("Material / Bahan", product.material, textSecondary, textPrimary, borderCol)
                            SpecRow("Bottom Type", product.bottomType, textSecondary, textPrimary, borderCol)
                            SpecRow("Model Cetakan", product.model, textSecondary, textPrimary, borderCol)
                            SpecRow("Ukuran Volume", product.ukuran, textSecondary, textPrimary, borderCol)
                            SpecRow("Warna / Finishing", product.warna, textSecondary, textPrimary, borderCol)
                            SpecRow("Satuan Unit", product.unit, textSecondary, textPrimary, borderCol)
                        }
                    }
                }

                // Banding harga supplier untuk jenis cup yang sama (harga + ongkir PO per pcs, reject)
                item {
                    var banding by remember(kodeBarang) { mutableStateOf<List<com.gudangku.admin.data.repository.HargaSupplierBarang>>(emptyList()) }
                    LaunchedEffect(kodeBarang) { banding = viewModel.bandingHargaSupplier(kodeBarang) }
                    Card(
                        modifier = Modifier.fillMaxWidth(),
                        shape = RoundedCornerShape(12.dp),
                        colors = CardDefaults.cardColors(containerColor = cardBg),
                        border = CardDefaults.outlinedCardBorder().copy(brush = androidx.compose.ui.graphics.SolidColor(borderCol))
                    ) {
                        Column(modifier = Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                            Text(
                                text = "BANDING SUPPLIER",
                                style = MaterialTheme.typography.labelSmall.copy(color = textSecondary, fontWeight = FontWeight.Bold, letterSpacing = 1.sp)
                            )
                            if (banding.isEmpty()) {
                                Text("Belum ada harga dari supplier untuk jenis barang ini.", fontSize = 12.sp, color = textSecondary)
                            }
                            banding.forEachIndexed { i, h ->
                                Row(verticalAlignment = Alignment.CenterVertically) {
                                    Column(modifier = Modifier.weight(1f)) {
                                        Text(
                                            h.supplier + if (h.kodeBarang == kodeBarang) " (barang ini)" else "",
                                            fontSize = 13.sp,
                                            fontWeight = FontWeight.SemiBold,
                                            color = textPrimary
                                        )
                                        Text(
                                            listOfNotNull(
                                                h.kodeBarang,
                                                h.tanggal,
                                                "beli ${Formatters.formatRupiah(h.hargaBeli)}",
                                                h.ongkirPerPcs.takeIf { it > 0 }?.let { "ongkir ${Formatters.formatRupiah(it)}/pcs" },
                                                h.rejectPersen?.let { String.format(java.util.Locale("id", "ID"), "reject %.1f%%", it) }
                                            ).joinToString(" · "),
                                            fontSize = 11.sp,
                                            color = textSecondary
                                        )
                                    }
                                    Column(horizontalAlignment = Alignment.End) {
                                        Text(Formatters.formatRupiah(h.hargaSampaiGudang), fontSize = 13.sp, fontWeight = FontWeight.Bold, color = textPrimary)
                                        if (i == 0 && banding.size > 1) {
                                            Text("✓ termurah sampai gudang", fontSize = 10.sp, color = Color(0xFF059669), fontWeight = FontWeight.Bold)
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                // Riwayat Perubahan Harga Header
                item {
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.SpaceBetween,
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Text(
                            text = "RIWAYAT PERUBAHAN HARGA",
                            style = MaterialTheme.typography.labelSmall.copy(
                                color = textSecondary,
                                fontWeight = FontWeight.Bold,
                                letterSpacing = 1.sp
                            )
                        )
                        Text(
                            text = "${priceHistory.size} Perubahan",
                            style = MaterialTheme.typography.bodySmall.copy(color = textTertiary)
                        )
                    }
                }

                if (priceHistory.isEmpty()) {
                    item {
                        Card(
                            modifier = Modifier.fillMaxWidth(),
                            shape = RoundedCornerShape(12.dp),
                            colors = CardDefaults.cardColors(containerColor = cardBg),
                            border = CardDefaults.outlinedCardBorder().copy(brush = androidx.compose.ui.graphics.SolidColor(borderCol))
                        ) {
                            Text(
                                text = "Belum ada riwayat perubahan harga untuk barang ini.",
                                style = MaterialTheme.typography.bodySmall.copy(color = textTertiary),
                                modifier = Modifier.padding(14.dp)
                            )
                        }
                    }
                } else {
                    items(priceHistory, key = { it.id }) { history ->
                        val isBeli = history.jenis == "BELI"
                        val diff = history.hargaBaru - history.hargaLama
                        val pct = if (history.hargaLama > 0) (diff / history.hargaLama) * 100 else 0.0
                        val sign = if (diff >= 0) "+" else ""

                        Card(
                            modifier = Modifier.fillMaxWidth(),
                            shape = RoundedCornerShape(10.dp),
                            colors = CardDefaults.cardColors(containerColor = cardBg),
                            border = CardDefaults.outlinedCardBorder().copy(brush = androidx.compose.ui.graphics.SolidColor(borderCol))
                        ) {
                            Row(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .padding(12.dp),
                                horizontalArrangement = Arrangement.SpaceBetween,
                                verticalAlignment = Alignment.CenterVertically
                            ) {
                                Column {
                                    Row(
                                        verticalAlignment = Alignment.CenterVertically,
                                        horizontalArrangement = Arrangement.spacedBy(6.dp)
                                    ) {
                                        Surface(
                                            shape = RoundedCornerShape(4.dp),
                                            color = if (isBeli) StitchTertiaryContainer else ApexRedContainer
                                        ) {
                                            Text(
                                                text = "HARGA ${history.jenis}",
                                                fontSize = 9.sp,
                                                fontWeight = FontWeight.Bold,
                                                color = if (isBeli) Color(0xFF0F766E) else ApexRedDark,
                                                modifier = Modifier.padding(horizontal = 6.dp, vertical = 2.dp)
                                            )
                                        }
                                        Surface(
                                            shape = RoundedCornerShape(4.dp),
                                            color = subCardBg
                                        ) {
                                            Text(
                                                text = "via ${history.sumber}",
                                                fontSize = 9.sp,
                                                fontWeight = FontWeight.Medium,
                                                color = textSecondary,
                                                modifier = Modifier.padding(horizontal = 4.dp, vertical = 2.dp)
                                            )
                                        }
                                    }
                                    Spacer(modifier = Modifier.height(4.dp))
                                    Text(
                                        text = "${Formatters.formatRupiah(history.hargaLama)} → ${Formatters.formatRupiah(history.hargaBaru)}",
                                        fontSize = 12.sp,
                                        fontWeight = FontWeight.Bold,
                                        color = textPrimary
                                    )
                                }

                                Column(horizontalAlignment = Alignment.End) {
                                    Text(
                                        text = "$sign${String.format(java.util.Locale.US, "%.1f", pct)}%",
                                        fontSize = 11.sp,
                                        fontWeight = FontWeight.Bold,
                                        color = if (diff > 0) (if (isBeli) ApexRed else Color(0xFF10B981)) else (if (isBeli) Color(0xFF10B981) else ApexRed)
                                    )
                                    Text(
                                        text = history.tanggal,
                                        fontSize = 10.sp,
                                        color = textTertiary
                                    )
                                }
                            }
                        }
                    }
                }

                // Kartu Stok Header
                item {
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.SpaceBetween,
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Text(
                            text = "KARTU STOK / AUDIT MUTASI",
                            style = MaterialTheme.typography.labelSmall.copy(
                                color = textSecondary,
                                fontWeight = FontWeight.Bold,
                                letterSpacing = 1.sp
                            )
                        )
                        Text(
                            text = "${movements.size} Transaksi",
                            style = MaterialTheme.typography.bodySmall.copy(color = textTertiary)
                        )
                    }
                }

                if (movements.isEmpty()) {
                    item {
                        Card(
                            modifier = Modifier.fillMaxWidth(),
                            shape = RoundedCornerShape(12.dp),
                            colors = CardDefaults.cardColors(containerColor = cardBg),
                            border = CardDefaults.outlinedCardBorder().copy(brush = androidx.compose.ui.graphics.SolidColor(borderCol))
                        ) {
                            Text(
                                text = "Belum ada riwayat mutasi stok untuk barang ini.",
                                style = MaterialTheme.typography.bodySmall.copy(color = textTertiary),
                                modifier = Modifier.padding(16.dp)
                            )
                        }
                    }
                } else {
                    items(movements) { mov ->
                        MovementItemRow(
                            movement = mov,
                            cardBg = cardBg,
                            borderCol = borderCol,
                            textPrimary = textPrimary,
                            textSecondary = textSecondary,
                            textTertiary = textTertiary
                        )
                    }
                }
            }
        }

        if (showEditDialog && currentProduct != null) {
            ProductFormDialog(
                productToEdit = currentProduct,
                materialOptions = materialOptions,
                warnaOptions = warnaOptions,
                bottomTypeOptions = bottomTypeOptions,
                merkOptions = merkOptions,
                ukuranOptions = ukuranOptions,
                modelOptions = modelOptions,
                kategoriOptions = kategoriOptions,
                onSaveLookup = { kat, nama, onDone -> viewModel.saveLookup(kat, nama, onDone) },
                onGenerateNextModel = { mat, uk, kat -> viewModel.generateNextModelNumber(mat, uk, kat) },
                onDismiss = { showEditDialog = false },
                onSave = { updated, isNew ->
                    viewModel.saveProduct(updated, isNew) {
                        showEditDialog = false
                    }
                }
            )
        }

        if (showDeleteConfirm && currentProduct != null) {
            AlertDialog(
                onDismissRequest = { showDeleteConfirm = false },
                title = { Text("Hapus Barang?", color = textPrimary) },
                text = { Text("${currentProduct!!.kodeBarang} (${currentProduct!!.namaBarang}) akan dihapus. Kalau sudah punya riwayat stok atau pesanan, barang diarsip saja supaya riwayatnya tetap utuh.", color = textSecondary) },
                confirmButton = {
                    Button(
                        onClick = {
                            viewModel.deleteProduct(currentProduct!!) {
                                showDeleteConfirm = false
                                navController.popBackStack()
                            }
                        },
                        colors = ButtonDefaults.buttonColors(containerColor = ApexRed)
                    ) {
                        Text("Hapus", color = Color.White)
                    }
                },
                dismissButton = {
                    TextButton(onClick = { showDeleteConfirm = false }) {
                        Text("Batal", color = textSecondary)
                    }
                },
                containerColor = cardBg
            )
        }

        if (showQuickPriceDialog && currentProduct != null) {
            QuickPriceUpdateDialog(
                product = currentProduct!!,
                viewModel = viewModel,
                cardBg = cardBg,
                subCardBg = subCardBg,
                borderCol = borderCol,
                textPrimary = textPrimary,
                textSecondary = textSecondary,
                onDismiss = { showQuickPriceDialog = false },
                onSuccess = {
                    showQuickPriceDialog = false
                    viewModel.loadProductDetail(kodeBarang)
                }
            )
        }

        if (showBomDialog && currentProduct != null) {
            BomEditorDialog(
                product = currentProduct!!,
                currentBom = bomState,
                viewModel = viewModel,
                cardBg = cardBg,
                subCardBg = subCardBg,
                borderCol = borderCol,
                textPrimary = textPrimary,
                textSecondary = textSecondary,
                onDismiss = { showBomDialog = false },
                onSuccess = {
                    showBomDialog = false
                    viewModel.loadProductDetail(kodeBarang)
                }
            )
        }
    }
}

@Composable
fun SpecRow(label: String, value: String, textSecondary: Color, textPrimary: Color, borderCol: Color) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .padding(vertical = 6.dp),
        horizontalArrangement = Arrangement.SpaceBetween
    ) {
        Text(label, style = MaterialTheme.typography.bodyMedium.copy(color = textSecondary))
        Text(value, style = MaterialTheme.typography.bodyMedium.copy(fontWeight = FontWeight.SemiBold, color = textPrimary))
    }
    HorizontalDivider(color = borderCol.copy(alpha = 0.4f), thickness = 0.5.dp)
}

@Composable
fun MovementItemRow(
    movement: StockMovementEntity,
    cardBg: Color,
    borderCol: Color,
    textPrimary: Color,
    textSecondary: Color,
    textTertiary: Color
) {
    val isMasuk = movement.tipe.uppercase() == "MASUK"
    Card(
        modifier = Modifier.fillMaxWidth(),
        shape = RoundedCornerShape(10.dp),
        colors = CardDefaults.cardColors(containerColor = cardBg),
        border = CardDefaults.outlinedCardBorder().copy(brush = androidx.compose.ui.graphics.SolidColor(borderCol))
    ) {
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(12.dp),
            horizontalArrangement = Arrangement.SpaceBetween,
            verticalAlignment = Alignment.CenterVertically
        ) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Box(
                    modifier = Modifier
                        .size(36.dp)
                        .clip(RoundedCornerShape(8.dp))
                        .background(if (isMasuk) BadgeSuccessBg else BadgeRedBg),
                    contentAlignment = Alignment.Center
                ) {
                    Icon(
                        imageVector = if (isMasuk) Icons.Default.ArrowDownward else Icons.Default.ArrowUpward,
                        contentDescription = null,
                        tint = if (isMasuk) BadgeSuccessText else BadgeRedText,
                        modifier = Modifier.size(18.dp)
                    )
                }
                Spacer(modifier = Modifier.width(12.dp))
                Column {
                    Text(
                        text = movement.referensi,
                        style = MaterialTheme.typography.bodyMedium.copy(
                            fontWeight = FontWeight.Bold,
                            color = textPrimary
                        )
                    )
                    Text(
                        text = movement.tanggal,
                        style = MaterialTheme.typography.bodySmall.copy(color = textTertiary, fontSize = 11.sp)
                    )
                }
            }

            Column(horizontalAlignment = Alignment.End) {
                Text(
                    text = "${if (isMasuk) "+" else "-"}${Formatters.formatNumber(movement.qty)} PCS",
                    style = MaterialTheme.typography.bodyMedium.copy(
                        fontWeight = FontWeight.Bold,
                        color = if (isMasuk) AccentEmerald else ApexRed
                    )
                )
                Text(
                    text = "Saldo: ${Formatters.formatNumber(movement.saldoSetelah)} PCS",
                    style = MaterialTheme.typography.bodySmall.copy(color = textSecondary, fontSize = 11.sp)
                )
            }
        }
    }
}
