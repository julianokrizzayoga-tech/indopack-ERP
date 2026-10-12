package com.gudangku.admin.ui.screens.stock

import android.widget.Toast
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.foundation.horizontalScroll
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
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import com.gudangku.admin.data.local.entities.ProductEntity
import com.gudangku.admin.data.local.entities.ProductBomEntity
import com.gudangku.admin.ui.theme.*
import com.gudangku.admin.utils.Formatters
import com.gudangku.admin.utils.PriceUpdateItemPreview
import com.gudangku.admin.utils.PriceUpdateParseResult

// =============================================================================
// 1A. JALUR CEPAT: DIALOG UBAH HARGA PER BARANG
// =============================================================================

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun QuickPriceUpdateDialog(
    product: ProductEntity,
    viewModel: StockViewModel,
    cardBg: Color,
    subCardBg: Color,
    borderCol: Color,
    textPrimary: Color,
    textSecondary: Color,
    onDismiss: () -> Unit,
    onSuccess: () -> Unit
) {
    val context = LocalContext.current
    val oldBeli = product.hargaBeli
    val oldJual = product.hargaJual.takeIf { it > 0 } ?: product.harga
    val uom = product.uomDusToPcs.takeIf { it > 0 } ?: 1000

    var isBeliDusMode by remember { mutableStateOf(false) }
    var isJualDusMode by remember { mutableStateOf(false) }

    var inputBeli by remember { mutableStateOf(if (oldBeli > 0) Formatters.formatInputRibuan(oldBeli.toInt().toString()) else "") }
    var inputBeliDus by remember { mutableStateOf(if (oldBeli > 0) Formatters.formatInputRibuan((oldBeli * uom).toLong().toString()) else "") }

    var inputJual by remember { mutableStateOf(if (oldJual > 0) Formatters.formatInputRibuan(oldJual.toInt().toString()) else "") }
    var inputJualDus by remember { mutableStateOf(if (oldJual > 0) Formatters.formatInputRibuan((oldJual * uom).toLong().toString()) else "") }

    var specialPriceCount by remember { mutableIntStateOf(0) }
    var isSaving by remember { mutableStateOf(false) }

    LaunchedEffect(product.kodeBarang) {
        specialPriceCount = viewModel.getCustomerSpecialPriceCount(product.kodeBarang)
    }

    val parsedBeli = if (isBeliDusMode) {
        val dusVal = Formatters.parseInputRibuan(inputBeliDus)
        if (uom > 0) dusVal / uom else 0.0
    } else {
        Formatters.parseInputRibuan(inputBeli)
    }

    val parsedJual = if (isJualDusMode) {
        val dusVal = Formatters.parseInputRibuan(inputJualDus)
        if (uom > 0) dusVal / uom else 0.0
    } else {
        Formatters.parseInputRibuan(inputJual)
    }

    val persenBeli = if (oldBeli > 0 && parsedBeli > 0) ((parsedBeli - oldBeli) / oldBeli) * 100.0 else 0.0
    val persenJual = if (oldJual > 0 && parsedJual > 0) ((parsedJual - oldJual) / oldJual) * 100.0 else 0.0
    val marginBaru = parsedJual - parsedBeli
    val marginBaruDus = marginBaru * uom
    val marginPersen = if (parsedJual > 0) (marginBaru / parsedJual) * 100.0 else 0.0

    Dialog(onDismissRequest = onDismiss) {
        Card(
            modifier = Modifier
                .fillMaxWidth()
                .padding(6.dp),
            shape = RoundedCornerShape(16.dp),
            colors = CardDefaults.cardColors(containerColor = cardBg)
        ) {
            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(18.dp)
                    .verticalScroll(rememberScrollState()),
                verticalArrangement = Arrangement.spacedBy(12.dp)
            ) {
                // Header
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.SpaceBetween,
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Column(modifier = Modifier.weight(1f)) {
                        Text(
                            text = "Ubah Harga Cepat",
                            fontSize = 15.sp,
                            fontWeight = FontWeight.Bold,
                            color = textPrimary
                        )
                        Text(
                            text = "${product.kodeBarang} • ${product.namaBarang} (1 Dus = ${Formatters.formatNumber(uom)} Pcs)",
                            fontSize = 11.sp,
                            color = textSecondary,
                            maxLines = 1
                        )
                    }
                    IconButton(onClick = onDismiss, modifier = Modifier.size(24.dp)) {
                        Icon(Icons.Default.Close, contentDescription = "Tutup", tint = textSecondary)
                    }
                }

                HorizontalDivider(color = borderCol, thickness = 0.8.dp)

                // Input Harga Beli
                Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.SpaceBetween,
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Text("HARGA BELI (HPP / MODAL)", fontSize = 10.sp, fontWeight = FontWeight.Bold, color = textSecondary)
                        Row(
                            modifier = Modifier
                                .background(subCardBg, RoundedCornerShape(6.dp))
                                .padding(2.dp)
                        ) {
                            Surface(
                                shape = RoundedCornerShape(4.dp),
                                color = if (!isBeliDusMode) ApexRed else Color.Transparent,
                                modifier = Modifier.clickable {
                                    if (isBeliDusMode) {
                                        inputBeli = parsedBeli.toLong().takeIf { it > 0 }?.let { Formatters.formatInputRibuan(it.toString()) } ?: ""
                                        isBeliDusMode = false
                                    }
                                }
                            ) {
                                Text(
                                    text = "Per Pcs",
                                    fontSize = 10.sp,
                                    fontWeight = if (!isBeliDusMode) FontWeight.Bold else FontWeight.Normal,
                                    color = if (!isBeliDusMode) Color.White else textSecondary,
                                    modifier = Modifier.padding(horizontal = 6.dp, vertical = 2.dp)
                                )
                            }
                            Surface(
                                shape = RoundedCornerShape(4.dp),
                                color = if (isBeliDusMode) ApexRed else Color.Transparent,
                                modifier = Modifier.clickable {
                                    if (!isBeliDusMode) {
                                        inputBeliDus = (parsedBeli * uom).toLong().takeIf { it > 0 }?.let { Formatters.formatInputRibuan(it.toString()) } ?: ""
                                        isBeliDusMode = true
                                    }
                                }
                            ) {
                                Text(
                                    text = "Per Dus",
                                    fontSize = 10.sp,
                                    fontWeight = if (isBeliDusMode) FontWeight.Bold else FontWeight.Normal,
                                    color = if (isBeliDusMode) Color.White else textSecondary,
                                    modifier = Modifier.padding(horizontal = 6.dp, vertical = 2.dp)
                                )
                            }
                        }
                    }

                    if (isBeliDusMode) {
                        OutlinedTextField(
                            value = inputBeliDus,
                            onValueChange = { inputBeliDus = Formatters.formatInputRibuan(it) },
                            leadingIcon = { Text("Rp", modifier = Modifier.padding(start = 12.dp), fontWeight = FontWeight.Bold, color = textSecondary) },
                            placeholder = { Text("0") },
                            modifier = Modifier.fillMaxWidth(),
                            singleLine = true,
                            keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number),
                            shape = RoundedCornerShape(10.dp)
                        )
                        Text(
                            text = "Setara: ${Formatters.formatRupiah(parsedBeli)} / Pcs (1 Dus = ${Formatters.formatNumber(uom)} Pcs)",
                            fontSize = 10.sp,
                            fontWeight = FontWeight.SemiBold,
                            color = textSecondary
                        )
                    } else {
                        OutlinedTextField(
                            value = inputBeli,
                            onValueChange = { inputBeli = Formatters.formatInputRibuan(it) },
                            leadingIcon = { Text("Rp", modifier = Modifier.padding(start = 12.dp), fontWeight = FontWeight.Bold, color = textSecondary) },
                            placeholder = { Text("0") },
                            modifier = Modifier.fillMaxWidth(),
                            singleLine = true,
                            keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number),
                            shape = RoundedCornerShape(10.dp)
                        )
                        Text(
                            text = "Setara: ${Formatters.formatRupiah(parsedBeli * uom)} / Dus",
                            fontSize = 10.sp,
                            fontWeight = FontWeight.SemiBold,
                            color = textSecondary
                        )
                    }

                    if (parsedBeli > 0 && Math.abs(parsedBeli - oldBeli) >= 0.01) {
                        val sign = if (persenBeli >= 0) "+" else ""
                        Text(
                            text = "Modal: ${Formatters.formatRupiah(oldBeli)} -> ${Formatters.formatRupiah(parsedBeli)} ($sign${String.format(java.util.Locale.US, "%.1f", persenBeli)}%)",
                            fontSize = 10.sp,
                            fontWeight = FontWeight.SemiBold,
                            color = if (persenBeli > 0) ApexRed else AccentEmerald
                        )
                    }
                }

                // Input Harga Jual
                Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.SpaceBetween,
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Text("HARGA JUAL (CUSTOMER)", fontSize = 10.sp, fontWeight = FontWeight.Bold, color = textSecondary)
                        Row(
                            modifier = Modifier
                                .background(subCardBg, RoundedCornerShape(6.dp))
                                .padding(2.dp)
                        ) {
                            Surface(
                                shape = RoundedCornerShape(4.dp),
                                color = if (!isJualDusMode) ApexRed else Color.Transparent,
                                modifier = Modifier.clickable {
                                    if (isJualDusMode) {
                                        inputJual = parsedJual.toLong().takeIf { it > 0 }?.let { Formatters.formatInputRibuan(it.toString()) } ?: ""
                                        isJualDusMode = false
                                    }
                                }
                            ) {
                                Text(
                                    text = "Per Pcs",
                                    fontSize = 10.sp,
                                    fontWeight = if (!isJualDusMode) FontWeight.Bold else FontWeight.Normal,
                                    color = if (!isJualDusMode) Color.White else textSecondary,
                                    modifier = Modifier.padding(horizontal = 6.dp, vertical = 2.dp)
                                )
                            }
                            Surface(
                                shape = RoundedCornerShape(4.dp),
                                color = if (isJualDusMode) ApexRed else Color.Transparent,
                                modifier = Modifier.clickable {
                                    if (!isJualDusMode) {
                                        inputJualDus = (parsedJual * uom).toLong().takeIf { it > 0 }?.let { Formatters.formatInputRibuan(it.toString()) } ?: ""
                                        isJualDusMode = true
                                    }
                                }
                            ) {
                                Text(
                                    text = "Per Dus",
                                    fontSize = 10.sp,
                                    fontWeight = if (isJualDusMode) FontWeight.Bold else FontWeight.Normal,
                                    color = if (isJualDusMode) Color.White else textSecondary,
                                    modifier = Modifier.padding(horizontal = 6.dp, vertical = 2.dp)
                                )
                            }
                        }
                    }

                    if (isJualDusMode) {
                        OutlinedTextField(
                            value = inputJualDus,
                            onValueChange = { inputJualDus = Formatters.formatInputRibuan(it) },
                            leadingIcon = { Text("Rp", modifier = Modifier.padding(start = 12.dp), fontWeight = FontWeight.Bold, color = textSecondary) },
                            placeholder = { Text("0") },
                            modifier = Modifier.fillMaxWidth(),
                            singleLine = true,
                            keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number),
                            shape = RoundedCornerShape(10.dp)
                        )
                        Text(
                            text = "Setara: ${Formatters.formatRupiah(parsedJual)} / Pcs (1 Dus = ${Formatters.formatNumber(uom)} Pcs)",
                            fontSize = 10.sp,
                            fontWeight = FontWeight.SemiBold,
                            color = textSecondary
                        )
                    } else {
                        OutlinedTextField(
                            value = inputJual,
                            onValueChange = { inputJual = Formatters.formatInputRibuan(it) },
                            leadingIcon = { Text("Rp", modifier = Modifier.padding(start = 12.dp), fontWeight = FontWeight.Bold, color = textSecondary) },
                            placeholder = { Text("0") },
                            modifier = Modifier.fillMaxWidth(),
                            singleLine = true,
                            keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number),
                            shape = RoundedCornerShape(10.dp)
                        )
                        Text(
                            text = "Setara: ${Formatters.formatRupiah(parsedJual * uom)} / Dus",
                            fontSize = 10.sp,
                            fontWeight = FontWeight.SemiBold,
                            color = textSecondary
                        )
                    }

                    if (parsedJual > 0 && Math.abs(parsedJual - oldJual) >= 0.01) {
                        val sign = if (persenJual >= 0) "+" else ""
                        Text(
                            text = "Jual: ${Formatters.formatRupiah(oldJual)} -> ${Formatters.formatRupiah(parsedJual)} ($sign${String.format(java.util.Locale.US, "%.1f", persenJual)}%)",
                            fontSize = 10.sp,
                            fontWeight = FontWeight.SemiBold,
                            color = if (persenJual > 0) AccentEmerald else ApexRed
                        )
                    }
                }

                // Margin Preview Card
                Surface(
                    shape = RoundedCornerShape(10.dp),
                    color = subCardBg,
                    border = androidx.compose.foundation.BorderStroke(1.dp, borderCol),
                    modifier = Modifier.fillMaxWidth()
                ) {
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .padding(10.dp),
                        horizontalArrangement = Arrangement.SpaceBetween,
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Column {
                            Text("Estimasi Margin Bersih", fontSize = 10.sp, color = textSecondary)
                            Text(
                                text = "${Formatters.formatRupiah(marginBaru)} / Pcs",
                                fontSize = 13.sp,
                                fontWeight = FontWeight.Bold,
                                color = if (marginBaru >= 0) AccentEmerald else ApexRed
                            )
                            Text(
                                text = "(${Formatters.formatRupiah(marginBaruDus)} / Dus)",
                                fontSize = 10.sp,
                                fontWeight = FontWeight.SemiBold,
                                color = if (marginBaru >= 0) AccentEmerald else ApexRed
                            )
                        }
                        Surface(
                            shape = RoundedCornerShape(6.dp),
                            color = if (marginBaru >= 0) Color(0xFFDCFCE7) else ApexRedContainer
                        ) {
                            Text(
                                text = "${String.format(java.util.Locale.US, "%.1f", marginPersen)}%",
                                fontSize = 11.sp,
                                fontWeight = FontWeight.Bold,
                                color = if (marginBaru >= 0) Color(0xFF047857) else ApexRedDark,
                                modifier = Modifier.padding(horizontal = 6.dp, vertical = 2.dp)
                            )
                        }
                    }
                }

                // Info Harga Khusus Customer (Aturan 1E)
                if (specialPriceCount > 0) {
                    Surface(
                        shape = RoundedCornerShape(10.dp),
                        color = Color(0xFFFEF3C7),
                        border = androidx.compose.foundation.BorderStroke(1.dp, Color(0xFFF59E0B).copy(alpha = 0.5f)),
                        modifier = Modifier.fillMaxWidth()
                    ) {
                        Row(
                            modifier = Modifier.padding(10.dp),
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Icon(Icons.Default.Info, contentDescription = null, tint = Color(0xFFB45309), modifier = Modifier.size(16.dp))
                            Spacer(modifier = Modifier.width(8.dp))
                            Text(
                                text = "$specialPriceCount customer punya harga khusus untuk barang ini (tidak ikut berubah otomatis).",
                                fontSize = 10.sp,
                                color = Color(0xFF92400E),
                                lineHeight = 14.sp
                            )
                        }
                    }
                }

                Spacer(modifier = Modifier.height(4.dp))

                // Action Buttons
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.spacedBy(8.dp)
                ) {
                    OutlinedButton(
                        onClick = onDismiss,
                        modifier = Modifier.weight(1f),
                        shape = RoundedCornerShape(10.dp)
                    ) {
                        Text("Batal", color = textSecondary)
                    }

                    Button(
                        onClick = {
                            if (parsedJual <= 0 && parsedBeli <= 0) {
                                Toast.makeText(context, "Masukkan nominal harga yang valid", Toast.LENGTH_SHORT).show()
                                return@Button
                            }
                            isSaving = true
                            viewModel.updateProductPricesQuick(
                                kodeBarang = product.kodeBarang,
                                hargaBeli = parsedBeli,
                                hargaJual = parsedJual,
                                onSuccess = {
                                    isSaving = false
                                    Toast.makeText(context, "Harga berhasil diperbarui!", Toast.LENGTH_SHORT).show()
                                    onSuccess()
                                },
                                onError = { err ->
                                    isSaving = false
                                    Toast.makeText(context, "Gagal: $err", Toast.LENGTH_SHORT).show()
                                }
                            )
                        },
                        modifier = Modifier.weight(1f),
                        shape = RoundedCornerShape(10.dp),
                        colors = ButtonDefaults.buttonColors(containerColor = ApexRed),
                        enabled = !isSaving
                    ) {
                        if (isSaving) {
                            CircularProgressIndicator(color = Color.White, modifier = Modifier.size(16.dp), strokeWidth = 2.dp)
                        } else {
                            Text("Simpan Harga", fontWeight = FontWeight.Bold, fontSize = 12.sp)
                        }
                    }
                }
            }
        }
    }
}

