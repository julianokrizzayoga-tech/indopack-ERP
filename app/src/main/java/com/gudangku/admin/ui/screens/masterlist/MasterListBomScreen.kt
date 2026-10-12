package com.gudangku.admin.ui.screens.masterlist

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import kotlinx.coroutines.launch
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.platform.LocalContext
import android.widget.Toast
import android.net.Uri
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import com.gudangku.admin.utils.ExcelService
import com.gudangku.admin.utils.PriceUpdateItemPreview
import com.gudangku.admin.utils.PriceUpdateParseResult
import com.gudangku.admin.ui.screens.stock.ExcelPriceUpdatePreviewDialog
import com.gudangku.admin.ui.screens.stock.StockViewModel
import androidx.lifecycle.viewmodel.compose.viewModel
import androidx.navigation.NavController
import com.gudangku.admin.ui.components.IndopackTopBar
import com.gudangku.admin.ui.theme.*
import com.gudangku.admin.utils.BomPillarHelper
import com.gudangku.admin.utils.Formatters
import java.text.NumberFormat
import java.util.Locale

data class BomItemModel(
    val id: String,
    val name: String,
    val size: String,
    val defaultSellingPrice: Double,
    val modalCup: Double,
    val modalTutup: Double,
    val modalSablon: Double,
    val marketingFee: Double,
    val ongkirAlokasi: Double,
    val diskon: Double,
    val initialCustomPillars: List<BomPillarHelper.CustomPillar> = emptyList()
)

private val SAMPLE_BOM_PRODUCTS = listOf(
    BomItemModel(
        id = "BOM-001",
        name = "Cup Oval 16oz (7gr) + Tutup Dome + Sablon 1W",
        size = "16oz (7gr)",
        defaultSellingPrice = 1250.0,
        modalCup = 539.0,
        modalTutup = 325.0,
        modalSablon = 100.0,
        marketingFee = 25.0,
        ongkirAlokasi = 15.0,
        diskon = 0.0,
        initialCustomPillars = listOf(
            BomPillarHelper.CustomPillar("Dus Master / Karton Box", 35.0),
            BomPillarHelper.CustomPillar("Plastik Packing / Seal", 12.0)
        )
    ),
    BomItemModel(
        id = "BOM-002",
        name = "Cup Datar 14oz (6.5gr) + Tutup Strawless + Sablon 2W",
        size = "14oz (6.5gr)",
        defaultSellingPrice = 1150.0,
        modalCup = 490.0,
        modalTutup = 280.0,
        modalSablon = 160.0,
        marketingFee = 20.0,
        ongkirAlokasi = 15.0,
        diskon = 0.0
    ),
    BomItemModel(
        id = "BOM-003",
        name = "Cup Slim 22oz (8.5gr) + Tutup Flat + Sablon 1W",
        size = "22oz (8.5gr)",
        defaultSellingPrice = 1450.0,
        modalCup = 680.0,
        modalTutup = 340.0,
        modalSablon = 110.0,
        marketingFee = 30.0,
        ongkirAlokasi = 20.0,
        diskon = 0.0
    )
)

private fun formatRupiah(amount: Double): String {
    val formatter = NumberFormat.getNumberInstance(Locale("id", "ID"))
    return "Rp " + formatter.format(amount.toLong())
}