// =============================================================================
// 1A-2. DIALOG BILL OF MATERIALS (BOM) / RINCIAN BIAYA HPP MODULAR
// =============================================================================

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun BomEditorDialog(
    product: ProductEntity,
    currentBom: ProductBomEntity?,
    viewModel: StockViewModel,
    cardBg: Color,
    subCardBg: Color,
    borderCol: Color,
    textPrimary: Color,
    textSecondary: Color,
    onDismiss: () -> Unit,
    onSuccess: () -> Unit
) {
    val context = LocalContext.current
    val uom = product.uomDusToPcs.takeIf { it > 0 } ?: 1000
    val hJual = product.hargaJual.takeIf { it > 0 } ?: product.harga

    // Inputs (Default from currentBom or product)
    var inputModalCup by remember {
        mutableStateOf(
            if (currentBom != null && currentBom.modalCup > 0) Formatters.formatInputRibuan(currentBom.modalCup.toLong().toString())
            else product.hargaBeli.takeIf { it > 0 }?.toLong()?.let { Formatters.formatInputRibuan(it.toString()) } ?: ""
        )
    }
    var inputModalTutup by remember {
        mutableStateOf(currentBom?.modalTutup?.takeIf { it > 0 }?.toLong()?.let { Formatters.formatInputRibuan(it.toString()) } ?: "")
    }
    var inputModalSablon by remember {
        mutableStateOf(currentBom?.modalSablon?.takeIf { it > 0 }?.toLong()?.let { Formatters.formatInputRibuan(it.toString()) } ?: "")
    }
    var inputFeeMarketing by remember {
        mutableStateOf(currentBom?.feeMarketing?.takeIf { it > 0 }?.toLong()?.let { Formatters.formatInputRibuan(it.toString()) } ?: "")
    }
    var inputOngkirEst by remember {
        mutableStateOf(currentBom?.ongkirEst?.takeIf { it > 0 }?.toLong()?.let { Formatters.formatInputRibuan(it.toString()) } ?: "")
    }
    var inputDiskon by remember {
        mutableStateOf(currentBom?.diskon?.takeIf { it > 0 }?.toLong()?.let { Formatters.formatInputRibuan(it.toString()) } ?: "")
    }
    val parsedBomNotes = remember(currentBom) {
        com.gudangku.admin.utils.BomPillarHelper.parseCustomPillars(currentBom?.catatan)
    }
    var inputCatatan by remember {
        mutableStateOf(parsedBomNotes.first)
    }
    val customPillars = remember {
        mutableStateListOf<com.gudangku.admin.utils.BomPillarHelper.CustomPillar>().apply {
            addAll(parsedBomNotes.second)
        }
    }
    var showAddPillarDialog by remember { mutableStateOf(false) }
    var newPillarCategoryName by remember { mutableStateOf("") }
    var newPillarAmount by remember { mutableStateOf("") }
    var selectedPresetCategory by remember { mutableStateOf("") }

    var isSaving by remember { mutableStateOf(false) }

    // Parse values
    val valCup = Formatters.parseInputRibuan(inputModalCup)
    val valTutup = Formatters.parseInputRibuan(inputModalTutup)
    val valSablon = Formatters.parseInputRibuan(inputModalSablon)
    val valMarketing = Formatters.parseInputRibuan(inputFeeMarketing)
    val valOngkir = Formatters.parseInputRibuan(inputOngkirEst)
    val valDiskon = Formatters.parseInputRibuan(inputDiskon)
    val customPillarsTotal = customPillars.sumOf { it.amount }

    // Kalkulasi Total HPP (6 Pilar Standar + Pilar Kustom Tambahan - Diskon)
    val calculatedHpp = maxOf(0.0, valCup + valTutup + valSablon + valMarketing + valOngkir + customPillarsTotal - valDiskon)
    val calculatedHppDus = calculatedHpp * uom

    // Kalkulasi Margin terhadap Harga Jual
    val marginPcs = hJual - calculatedHpp
    val marginDus = marginPcs * uom
    val marginPct = if (hJual > 0) (marginPcs / hJual) * 100 else 0.0
    val isMarginKritis = hJual > 0 && marginPct < 15.0

    AlertDialog(
        onDismissRequest = onDismiss,
        modifier = Modifier.fillMaxWidth().padding(horizontal = 4.dp),
        properties = DialogProperties(usePlatformDefaultWidth = false)
    ) {
        Surface(
            shape = RoundedCornerShape(16.dp),
            color = cardBg,
            border = androidx.compose.foundation.BorderStroke(1.dp, borderCol),
            modifier = Modifier
                .fillMaxWidth(0.95f)
                .padding(vertical = 16.dp)
        ) {
            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(20.dp)
                    .verticalScroll(rememberScrollState()),
                verticalArrangement = Arrangement.spacedBy(12.dp)
            ) {
                // Header
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.SpaceBetween,
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Column {
                        Text(
                            text = "Resep HPP / Bill of Materials",
                            fontSize = 16.sp,
                            fontWeight = FontWeight.Bold,
                            color = textPrimary
                        )
                        Text(
                            text = "${product.kodeBarang} - ${product.namaBarang}",
                            fontSize = 11.sp,
                            color = textSecondary
                        )
                    }
                    IconButton(onClick = onDismiss, modifier = Modifier.size(40.dp)) {
                        Icon(Icons.Default.Close, contentDescription = "Tutup", tint = textSecondary, modifier = Modifier.size(20.dp))
                    }
                }

                HorizontalDivider(color = borderCol, thickness = 0.8.dp)

                Text(
                    text = "KOMPOSISI BIAYA MODULAR (PER PCS)",
                    fontSize = 10.sp,
                    fontWeight = FontWeight.Bold,
                    color = textSecondary,
                    letterSpacing = 1.sp
                )

                // 1. Modal Cup
                OutlinedTextField(
                    value = inputModalCup,
                    onValueChange = { inputModalCup = Formatters.formatInputRibuan(it) },
                    label = { Text("1. Modal Cup / Polos (Rp/pcs)") },
                    placeholder = { Text("Contoh: 500") },
                    prefix = { Text("Rp ", color = textSecondary) },
                    singleLine = true,
                    keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number),
                    modifier = Modifier.fillMaxWidth(),
                    shape = RoundedCornerShape(10.dp)
                )

                // 2. Modal Tutup
                OutlinedTextField(
                    value = inputModalTutup,
                    onValueChange = { inputModalTutup = Formatters.formatInputRibuan(it) },
                    label = { Text("2. Modal Tutup Lid (Rp/pcs)") },
                    placeholder = { Text("Contoh: 200") },
                    prefix = { Text("Rp ", color = textSecondary) },
                    singleLine = true,
                    keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number),
                    modifier = Modifier.fillMaxWidth(),
                    shape = RoundedCornerShape(10.dp)
                )

                // 3. Modal Sablon / Tinta
                OutlinedTextField(
                    value = inputModalSablon,
                    onValueChange = { inputModalSablon = Formatters.formatInputRibuan(it) },
                    label = { Text("3. Modal Cetak Sablon / Tinta (Rp/pcs)") },
                    placeholder = { Text("Contoh: 30") },
                    prefix = { Text("Rp ", color = textSecondary) },
                    singleLine = true,
                    keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number),
                    modifier = Modifier.fillMaxWidth(),
                    shape = RoundedCornerShape(10.dp)
                )

                // 4. Fee Marketing
                OutlinedTextField(
                    value = inputFeeMarketing,
                    onValueChange = { inputFeeMarketing = Formatters.formatInputRibuan(it) },
                    label = { Text("4. Fee Marketing (Rp/pcs)") },
                    placeholder = { Text("Contoh: 35") },
                    prefix = { Text("Rp ", color = textSecondary) },
                    singleLine = true,
                    keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number),
                    modifier = Modifier.fillMaxWidth(),
                    shape = RoundedCornerShape(10.dp)
                )

                // 5. Ongkir Logistik Pabrik
                OutlinedTextField(
                    value = inputOngkirEst,
                    onValueChange = { inputOngkirEst = Formatters.formatInputRibuan(it) },
                    label = { Text("5. Estimasi Ongkir Pabrik / Logistik (Rp/pcs)") },
                    placeholder = { Text("Contoh: 40") },
                    prefix = { Text("Rp ", color = textSecondary) },
                    singleLine = true,
                    keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number),
                    modifier = Modifier.fillMaxWidth(),
                    shape = RoundedCornerShape(10.dp)
                )

                // 6. Diskon / Potongan
                OutlinedTextField(
                    value = inputDiskon,
                    onValueChange = { inputDiskon = Formatters.formatInputRibuan(it) },
                    label = { Text("6. Diskon / Potongan Vendor (Rp/pcs)") },
                    placeholder = { Text("Contoh: 0") },
                    prefix = { Text("Rp ", color = textSecondary) },
                    singleLine = true,
                    keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number),
                    modifier = Modifier.fillMaxWidth(),
                    shape = RoundedCornerShape(10.dp)
                )

                // Pilar Biaya Tambahan Kustom (Proper & Simetris)
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.SpaceBetween,
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Text(
                        text = "BIAYA TAMBAHAN KUSTOM",
                        fontSize = 10.sp,
                        fontWeight = FontWeight.Bold,
                        color = textSecondary,
                        letterSpacing = 1.sp
                    )
                    FilledTonalButton(
                        onClick = {
                            newPillarCategoryName = ""
                            newPillarAmount = ""
                            selectedPresetCategory = ""
                            showAddPillarDialog = true
                        },
                        shape = RoundedCornerShape(8.dp),
                        colors = ButtonDefaults.filledTonalButtonColors(
                            containerColor = ApexRed.copy(alpha = 0.1f),
                            contentColor = ApexRed
                        ),
                        contentPadding = PaddingValues(horizontal = 10.dp, vertical = 0.dp),
                        modifier = Modifier.height(32.dp)
                    ) {
                        Icon(Icons.Default.Add, contentDescription = null, modifier = Modifier.size(14.dp))
                        Spacer(modifier = Modifier.width(4.dp))
                        Text("Tambah Kategori", fontSize = 11.sp, fontWeight = FontWeight.Bold)
                    }
                }

                if (customPillars.isEmpty()) {
                    Surface(
                        shape = RoundedCornerShape(8.dp),
                        color = subCardBg.copy(alpha = 0.6f),
                        border = androidx.compose.foundation.BorderStroke(0.6.dp, borderCol.copy(alpha = 0.5f)),
                        modifier = Modifier.fillMaxWidth()
                    ) {
                        Row(
                            modifier = Modifier.padding(10.dp),
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(8.dp)
                        ) {
                            Icon(Icons.Default.Info, contentDescription = null, tint = textSecondary, modifier = Modifier.size(16.dp))
                            Text(
                                text = "Belum ada pilar tambahan. Tekan '+ Tambah Pilar' untuk kategori biaya Dus Master, Sedotan, Upah Packing, dll.",
                                fontSize = 11.sp,
                                color = textSecondary
                            )
                        }
                    }
                } else {
                    customPillars.forEachIndexed { index, pillar ->
                        Surface(
                            shape = RoundedCornerShape(10.dp),
                            color = subCardBg,
                            border = androidx.compose.foundation.BorderStroke(1.dp, borderCol),
                            modifier = Modifier.fillMaxWidth()
                        ) {
                            Row(
                                modifier = Modifier.padding(horizontal = 12.dp, vertical = 8.dp),
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.SpaceBetween
                            ) {
                                Column(modifier = Modifier.weight(1f)) {
                                    Text(
                                        text = "${index + 7}. ${pillar.name}",
                                        fontSize = 12.sp,
                                        fontWeight = FontWeight.Bold,
                                        color = textPrimary
                                    )
                                    Text(
                                        text = "${Formatters.formatRupiah(pillar.amount)} / pcs",
                                        fontSize = 11.sp,
                                        fontWeight = FontWeight.SemiBold,
                                        color = StitchPrimary
                                    )
                                }
                                IconButton(
                                    onClick = { customPillars.removeAt(index) },
                                    modifier = Modifier.size(28.dp)
                                ) {
                                    Icon(Icons.Default.Delete, contentDescription = "Hapus", tint = ApexRed, modifier = Modifier.size(16.dp))
                                }
                            }
                        }
                    }
                }

                // 7. Catatan
                OutlinedTextField(
                    value = inputCatatan,
                    onValueChange = { inputCatatan = it },
                    label = { Text("Catatan / Spesifikasi Bahan") },
                    placeholder = { Text("Misal: Tinta hitam glosy, supplier Arthamas") },
                    singleLine = false,
                    maxLines = 2,
                    modifier = Modifier.fillMaxWidth(),
                    shape = RoundedCornerShape(10.dp)
                )

                // Live Preview Card (Hasil Perhitungan Real-Time)
                Surface(
                    shape = RoundedCornerShape(12.dp),
                    color = subCardBg,
                    border = androidx.compose.foundation.BorderStroke(1.dp, borderCol),
                    modifier = Modifier.fillMaxWidth()
                ) {
                    Column(modifier = Modifier.padding(12.dp)) {
                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            horizontalArrangement = Arrangement.SpaceBetween,
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Column {
                                Text("Total HPP Hasil Resep", fontSize = 11.sp, color = textSecondary)
                                Text(
                                    text = "${Formatters.formatRupiah(calculatedHpp)} / pcs",
                                    fontSize = 15.sp,
                                    fontWeight = FontWeight.Bold,
                                    color = textPrimary
                                )
                                Text(
                                    text = "(${Formatters.formatRupiah(calculatedHppDus)} / dus)",
                                    fontSize = 11.sp,
                                    color = textSecondary
                                )
                            }
                            Column(horizontalAlignment = Alignment.End) {
                                Text("Harga Jual Customer", fontSize = 11.sp, color = textSecondary)
                                Text(
                                    text = "${Formatters.formatRupiah(hJual)} / pcs",
                                    fontSize = 13.sp,
                                    fontWeight = FontWeight.SemiBold,
                                    color = StitchPrimary
                                )
                            }
                        }

                        Spacer(modifier = Modifier.height(8.dp))
                        HorizontalDivider(color = borderCol.copy(alpha = 0.5f), thickness = 0.5.dp)
                        Spacer(modifier = Modifier.height(8.dp))

                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            horizontalArrangement = Arrangement.SpaceBetween,
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Column {
                                Text("Margin Keuntungan", fontSize = 10.sp, color = textSecondary)
                                Text(
                                    text = "${Formatters.formatRupiah(marginPcs)}/pcs (${Formatters.formatRupiah(marginDus)}/dus)",
                                    fontSize = 12.sp,
                                    fontWeight = FontWeight.Bold,
                                    color = if (marginPcs >= 0) AccentEmerald else ApexRed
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
                                    color = if (isMarginKritis) BadgeRedText else if (marginPct >= 20.0) BadgeSuccessText else BadgeAmberText,
                                    modifier = Modifier.padding(horizontal = 6.dp, vertical = 3.dp)
                                )
                            }
                        }

                        if (isMarginKritis) {
                            Spacer(modifier = Modifier.height(8.dp))
                            Row(verticalAlignment = Alignment.CenterVertically) {
                                Icon(Icons.Default.Warning, contentDescription = null, tint = ApexRed, modifier = Modifier.size(14.dp))
                                Spacer(modifier = Modifier.width(4.dp))
                                Text(
                                    text = "Perhatian: Margin di bawah 15% rentan tergerus ongkir!",
                                    fontSize = 10.sp,
                                    fontWeight = FontWeight.Bold,
                                    color = ApexRed
                                )
                            }
                        }
                    }
                }

                // Action Buttons
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.spacedBy(8.dp)
                ) {
                    OutlinedButton(
                        onClick = onDismiss,
                        modifier = Modifier.weight(1f),
                        shape = RoundedCornerShape(10.dp)
                    ) {
                        Text("Batal", color = textSecondary)
                    }

                    Button(
                        onClick = {
                            if (calculatedHpp <= 0.0) {
                                Toast.makeText(context, "Komposisi biaya tidak boleh 0!", Toast.LENGTH_SHORT).show()
                                return@Button
                            }
                            isSaving = true
                            val encodedCatatan = com.gudangku.admin.utils.BomPillarHelper.encodeCustomPillars(inputCatatan, customPillars)
                            val bom = ProductBomEntity(
                                kodeBarang = product.kodeBarang,
                                modalCup = valCup,
                                modalTutup = valTutup,
                                modalSablon = valSablon,
                                feeMarketing = valMarketing,
                                ongkirEst = valOngkir,
                                diskon = valDiskon,
                                totalHpp = calculatedHpp,
                                catatan = encodedCatatan.ifEmpty { null },
                                updatedAt = System.currentTimeMillis()
                            )
                            viewModel.saveProductBom(
                                bom = bom,
                                onSuccess = {
                                    isSaving = false
                                    Toast.makeText(context, "Resep HPP & BOM berhasil disimpan!", Toast.LENGTH_SHORT).show()
                                    onSuccess()
                                },
                                onError = { err ->
                                    isSaving = false
                                    Toast.makeText(context, "Gagal: $err", Toast.LENGTH_SHORT).show()
                                }
                            )
                        },
                        modifier = Modifier.weight(1f),
                        shape = RoundedCornerShape(10.dp),
                        colors = ButtonDefaults.buttonColors(containerColor = ApexRed),
                        enabled = !isSaving
                    ) {
                        if (isSaving) {
                            CircularProgressIndicator(color = Color.White, modifier = Modifier.size(16.dp), strokeWidth = 2.dp)
                        } else {
                            Text("Simpan Resep", fontWeight = FontWeight.Bold, fontSize = 12.sp)
                        }
                    }
                }
            }
        }
    }

    if (showAddPillarDialog) {
        AlertDialog(
            onDismissRequest = { showAddPillarDialog = false },
            title = {
                Text("Tambah Kategori Pilar Biaya", fontSize = 15.sp, fontWeight = FontWeight.Bold, color = textPrimary)
            },
            text = {
                Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    Text("Pilih rekomendasi kategori atau ketik baru:", fontSize = 11.sp, color = textSecondary)

                    // Rekomendasi Chips (Scrollable Horizontal)
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .horizontalScroll(rememberScrollState()),
                        horizontalArrangement = Arrangement.spacedBy(6.dp)
                    ) {
                        com.gudangku.admin.utils.BomPillarHelper.PRESET_CATEGORIES.forEach { preset ->
                            val isSelected = selectedPresetCategory == preset
                            FilterChip(
                                selected = isSelected,
                                onClick = {
                                    selectedPresetCategory = preset
                                    newPillarCategoryName = preset
                                },
                                label = { Text(preset, fontSize = 10.sp) }
                            )
                        }
                    }

                    OutlinedTextField(
                        value = newPillarCategoryName,
                        onValueChange = {
                            newPillarCategoryName = it
                            if (it != selectedPresetCategory) selectedPresetCategory = ""
                        },
                        label = { Text("Nama Kategori Pilar Biaya") },
                        placeholder = { Text("Misal: Dus Master, Upah Packing") },
                        singleLine = true,
                        modifier = Modifier.fillMaxWidth(),
                        shape = RoundedCornerShape(10.dp)
                    )

                    OutlinedTextField(
                        value = newPillarAmount,
                        onValueChange = { newPillarAmount = Formatters.formatInputRibuan(it) },
                        label = { Text("Nominal Biaya (Rp/pcs)") },
                        placeholder = { Text("Misal: 25") },
                        prefix = { Text("Rp ", color = textSecondary) },
                        singleLine = true,
                        keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number),
                        modifier = Modifier.fillMaxWidth(),
                        shape = RoundedCornerShape(10.dp)
                    )
                }
            },
            confirmButton = {
                Button(
                    onClick = {
                        val amountVal = Formatters.parseInputRibuan(newPillarAmount)
                        val trimmedName = newPillarCategoryName.trim()
                        if (trimmedName.isEmpty()) {
                            Toast.makeText(context, "Nama kategori pilar tidak boleh kosong!", Toast.LENGTH_SHORT).show()
                            return@Button
                        }
                        if (amountVal <= 0.0) {
                            Toast.makeText(context, "Nominal biaya harus lebih dari 0!", Toast.LENGTH_SHORT).show()
                            return@Button
                        }
                        customPillars.add(com.gudangku.admin.utils.BomPillarHelper.CustomPillar(name = trimmedName, amount = amountVal))
                        showAddPillarDialog = false
                    },
                    colors = ButtonDefaults.buttonColors(containerColor = ApexRed)
                ) {
                    Text("Tambah")
                }
            },
            dismissButton = {
                TextButton(onClick = { showAddPillarDialog = false }) {
                    Text("Batal")
                }
            }
        )
    }
}

// =============================================================================
// 1B. PREVIEW IMPORT EXCEL MODE "UPDATE HARGA"
// =============================================================================

@Composable
fun ExcelPriceUpdatePreviewDialog(
    parseResult: PriceUpdateParseResult,
    viewModel: StockViewModel,
    cardBg: Color,
    subCardBg: Color,
    borderCol: Color,
    textPrimary: Color,
    textSecondary: Color,
    textTertiary: Color,
    onDismiss: () -> Unit,
    onApplied: (count: Int) -> Unit
) {
    val context = LocalContext.current
    val items = remember { mutableStateListOf<PriceUpdateItemPreview>().apply { addAll(parseResult.changedRows) } }
    var searchQuery by remember { mutableStateOf("") }
    var isApplying by remember { mutableStateOf(false) }

    val allSelected = items.isNotEmpty() && items.all { it.isSelected }
    val selectedCount = items.count { it.isSelected }

    val filteredItems = items.filter { item ->
        searchQuery.isEmpty() ||
                item.kodeBarang.contains(searchQuery, ignoreCase = true) ||
                item.namaBarang.contains(searchQuery, ignoreCase = true)
    }

    Dialog(
        onDismissRequest = onDismiss,
        properties = DialogProperties(usePlatformDefaultWidth = false)
    ) {
        Card(
            modifier = Modifier
                .fillMaxWidth(0.95f)
                .fillMaxHeight(0.92f)
                .padding(8.dp),
            shape = RoundedCornerShape(18.dp),
            colors = CardDefaults.cardColors(containerColor = cardBg)
        ) {
            Column(
                modifier = Modifier
                    .fillMaxSize()
                    .padding(16.dp),
                verticalArrangement = Arrangement.spacedBy(10.dp)
            ) {
                // Header
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.SpaceBetween,
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Box(
                            modifier = Modifier
                                .size(36.dp)
                                .clip(RoundedCornerShape(8.dp))
                                .background(ApexRedContainer),
                            contentAlignment = Alignment.Center
                        ) {
                            Icon(Icons.Default.PriceCheck, contentDescription = null, tint = ApexRedDark, modifier = Modifier.size(20.dp))
                        }
                        Spacer(modifier = Modifier.width(10.dp))
                        Column {
                            Text(
                                text = "Preview Update Harga Master",
                                fontSize = 15.sp,
                                fontWeight = FontWeight.Bold,
                                color = textPrimary
                            )
                            Text(
                                text = "Hanya kolom harga yang diupdate (stok tetap aman)",
                                fontSize = 11.sp,
                                color = textSecondary
                            )
                        }
                    }
                    IconButton(onClick = onDismiss, modifier = Modifier.size(24.dp)) {
                        Icon(Icons.Default.Close, contentDescription = "Tutup", tint = textSecondary)
                    }
                }

                HorizontalDivider(color = borderCol, thickness = 0.8.dp)

                // KPI Summary Banner (1B: "N baris berubah, M tidak dikenal, K tidak berubah")
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.spacedBy(6.dp)
                ) {
                    // Changed
                    Surface(
                        shape = RoundedCornerShape(10.dp),
                        color = Color(0xFFEFF6FF),
                        border = androidx.compose.foundation.BorderStroke(1.dp, Color(0xFFBFDBFE)),
                        modifier = Modifier.weight(1f)
                    ) {
                        Column(modifier = Modifier.padding(8.dp)) {
                            Text("BERUBAH", fontSize = 9.sp, fontWeight = FontWeight.Bold, color = Color(0xFF1D4ED8))
                            Text("${items.size}", fontSize = 15.sp, fontWeight = FontWeight.Bold, color = Color(0xFF1E40AF))
                            Text("Akan Diupdate", fontSize = 9.sp, color = textSecondary)
                        }
                    }

                    // Unknown
                    Surface(
                        shape = RoundedCornerShape(10.dp),
                        color = if (parseResult.unknownCodes.isNotEmpty()) Color(0xFFFEF2F2) else subCardBg,
                        border = androidx.compose.foundation.BorderStroke(1.dp, if (parseResult.unknownCodes.isNotEmpty()) Color(0xFFFECACA) else borderCol),
                        modifier = Modifier.weight(1f)
                    ) {
                        Column(modifier = Modifier.padding(8.dp)) {
                            Text("TIDAK DIKENAL", fontSize = 9.sp, fontWeight = FontWeight.Bold, color = if (parseResult.unknownCodes.isNotEmpty()) ApexRed else textTertiary)
                            Text("${parseResult.unknownCodes.size}", fontSize = 15.sp, fontWeight = FontWeight.Bold, color = if (parseResult.unknownCodes.isNotEmpty()) ApexRed else textSecondary)
                            Text("Dilewati", fontSize = 9.sp, color = textSecondary)
                        }
                    }

                    // Unchanged
                    Surface(
                        shape = RoundedCornerShape(10.dp),
                        color = subCardBg,
                        border = androidx.compose.foundation.BorderStroke(1.dp, borderCol),
                        modifier = Modifier.weight(1f)
                    ) {
                        Column(modifier = Modifier.padding(8.dp)) {
                            Text("SAMA / TIDAK BERUBAH", fontSize = 9.sp, fontWeight = FontWeight.Bold, color = textTertiary)
                            Text("${parseResult.unchangedCount}", fontSize = 15.sp, fontWeight = FontWeight.Bold, color = textSecondary)
                            Text("Aman", fontSize = 9.sp, color = textSecondary)
                        }
                    }
                }

                // Search & Select All row
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.SpaceBetween,
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    OutlinedTextField(
                        value = searchQuery,
                        onValueChange = { searchQuery = it },
                        placeholder = { Text("Cari kode / nama...", fontSize = 11.sp) },
                        leadingIcon = { Icon(Icons.Default.Search, contentDescription = null, modifier = Modifier.size(16.dp)) },
                        modifier = Modifier
                            .weight(1f)
                            .height(46.dp),
                        singleLine = true,
                        shape = RoundedCornerShape(8.dp)
                    )

                    Spacer(modifier = Modifier.width(10.dp))

                    Row(
                        modifier = Modifier
                            .clickable {
                                val target = !allSelected
                                items.indices.forEach { idx ->
                                    items[idx] = items[idx].copy(isSelected = target)
                                }
                            }
                            .padding(4.dp),
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Checkbox(
                            checked = allSelected,
                            onCheckedChange = { chk ->
                                items.indices.forEach { idx ->
                                    items[idx] = items[idx].copy(isSelected = chk)
                                }
                            },
                            colors = CheckboxDefaults.colors(checkedColor = ApexRed)
                        )
                        Text("Pilih Semua", fontSize = 11.sp, fontWeight = FontWeight.Medium, color = textPrimary)
                    }
                }

                // Table / List of items
                if (items.isEmpty()) {
                    Box(
                        modifier = Modifier
                            .weight(1f)
                            .fillMaxWidth(),
                        contentAlignment = Alignment.Center
                    ) {
                        Text(
                            text = "Tidak ada harga barang yang berubah di file ini.",
                            fontSize = 12.sp,
                            color = textSecondary
                        )
                    }
                } else {
                    LazyColumn(
                        modifier = Modifier.weight(1f),
                        verticalArrangement = Arrangement.spacedBy(8.dp)
                    ) {
                        itemsIndexed(filteredItems) { _, item ->
                            val actualIndex = items.indexOfFirst { it.kodeBarang == item.kodeBarang }

                            Surface(
                                shape = RoundedCornerShape(10.dp),
                                color = if (item.isMencurigakan) Color(0xFFFEF2F2) else subCardBg,
                                border = androidx.compose.foundation.BorderStroke(
                                    1.dp,
                                    if (item.isMencurigakan) Color(0xFFFECACA) else borderCol
                                ),
                                modifier = Modifier.fillMaxWidth()
                            ) {
                                Row(
                                    modifier = Modifier
                                        .fillMaxWidth()
                                        .padding(10.dp),
                                    verticalAlignment = Alignment.Top
                                ) {
                                    Checkbox(
                                        checked = item.isSelected,
                                        onCheckedChange = { checked ->
                                            if (actualIndex != -1) {
                                                items[actualIndex] = items[actualIndex].copy(isSelected = checked)
                                            }
                                        },
                                        colors = CheckboxDefaults.colors(checkedColor = ApexRed),
                                        modifier = Modifier.padding(end = 4.dp)
                                    )

                                    Column(modifier = Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(3.dp)) {
                                        Row(
                                            modifier = Modifier.fillMaxWidth(),
                                            horizontalArrangement = Arrangement.SpaceBetween,
                                            verticalAlignment = Alignment.CenterVertically
                                        ) {
                                            Text(
                                                text = item.kodeBarang,
                                                fontFamily = FontFamily.Monospace,
                                                fontSize = 11.sp,
                                                fontWeight = FontWeight.Bold,
                                                color = ApexRed
                                            )
                                            if (item.isMencurigakan) {
                                                Surface(
                                                    shape = RoundedCornerShape(4.dp),
                                                    color = ApexRedContainer
                                                ) {
                                                    Row(
                                                        modifier = Modifier.padding(horizontal = 6.dp, vertical = 2.dp),
                                                        verticalAlignment = Alignment.CenterVertically
                                                    ) {
                                                        Icon(Icons.Default.Warning, contentDescription = null, tint = ApexRedDark, modifier = Modifier.size(10.dp))
                                                        Spacer(modifier = Modifier.width(3.dp))
                                                        Text("PERIKSA", fontSize = 8.sp, fontWeight = FontWeight.Bold, color = ApexRedDark)
                                                    }
                                                }
                                            }
                                        }

                                        Text(
                                            text = item.namaBarang,
                                            fontSize = 12.sp,
                                            fontWeight = FontWeight.Bold,
                                            color = textPrimary,
                                            maxLines = 1
                                        )

                                        // Beli Comparison
                                        if (item.isBeliChanged) {
                                            val sign = if (item.persenBeli >= 0) "+" else ""
                                            Row(
                                                modifier = Modifier.fillMaxWidth(),
                                                horizontalArrangement = Arrangement.SpaceBetween
                                            ) {
                                                Text("Harga Beli:", fontSize = 10.sp, color = textSecondary)
                                                Text(
                                                    text = "${Formatters.formatRupiah(item.hargaBeliLama)} -> ${Formatters.formatRupiah(item.hargaBeliBaru)} ($sign${String.format(java.util.Locale.US, "%.0f", item.persenBeli)}%)",
                                                    fontSize = 10.sp,
                                                    fontWeight = FontWeight.Bold,
                                                    color = if (item.persenBeli > 0) ApexRed else AccentEmerald
                                                )
                                            }
                                        }

                                        // Jual Comparison
                                        if (item.isJualChanged) {
                                            val sign = if (item.persenJual >= 0) "+" else ""
                                            Row(
                                                modifier = Modifier.fillMaxWidth(),
                                                horizontalArrangement = Arrangement.SpaceBetween
                                            ) {
                                                Text("Harga Jual:", fontSize = 10.sp, color = textSecondary)
                                                Text(
                                                    text = "${Formatters.formatRupiah(item.hargaJualLama)} -> ${Formatters.formatRupiah(item.hargaJualBaru)} ($sign${String.format(java.util.Locale.US, "%.0f", item.persenJual)}%)",
                                                    fontSize = 10.sp,
                                                    fontWeight = FontWeight.Bold,
                                                    color = if (item.persenJual > 0) AccentEmerald else ApexRed
                                                )
                                            }
                                        }

                                        // Warning Details
                                        if (item.isMencurigakan) {
                                            Text(
                                                text = "⚠️ ${item.alasanMencurigakan}",
                                                fontSize = 9.sp,
                                                fontWeight = FontWeight.Bold,
                                                color = ApexRed
                                            )
                                        }

                                        // Special price customer info
                                        if (item.customerSpecialPriceCount > 0) {
                                            Text(
                                                text = "ℹ️ ${item.customerSpecialPriceCount} customer punya harga khusus",
                                                fontSize = 9.sp,
                                                color = Color(0xFFB45309)
                                            )
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                HorizontalDivider(color = borderCol, thickness = 0.8.dp)

                // Bottom Buttons
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.spacedBy(10.dp)
                ) {
                    OutlinedButton(
                        onClick = onDismiss,
                        modifier = Modifier.weight(1f),
                        shape = RoundedCornerShape(10.dp)
                    ) {
                        Text("Batal", color = textSecondary)
                    }

                    Button(
                        onClick = {
                            val selectedItems = items.filter { it.isSelected }
                            if (selectedItems.isEmpty()) {
                                Toast.makeText(context, "Pilih minimal 1 baris untuk diupdate", Toast.LENGTH_SHORT).show()
                                return@Button
                            }
                            isApplying = true
                            viewModel.applyPriceUpdates(
                                items = selectedItems,
                                onSuccess = { count ->
                                    isApplying = false
                                    Toast.makeText(context, "Berhasil mengupdate harga $count barang!", Toast.LENGTH_LONG).show()
                                    onApplied(count)
                                },
                                onError = { err ->
                                    isApplying = false
                                    Toast.makeText(context, "Gagal: $err", Toast.LENGTH_LONG).show()
                                }
                            )
                        },
                        modifier = Modifier.weight(1.5f),
                        shape = RoundedCornerShape(10.dp),
                        colors = ButtonDefaults.buttonColors(containerColor = ApexRed),
                        enabled = !isApplying && selectedCount > 0
                    ) {
                        if (isApplying) {
                            CircularProgressIndicator(color = Color.White, modifier = Modifier.size(16.dp), strokeWidth = 2.dp)
                            Spacer(modifier = Modifier.width(6.dp))
                            Text("Menyimpan...", fontSize = 12.sp)
                        } else {
                            Icon(Icons.Default.Save, contentDescription = null, modifier = Modifier.size(16.dp))
                            Spacer(modifier = Modifier.width(6.dp))
                            Text("Terapkan ($selectedCount Barang)", fontWeight = FontWeight.Bold, fontSize = 12.sp)
                        }
                    }
                }
            }
        }
    }
}