@Composable
fun MasterListBomScreen(
    navController: NavController,
    onNavigateBack: () -> Unit = { navController.popBackStack() },
    onExportExcel: () -> Unit = {}
) {
    val isDark = MaterialTheme.colorScheme.background.red < 0.5f

    // Stitch Design System Tokens
    val bgPage = if (isDark) BgDark else StitchNeutralBg
    val cardBg = if (isDark) CardDark else StitchSurface
    val cardElevatedBg = if (isDark) CardDarkElevated else SurfaceContainerLow
    val borderCol = if (isDark) BorderDark else BorderLight
    val textPrimary = if (isDark) TextPrimary else TextPrimaryLight
    val textSecondary = if (isDark) TextSecondary else TextSecondaryLight

    val context = LocalContext.current
    val coroutineScope = rememberCoroutineScope()
    val stockViewModel: StockViewModel = viewModel()
    var priceUpdateParseResult by remember { mutableStateOf<PriceUpdateParseResult?>(null) }
    var showPriceUpdatePreviewDialog by remember { mutableStateOf(false) }

    val importPriceExcelLauncher = rememberLauncherForActivityResult(
        contract = ActivityResultContracts.OpenDocument()
    ) { uri: Uri? ->
        if (uri != null) {
            stockViewModel.parsePriceUpdateExcel(
                uri = uri,
                onParsed = {
                    showPriceUpdatePreviewDialog = true
                },
                onError = { errMsg ->
                    Toast.makeText(context, errMsg, Toast.LENGTH_LONG).show()
                }
            )
        }
    }
    val repository = (context.applicationContext as? com.gudangku.admin.GudangKuApp)?.repository
    var selectedIndex by remember { mutableStateOf(0) }
    var expandedDropdown by remember { mutableStateOf(false) }

    val currentProduct = SAMPLE_BOM_PRODUCTS.getOrElse(selectedIndex) { SAMPLE_BOM_PRODUCTS[0] }

    // State Pilar Biaya Kustom Dinamis
    val customPillars = remember(selectedIndex) {
        mutableStateListOf<BomPillarHelper.CustomPillar>().apply {
            addAll(currentProduct.initialCustomPillars)
        }
    }
    var showAddPillarDialog by remember { mutableStateOf(false) }
    var newPillarCategoryName by remember { mutableStateOf("") }
    var newPillarAmountStr by remember { mutableStateOf("") }

    // State 6 Pilar Input Biaya
    var hargaJualStr by remember(selectedIndex) { mutableStateOf(Formatters.formatInputRibuan(currentProduct.defaultSellingPrice.toInt().toString())) }
    var modalCupStr by remember(selectedIndex) { mutableStateOf(Formatters.formatInputRibuan(currentProduct.modalCup.toInt().toString())) }
    var modalTutupStr by remember(selectedIndex) { mutableStateOf(Formatters.formatInputRibuan(currentProduct.modalTutup.toInt().toString())) }
    var modalSablonStr by remember(selectedIndex) { mutableStateOf(Formatters.formatInputRibuan(currentProduct.modalSablon.toInt().toString())) }
    var marketingStr by remember(selectedIndex) { mutableStateOf(Formatters.formatInputRibuan(currentProduct.marketingFee.toInt().toString())) }
    var ongkirStr by remember(selectedIndex) { mutableStateOf(Formatters.formatInputRibuan(currentProduct.ongkirAlokasi.toInt().toString())) }
    var diskonStr by remember(selectedIndex) { mutableStateOf(Formatters.formatInputRibuan(currentProduct.diskon.toInt().toString())) }

    // Batch Volume
    var batchQty by remember { mutableStateOf(1000) }

    // Kalkulasi Real-time
    val hargaJual = Formatters.parseInputRibuan(hargaJualStr)
    val modalCup = Formatters.parseInputRibuan(modalCupStr)
    val modalTutup = Formatters.parseInputRibuan(modalTutupStr)
    val modalSablon = Formatters.parseInputRibuan(modalSablonStr)
    val marketingFee = Formatters.parseInputRibuan(marketingStr)
    val ongkir = Formatters.parseInputRibuan(ongkirStr)
    val diskon = Formatters.parseInputRibuan(diskonStr)
    val customPillarsTotal = customPillars.sumOf { it.amount }

    val totalHppPerPcs = (modalCup + modalTutup + modalSablon + marketingFee + ongkir + customPillarsTotal) - diskon
    val profitPerPcs = hargaJual - totalHppPerPcs
    val marginPercent = if (hargaJual > 0) (profitPerPcs / hargaJual) * 100.0 else 0.0

    val totalOmsetBatch = hargaJual * batchQty
    val totalModalBatch = totalHppPerPcs * batchQty
    val totalProfitBatch = profitPerPcs * batchQty

    // Status Margin
    val isCriticalMargin = marginPercent < 15.0
    val isModerateMargin = marginPercent in 15.0..22.0
    val statusColor = when {
        isCriticalMargin -> AccentRed
        isModerateMargin -> AccentAmber
        else -> StitchTertiary
    }

    Scaffold(
        topBar = {
            IndopackTopBar(
                title = "MasterList BOM & HPP",
                onBackClick = onNavigateBack,
                actions = {
                    Row(
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(6.dp),
                        modifier = Modifier.padding(end = 8.dp)
                    ) {
                        // Tombol Import Excel MasterList
                        Surface(
                            shape = RoundedCornerShape(8.dp),
                            color = StitchPrimary.copy(alpha = 0.12f),
                            border = androidx.compose.foundation.BorderStroke(1.dp, StitchPrimary.copy(alpha = 0.35f)),
                            modifier = Modifier.clickable {
                                importPriceExcelLauncher.launch(
                                    arrayOf(
                                        "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet",
                                        "application/vnd.ms-excel"
                                    )
                                )
                            }
                        ) {
                            Row(
                                modifier = Modifier.padding(horizontal = 9.dp, vertical = 6.dp),
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.spacedBy(4.dp)
                            ) {
                                Icon(
                                    imageVector = Icons.Default.FileUpload,
                                    contentDescription = "Import Excel",
                                    tint = StitchPrimary,
                                    modifier = Modifier.size(15.dp)
                                )
                                Text(
                                    text = "Import Excel",
                                    fontSize = 11.5.sp,
                                    fontWeight = FontWeight.Bold,
                                    color = StitchPrimary
                                )
                            }
                        }

                        // Tombol Ekspor Excel
                        Surface(
                            shape = RoundedCornerShape(8.dp),
                            color = Color(0xFF107C41).copy(alpha = 0.12f),
                            border = androidx.compose.foundation.BorderStroke(1.dp, Color(0xFF107C41).copy(alpha = 0.35f)),
                            modifier = Modifier.clickable { onExportExcel() }
                        ) {
                            Row(
                                modifier = Modifier.padding(horizontal = 9.dp, vertical = 6.dp),
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.spacedBy(4.dp)
                            ) {
                                Icon(
                                    imageVector = Icons.Default.FileDownload,
                                    contentDescription = "Ekspor Excel",
                                    tint = Color(0xFF107C41),
                                    modifier = Modifier.size(15.dp)
                                )
                                Text(
                                    text = "Ekspor Excel",
                                    fontSize = 11.5.sp,
                                    fontWeight = FontWeight.Bold,
                                    color = Color(0xFF107C41)
                                )
                            }
                        }
                    }
                }
            )
        },
        containerColor = bgPage
    ) { paddingValues ->
        LazyColumn(
            modifier = Modifier
                .fillMaxSize()
                .padding(paddingValues),
            contentPadding = PaddingValues(16.dp),
            verticalArrangement = Arrangement.spacedBy(16.dp)
        ) {
            // 1. Selector Produk SKU (Stitch Rounded-2xl)
            item {
                Card(
                    modifier = Modifier.fillMaxWidth(),
                    shape = RoundedCornerShape(16.dp),
                    colors = CardDefaults.cardColors(containerColor = cardBg),
                    border = CardDefaults.outlinedCardBorder().copy(brush = androidx.compose.ui.graphics.SolidColor(borderCol))
                ) {
                    Column(modifier = Modifier.padding(16.dp)) {
                        Text(
                            text = "PILIH PRODUK / RESEP BOM",
                            style = MaterialTheme.typography.labelSmall.copy(
                                color = textSecondary,
                                fontWeight = FontWeight.Bold,
                                letterSpacing = 1.sp
                            )
                        )
                        Spacer(modifier = Modifier.height(10.dp))

                        Box(
                            modifier = Modifier
                                .fillMaxWidth()
                                .clip(RoundedCornerShape(10.dp))
                                .background(cardElevatedBg)
                                .clickable { expandedDropdown = true }
                                .padding(horizontal = 14.dp, vertical = 14.dp)
                        ) {
                            Row(
                                modifier = Modifier.fillMaxWidth(),
                                horizontalArrangement = Arrangement.SpaceBetween,
                                verticalAlignment = Alignment.CenterVertically
                            ) {
                                Column(modifier = Modifier.weight(1f)) {
                                    Text(
                                        text = currentProduct.name,
                                        style = MaterialTheme.typography.bodyMedium.copy(
                                            fontWeight = FontWeight.Bold,
                                            color = textPrimary
                                        )
                                    )
                                    Text(
                                        text = "Varian: ${currentProduct.size} • SKU: ${currentProduct.id}",
                                        style = MaterialTheme.typography.bodySmall.copy(color = textSecondary)
                                    )
                                }
                                Icon(
                                    imageVector = Icons.Default.ArrowDropDown,
                                    contentDescription = null,
                                    tint = textPrimary
                                )
                            }

                            DropdownMenu(
                                expanded = expandedDropdown,
                                onDismissRequest = { expandedDropdown = false },
                                modifier = Modifier.background(cardBg)
                            ) {
                                SAMPLE_BOM_PRODUCTS.forEachIndexed { idx, item ->
                                    DropdownMenuItem(
                                        text = {
                                            Column {
                                                Text(item.name, fontWeight = FontWeight.SemiBold)
                                                Text(item.size, style = MaterialTheme.typography.bodySmall, color = textSecondary)
                                            }
                                        },
                                        onClick = {
                                            selectedIndex = idx
                                            expandedDropdown = false
                                        }
                                    )
                                }
                            }
                        }
                    }
                }
            }

            // 2. Summary KPI Cards (HPP, Profit/Pcs, Margin %) - Konsisten, Simetris & Rapi
            item {
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.spacedBy(8.dp)
                ) {
                    // Total HPP
                    Card(
                        modifier = Modifier
                            .weight(1f)
                            .height(84.dp),
                        shape = RoundedCornerShape(12.dp),
                        colors = CardDefaults.cardColors(containerColor = cardBg),
                        border = androidx.compose.foundation.BorderStroke(1.dp, borderCol)
                    ) {
                        Column(
                            modifier = Modifier
                                .fillMaxSize()
                                .padding(horizontal = 12.dp, vertical = 10.dp),
                            verticalArrangement = Arrangement.SpaceBetween
                        ) {
                            Row(
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.spacedBy(4.dp)
                            ) {
                                Box(
                                    modifier = Modifier
                                        .size(6.dp)
                                        .clip(RoundedCornerShape(3.dp))
                                        .background(StitchPrimary)
                                )
                                Text(
                                    text = "TOTAL HPP",
                                    style = MaterialTheme.typography.labelSmall.copy(
                                        color = textSecondary,
                                        fontSize = 10.sp,
                                        fontWeight = FontWeight.Bold
                                    )
                                )
                            }
                            Text(
                                text = formatRupiah(totalHppPerPcs),
                                style = MaterialTheme.typography.titleMedium.copy(
                                    fontWeight = FontWeight.Bold,
                                    color = textPrimary
                                ),
                                maxLines = 1
                            )
                        }
                    }

                    // Profit / Pcs
                    Card(
                        modifier = Modifier
                            .weight(1f)
                            .height(84.dp),
                        shape = RoundedCornerShape(12.dp),
                        colors = CardDefaults.cardColors(containerColor = cardBg),
                        border = androidx.compose.foundation.BorderStroke(1.dp, borderCol)
                    ) {
                        Column(
                            modifier = Modifier
                                .fillMaxSize()
                                .padding(horizontal = 12.dp, vertical = 10.dp),
                            verticalArrangement = Arrangement.SpaceBetween
                        ) {
                            Row(
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.spacedBy(4.dp)
                            ) {
                                Box(
                                    modifier = Modifier
                                        .size(6.dp)
                                        .clip(RoundedCornerShape(3.dp))
                                        .background(if (profitPerPcs >= 0) StitchTertiary else AccentRed)
                                )
                                Text(
                                    text = "PROFIT / PCS",
                                    style = MaterialTheme.typography.labelSmall.copy(
                                        color = textSecondary,
                                        fontSize = 10.sp,
                                        fontWeight = FontWeight.Bold
                                    )
                                )
                            }
                            Text(
                                text = formatRupiah(profitPerPcs),
                                style = MaterialTheme.typography.titleMedium.copy(
                                    fontWeight = FontWeight.Bold,
                                    color = if (profitPerPcs >= 0) StitchTertiary else AccentRed
                                ),
                                maxLines = 1
                            )
                        }
                    }

                    // Margin %
                    Card(
                        modifier = Modifier
                            .weight(1f)
                            .height(84.dp),
                        shape = RoundedCornerShape(12.dp),
                        colors = CardDefaults.cardColors(containerColor = cardBg),
                        border = androidx.compose.foundation.BorderStroke(1.dp, borderCol)
                    ) {
                        Column(
                            modifier = Modifier
                                .fillMaxSize()
                                .padding(horizontal = 12.dp, vertical = 10.dp),
                            verticalArrangement = Arrangement.SpaceBetween
                        ) {
                            Row(
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.spacedBy(4.dp)
                            ) {
                                Box(
                                    modifier = Modifier
                                        .size(6.dp)
                                        .clip(RoundedCornerShape(3.dp))
                                        .background(statusColor)
                                )
                                Text(
                                    text = "MARGIN %",
                                    style = MaterialTheme.typography.labelSmall.copy(
                                        color = textSecondary,
                                        fontSize = 10.sp,
                                        fontWeight = FontWeight.Bold
                                    )
                                )
                            }
                            Text(
                                text = String.format(Locale.US, "%.1f%%", marginPercent),
                                style = MaterialTheme.typography.titleMedium.copy(
                                    fontWeight = FontWeight.Bold,
                                    color = statusColor
                                ),
                                maxLines = 1
                            )
                        }
                    }
                }
            }

            // 3. Critical Margin Alert Banner (Modern Web Guidance & Stitch Alert)
            item {
                AnimatedVisibility(
                    visible = isCriticalMargin,
                    enter = fadeIn(),
                    exit = fadeOut()
                ) {
                    Card(
                        modifier = Modifier.fillMaxWidth(),
                        shape = RoundedCornerShape(12.dp),
                        colors = CardDefaults.cardColors(containerColor = AccentRed.copy(alpha = if (isDark) 0.15f else 0.08f)),
                        border = CardDefaults.outlinedCardBorder().copy(brush = androidx.compose.ui.graphics.SolidColor(AccentRed.copy(alpha = 0.5f)))
                    ) {
                        Row(
                            modifier = Modifier.padding(16.dp),
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Icon(
                                imageVector = Icons.Default.Warning,
                                contentDescription = null,
                                tint = AccentRed,
                                modifier = Modifier.size(26.dp)
                            )
                            Spacer(modifier = Modifier.width(12.dp))
                            Column {
                                Text(
                                    text = "Peringatan: Margin Kritis (< 15%)",
                                    style = MaterialTheme.typography.bodyMedium.copy(
                                        color = AccentRed,
                                        fontWeight = FontWeight.Bold
                                    )
                                )
                                Text(
                                    text = "Margin hanya ${String.format(Locale.US, "%.1f%%", marginPercent)}. Alokasi ongkir atau diskon terlalu besar.",
                                    style = MaterialTheme.typography.bodySmall.copy(
                                        color = textPrimary,
                                        fontSize = 12.sp
                                    )
                                )
                            }
                        }
                    }
                }
            }

            // 4. Form 6 Pilar Biaya BOM (Touch targets >= 48dp)
            item {
                Card(
                    modifier = Modifier.fillMaxWidth(),
                    shape = RoundedCornerShape(16.dp),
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
                                text = "RINCIAN 6 PILAR BIAYA BOM",
                                style = MaterialTheme.typography.labelSmall.copy(
                                    color = textSecondary,
                                    fontWeight = FontWeight.Bold,
                                    letterSpacing = 1.sp
                                )
                            )
                            Text(
                                text = "Satuan: Rp / Pcs",
                                style = MaterialTheme.typography.bodySmall.copy(
                                    color = textSecondary,
                                    fontSize = 11.sp
                                )
                            )
                        }
                        Spacer(modifier = Modifier.height(14.dp))

                        // Target Harga Jual
                        BomInputField(
                            label = "Target Harga Jual",
                            value = hargaJualStr,
                            onValueChange = { hargaJualStr = it },
                            leadingIcon = Icons.Default.ShoppingCart,
                            highlightColor = StitchPrimary
                        )

                        Spacer(modifier = Modifier.height(12.dp))
                        HorizontalDivider(color = borderCol, thickness = 0.5.dp)
                        Spacer(modifier = Modifier.height(12.dp))

                        // 1. Modal Cup
                        BomInputField(
                            label = "1. Modal Cup / Body",
                            value = modalCupStr,
                            onValueChange = { modalCupStr = it },
                            leadingIcon = Icons.Default.Category
                        )

                        // 2. Modal Tutup
                        Spacer(modifier = Modifier.height(10.dp))
                        BomInputField(
                            label = "2. Modal Tutup / Lid",
                            value = modalTutupStr,
                            onValueChange = { modalTutupStr = it },
                            leadingIcon = Icons.Default.CheckCircle
                        )

                        // 3. Modal Sablon
                        Spacer(modifier = Modifier.height(10.dp))
                        BomInputField(
                            label = "3. Modal Sablon (Cat/Film)",
                            value = modalSablonStr,
                            onValueChange = { modalSablonStr = it },
                            leadingIcon = Icons.Default.Edit
                        )

                        // 4. Marketing Fee
                        Spacer(modifier = Modifier.height(10.dp))
                        BomInputField(
                            label = "4. Fee Sales / Marketing",
                            value = marketingStr,
                            onValueChange = { marketingStr = it },
                            leadingIcon = Icons.Default.Person
                        )

                        // 5. Alokasi Ongkir
                        Spacer(modifier = Modifier.height(10.dp))
                        BomInputField(
                            label = "5. Alokasi Ongkir / Pcs",
                            value = ongkirStr,
                            onValueChange = { ongkirStr = it },
                            leadingIcon = Icons.Default.Send
                        )

                        // 6. Diskon / Promo
                        Spacer(modifier = Modifier.height(10.dp))
                        BomInputField(
                            label = "6. Diskon Promo / Pcs",
                            value = diskonStr,
                            onValueChange = { diskonStr = it },
                            leadingIcon = Icons.Default.Close
                        )

                        // -------------------------------------------------------------------------
                        // PILAR BIAYA TAMBAHAN KUSTOM (Modular Dinamis)
                        // -------------------------------------------------------------------------
                        Spacer(modifier = Modifier.height(16.dp))
                        HorizontalDivider(color = borderCol, thickness = 0.5.dp)
                        Spacer(modifier = Modifier.height(14.dp))

                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            horizontalArrangement = Arrangement.SpaceBetween,
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Text(
                                text = "BIAYA TAMBAHAN KUSTOM",
                                style = MaterialTheme.typography.labelSmall.copy(
                                    color = textSecondary,
                                    fontWeight = FontWeight.Bold,
                                    letterSpacing = 1.sp
                                )
                            )
                            Text(
                                text = "Rp / Pcs",
                                style = MaterialTheme.typography.bodySmall.copy(
                                    color = textSecondary,
                                    fontSize = 11.sp
                                )
                            )
                        }

                        Spacer(modifier = Modifier.height(10.dp))

                        // Daftar Pilar Kustom yang Sudah Ditambahkan (Simetris persis seperti BomInputField)
                        customPillars.forEachIndexed { pIdx, pillar ->
                            Row(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .padding(vertical = 4.dp),
                                horizontalArrangement = Arrangement.SpaceBetween,
                                verticalAlignment = Alignment.CenterVertically
                            ) {
                                Row(
                                    verticalAlignment = Alignment.CenterVertically,
                                    modifier = Modifier.weight(1.2f)
                                ) {
                                    IconButton(
                                        onClick = { customPillars.removeAt(pIdx) },
                                        modifier = Modifier.size(36.dp)
                                    ) {
                                        Icon(
                                            imageVector = Icons.Default.DeleteOutline,
                                            contentDescription = "Hapus Pilar",
                                            tint = AccentRed,
                                            modifier = Modifier.size(18.dp)
                                        )
                                    }
                                    Spacer(modifier = Modifier.width(4.dp))
                                    Text(
                                        text = "${7 + pIdx}. ${pillar.name}",
                                        style = MaterialTheme.typography.bodyMedium.copy(
                                            color = textPrimary,
                                            fontWeight = FontWeight.Medium
                                        ),
                                        maxLines = 1
                                    )
                                }

                                var pillarValStr by remember(pillar.amount) {
                                    mutableStateOf(if (pillar.amount > 0) Formatters.formatInputRibuan(pillar.amount.toLong().toString()) else "")
                                }

                                OutlinedTextField(
                                    value = pillarValStr,
                                    onValueChange = { newVal ->
                                        pillarValStr = Formatters.formatInputRibuan(newVal)
                                        val parsed = Formatters.parseInputRibuan(pillarValStr)
                                        customPillars[pIdx] = pillar.copy(amount = parsed)
                                    },
                                    keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number),
                                    singleLine = true,
                                    modifier = Modifier
                                        .width(135.dp)
                                        .height(52.dp),
                                    prefix = {
                                        Text(
                                            text = "Rp",
                                            style = MaterialTheme.typography.bodySmall.copy(color = textSecondary, fontWeight = FontWeight.Medium)
                                        )
                                    },
                                    textStyle = MaterialTheme.typography.bodyMedium.copy(
                                        fontWeight = FontWeight.Bold,
                                        color = textPrimary
                                    ),
                                    shape = RoundedCornerShape(10.dp),
                                    colors = OutlinedTextFieldDefaults.colors(
                                        focusedBorderColor = StitchPrimary,
                                        unfocusedBorderColor = borderCol
                                    )
                                )
                            }
                        }

                        // Tombol Tambah Pilar Biaya Baru (Proper, Simetris, Nyaman Dipencet)
                        Spacer(modifier = Modifier.height(10.dp))
                        FilledTonalButton(
                            onClick = {
                                newPillarCategoryName = ""
                                newPillarAmountStr = ""
                                showAddPillarDialog = true
                            },
                            modifier = Modifier
                                .fillMaxWidth()
                                .height(48.dp),
                            shape = RoundedCornerShape(10.dp),
                            colors = ButtonDefaults.filledTonalButtonColors(
                                containerColor = StitchPrimary.copy(alpha = 0.08f),
                                contentColor = StitchPrimary
                            ),
                            contentPadding = PaddingValues(horizontal = 16.dp, vertical = 0.dp)
                        ) {
                            Icon(Icons.Default.Add, contentDescription = null, modifier = Modifier.size(18.dp))
                            Spacer(modifier = Modifier.width(8.dp))
                            Text(
                                text = "Tambah Kategori Biaya",
                                fontWeight = FontWeight.Bold,
                                fontSize = 13.sp
                            )
                        }
                    }
                }
            }

            // 5. Simulasi Batch Volume (1k, 2k, 5k, 10k pcs)
            item {
                Card(
                    modifier = Modifier.fillMaxWidth(),
                    shape = RoundedCornerShape(16.dp),
                    colors = CardDefaults.cardColors(containerColor = cardBg),
                    border = CardDefaults.outlinedCardBorder().copy(brush = androidx.compose.ui.graphics.SolidColor(borderCol))
                ) {
                    Column(modifier = Modifier.padding(16.dp)) {
                        Text(
                            text = "SIMULASI VOLUME ORDER",
                            style = MaterialTheme.typography.labelSmall.copy(
                                color = textSecondary,
                                fontWeight = FontWeight.Bold,
                                letterSpacing = 1.sp
                            )
                        )
                        Spacer(modifier = Modifier.height(12.dp))

                        // Quick Selector Qty (Min touch target 48dp)
                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            horizontalArrangement = Arrangement.spacedBy(8.dp)
                        ) {
                            listOf(1000, 2000, 5000, 10000).forEach { qty ->
                                val isSelected = batchQty == qty
                                Box(
                                    modifier = Modifier
                                        .weight(1f)
                                        .height(48.dp)
                                        .clip(RoundedCornerShape(10.dp))
                                        .background(if (isSelected) StitchPrimary else cardElevatedBg)
                                        .clickable { batchQty = qty },
                                    contentAlignment = Alignment.Center
                                ) {
                                    Text(
                                        text = "${qty / 1000}k pcs",
                                        style = MaterialTheme.typography.bodyMedium.copy(
                                            color = if (isSelected) Color.White else textPrimary,
                                            fontWeight = if (isSelected) FontWeight.Bold else FontWeight.Medium
                                        )
                                    )
                                }
                            }
                        }

                        Spacer(modifier = Modifier.height(14.dp))

                        // Detail Perhitungan Batch
                        Column(
                            modifier = Modifier
                                .fillMaxWidth()
                                .clip(RoundedCornerShape(10.dp))
                                .background(cardElevatedBg)
                                .padding(14.dp),
                            verticalArrangement = Arrangement.spacedBy(8.dp)
                        ) {
                            Row(
                                modifier = Modifier.fillMaxWidth(),
                                horizontalArrangement = Arrangement.SpaceBetween
                            ) {
                                Text("Total Omset Order:", color = textSecondary, style = MaterialTheme.typography.bodyMedium)
                                Text(formatRupiah(totalOmsetBatch), fontWeight = FontWeight.Bold, color = textPrimary)
                            }
                            Row(
                                modifier = Modifier.fillMaxWidth(),
                                horizontalArrangement = Arrangement.SpaceBetween
                            ) {
                                Text("Total Modal (HPP):", color = textSecondary, style = MaterialTheme.typography.bodyMedium)
                                Text(formatRupiah(totalModalBatch), fontWeight = FontWeight.Medium, color = textPrimary)
                            }
                            HorizontalDivider(color = borderCol, thickness = 0.5.dp)
                            Row(
                                modifier = Modifier.fillMaxWidth(),
                                horizontalArrangement = Arrangement.SpaceBetween
                            ) {
                                Text("Estimasi Laba Bersih:", color = textSecondary, style = MaterialTheme.typography.bodyMedium, fontWeight = FontWeight.SemiBold)
                                Text(
                                    formatRupiah(totalProfitBatch),
                                    fontWeight = FontWeight.Bold,
                                    color = if (totalProfitBatch >= 0) StitchTertiary else AccentRed
                                )
                            }
                        }
                    }
                }
            }

            // 6. Action Button (Min 52dp height)
            item {
                Button(
                    onClick = {
                        val customCount = customPillars.size
                        coroutineScope.launch {
                            repository?.logActivity(
                                tipe = "PRODUCT",
                                judul = "Resep BOM Standar Diatur",
                                deskripsi = "${currentProduct.name} - Total HPP: ${formatRupiah(totalHppPerPcs)}/pcs ($customCount pilar tambahan)",
                                refId = currentProduct.id
                            )
                        }
                        Toast.makeText(
                            context,
                            "Resep BOM ${currentProduct.name} tersimpan!\nTotal HPP: ${formatRupiah(totalHppPerPcs)}/pcs ($customCount pilar tambahan)",
                            Toast.LENGTH_LONG
                        ).show()
                    },
                    modifier = Modifier
                        .fillMaxWidth()
                        .height(52.dp),
                    shape = RoundedCornerShape(12.dp),
                    colors = ButtonDefaults.buttonColors(containerColor = StitchPrimary)
                ) {
                    Icon(imageVector = Icons.Default.Done, contentDescription = null, modifier = Modifier.size(20.dp))
                    Spacer(modifier = Modifier.width(8.dp))
                    Text("SIMPAN RESEP STANDAR (BOM)", fontWeight = FontWeight.Bold, fontSize = 14.sp)
                }
            }
        }
    }

    // Dialog Tambah Kategori Biaya (UI Modern, Proper & Simetris)
    if (showAddPillarDialog) {
        androidx.compose.ui.window.Dialog(
            onDismissRequest = { showAddPillarDialog = false },
            properties = androidx.compose.ui.window.DialogProperties(usePlatformDefaultWidth = false)
        ) {
            Card(
                modifier = Modifier
                    .fillMaxWidth(0.92f)
                    .padding(vertical = 16.dp),
                shape = RoundedCornerShape(20.dp),
                colors = CardDefaults.cardColors(containerColor = cardBg),
                border = androidx.compose.foundation.BorderStroke(1.dp, borderCol),
                elevation = CardDefaults.cardElevation(defaultElevation = 8.dp)
            ) {
                Column(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(20.dp),
                    verticalArrangement = Arrangement.spacedBy(16.dp)
                ) {
                    // 1. Header (Icon + Title + Close Button)
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.SpaceBetween,
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Row(
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(10.dp)
                        ) {
                            Surface(
                                shape = RoundedCornerShape(10.dp),
                                color = StitchPrimary.copy(alpha = 0.12f),
                                modifier = Modifier.size(38.dp)
                            ) {
                                Box(contentAlignment = Alignment.Center) {
                                    Icon(
                                        imageVector = Icons.Default.Category,
                                        contentDescription = null,
                                        tint = StitchPrimary,
                                        modifier = Modifier.size(20.dp)
                                    )
                                }
                            }
                            Column {
                                Text(
                                    text = "Tambah Kategori Biaya",
                                    fontSize = 15.sp,
                                    fontWeight = FontWeight.Bold,
                                    color = textPrimary
                                )
                                Text(
                                    text = "Pilar biaya tambahan kalkulasi HPP",
                                    fontSize = 11.sp,
                                    color = textSecondary
                                )
                            }
                        }

                        IconButton(
                            onClick = { showAddPillarDialog = false },
                            modifier = Modifier
                                .size(32.dp)
                                .clip(androidx.compose.foundation.shape.CircleShape)
                                .background(cardElevatedBg)
                        ) {
                            Icon(
                                imageVector = Icons.Default.Close,
                                contentDescription = "Tutup",
                                tint = textSecondary,
                                modifier = Modifier.size(16.dp)
                            )
                        }
                    }

                    HorizontalDivider(color = borderCol, thickness = 0.8.dp)

                    // 2. Rekomendasi Kategori Cepat
                    Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                        Text(
                            text = "PILIHAN KATEGORI CEPAT",
                            fontSize = 10.sp,
                            fontWeight = FontWeight.Bold,
                            color = textSecondary,
                            letterSpacing = 0.5.sp
                        )

                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .horizontalScroll(rememberScrollState()),
                            horizontalArrangement = Arrangement.spacedBy(6.dp)
                        ) {
                            BomPillarHelper.PRESET_CATEGORIES.forEach { preset ->
                                val isSelected = newPillarCategoryName == preset
                                Surface(
                                    shape = RoundedCornerShape(8.dp),
                                    color = if (isSelected) StitchPrimary.copy(alpha = 0.15f) else cardElevatedBg,
                                    border = androidx.compose.foundation.BorderStroke(
                                        1.dp,
                                        if (isSelected) StitchPrimary else borderCol
                                    ),
                                    modifier = Modifier.clickable { newPillarCategoryName = preset }
                                ) {
                                    Text(
                                        text = preset,
                                        fontSize = 11.sp,
                                        fontWeight = if (isSelected) FontWeight.Bold else FontWeight.Medium,
                                        color = if (isSelected) StitchPrimary else textPrimary,
                                        modifier = Modifier.padding(horizontal = 10.dp, vertical = 6.dp)
                                    )
                                }
                            }
                        }
                    }

                    // 3. Input Form
                    Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                        OutlinedTextField(
                            value = newPillarCategoryName,
                            onValueChange = { newPillarCategoryName = it },
                            label = { Text("Nama Kategori Biaya", fontSize = 12.sp) },
                            placeholder = { Text("Contoh: Dus Master / Upah Packing", fontSize = 12.sp) },
                            leadingIcon = {
                                Icon(Icons.Default.Label, contentDescription = null, tint = textSecondary, modifier = Modifier.size(18.dp))
                            },
                            singleLine = true,
                            modifier = Modifier.fillMaxWidth(),
                            shape = RoundedCornerShape(12.dp),
                            colors = OutlinedTextFieldDefaults.colors(
                                focusedBorderColor = StitchPrimary,
                                unfocusedBorderColor = borderCol,
                                focusedContainerColor = cardElevatedBg,
                                unfocusedContainerColor = cardElevatedBg
                            )
                        )

                        OutlinedTextField(
                            value = newPillarAmountStr,
                            onValueChange = { newPillarAmountStr = Formatters.formatInputRibuan(it) },
                            label = { Text("Nominal Biaya (Rp / pcs)", fontSize = 12.sp) },
                            placeholder = { Text("0", fontSize = 12.sp) },
                            keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number),
                            leadingIcon = {
                                Text("Rp", fontWeight = FontWeight.Bold, fontSize = 13.sp, color = textSecondary, modifier = Modifier.padding(start = 12.dp))
                            },
                            trailingIcon = {
                                Text("/ pcs", fontSize = 11.sp, fontWeight = FontWeight.Medium, color = textSecondary, modifier = Modifier.padding(end = 12.dp))
                            },
                            singleLine = true,
                            modifier = Modifier.fillMaxWidth(),
                            shape = RoundedCornerShape(12.dp),
                            colors = OutlinedTextFieldDefaults.colors(
                                focusedBorderColor = StitchPrimary,
                                unfocusedBorderColor = borderCol,
                                focusedContainerColor = cardElevatedBg,
                                unfocusedContainerColor = cardElevatedBg
                            )
                        )
                    }

                    // 4. Action Buttons (Simetris 50:50, Nyaman & Kokoh)
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.spacedBy(10.dp)
                    ) {
                        OutlinedButton(
                            onClick = { showAddPillarDialog = false },
                            modifier = Modifier
                                .weight(1f)
                                .height(46.dp),
                            shape = RoundedCornerShape(12.dp),
                            border = androidx.compose.foundation.BorderStroke(1.dp, borderCol)
                        ) {
                            Text("Batal", color = textPrimary, fontWeight = FontWeight.SemiBold, fontSize = 13.sp)
                        }

                        Button(
                            onClick = {
                                val name = newPillarCategoryName.trim()
                                val amt = Formatters.parseInputRibuan(newPillarAmountStr)
                                if (name.isNotEmpty()) {
                                    customPillars.add(BomPillarHelper.CustomPillar(name = name, amount = amt))
                                    newPillarCategoryName = ""
                                    newPillarAmountStr = ""
                                    showAddPillarDialog = false
                                } else {
                                    Toast.makeText(context, "Nama kategori tidak boleh kosong", Toast.LENGTH_SHORT).show()
                                }
                            },
                            modifier = Modifier
                                .weight(1f)
                                .height(46.dp),
                            shape = RoundedCornerShape(12.dp),
                            colors = ButtonDefaults.buttonColors(containerColor = StitchPrimary)
                        ) {
                            Icon(Icons.Default.Add, contentDescription = null, tint = Color.White, modifier = Modifier.size(16.dp))
                            Spacer(modifier = Modifier.width(6.dp))
                            Text("Tambahkan", fontWeight = FontWeight.Bold, fontSize = 13.sp, color = Color.White)
                        }
                    }
                }
            }
        }
    }

    // Dialog Preview Import Update Harga MasterList
    val vmParseResult by stockViewModel.priceUpdateParseResult.collectAsState()
    if (showPriceUpdatePreviewDialog && vmParseResult != null) {
        ExcelPriceUpdatePreviewDialog(
            parseResult = vmParseResult!!,
            viewModel = stockViewModel,
            cardBg = cardBg,
            subCardBg = cardElevatedBg,
            borderCol = borderCol,
            textPrimary = textPrimary,
            textSecondary = textSecondary,
            textTertiary = textSecondary.copy(alpha = 0.7f),
            onDismiss = {
                showPriceUpdatePreviewDialog = false
                stockViewModel.clearPriceUpdateResult()
            },
            onApplied = { count ->
                showPriceUpdatePreviewDialog = false
                stockViewModel.clearPriceUpdateResult()
                Toast.makeText(context, "Harga $count barang di MasterList & Stok berhasil diperbarui!", Toast.LENGTH_LONG).show()
            }
        )
    }
}
@Composable
private fun BomInputField(
    label: String,
    value: String,
    onValueChange: (String) -> Unit,
    leadingIcon: ImageVector,
    highlightColor: Color? = null
) {
    val isDark = MaterialTheme.colorScheme.background.red < 0.5f
    val textPrimary = if (isDark) TextPrimary else TextPrimaryLight
    val textSecondary = if (isDark) TextSecondary else TextSecondaryLight
    val borderCol = if (isDark) BorderDark else BorderLight

    Row(
        modifier = Modifier.fillMaxWidth(),
        horizontalArrangement = Arrangement.SpaceBetween,
        verticalAlignment = Alignment.CenterVertically
    ) {
        Row(
            verticalAlignment = Alignment.CenterVertically,
            modifier = Modifier.weight(1.2f)
        ) {
            Icon(
                imageVector = leadingIcon,
                contentDescription = null,
                tint = highlightColor ?: textSecondary,
                modifier = Modifier.size(20.dp)
            )
            Spacer(modifier = Modifier.width(10.dp))
            Text(
                text = label,
                style = MaterialTheme.typography.bodyMedium.copy(
                    color = highlightColor ?: textPrimary,
                    fontWeight = if (highlightColor != null) FontWeight.Bold else FontWeight.Normal
                )
            )
        }

        OutlinedTextField(
            value = value,
            onValueChange = { onValueChange(Formatters.formatInputRibuan(it)) },
            keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number),
            singleLine = true,
            modifier = Modifier
                .width(135.dp)
                .height(52.dp),
            prefix = {
                Text(
                    text = "Rp",
                    style = MaterialTheme.typography.bodySmall.copy(color = textSecondary, fontWeight = FontWeight.Medium)
                )
            },
            textStyle = MaterialTheme.typography.bodyMedium.copy(
                fontWeight = FontWeight.Bold,
                color = textPrimary
            ),
            shape = RoundedCornerShape(10.dp),
            colors = OutlinedTextFieldDefaults.colors(
                focusedBorderColor = highlightColor ?: StitchPrimary,
                unfocusedBorderColor = borderCol
            )
        )
    }
}
