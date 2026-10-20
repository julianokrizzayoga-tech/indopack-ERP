package com.gudangku.admin.ui.screens.stock

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.ArrowDropDown
import androidx.compose.material.icons.filled.Check
import androidx.compose.material.icons.filled.Close
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.scale
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import com.gudangku.admin.data.local.entities.ProductEntity
import com.gudangku.admin.ui.components.CategoryTabBar
import com.gudangku.admin.ui.screens.invoices.stitchTextFieldColors
import com.gudangku.admin.ui.screens.invoices.stitchTextFieldStyle
import com.gudangku.admin.ui.screens.invoices.stitchLabel
import com.gudangku.admin.ui.screens.invoices.stitchPlaceholder
import com.gudangku.admin.ui.theme.*
import com.gudangku.admin.utils.Formatters

// =============================================================================
// REUSABLE COMPOSABLE: Dropdown with autocomplete + "Tambah Baru" inline
// =============================================================================

@Composable
private fun formFieldLabel(
    text: String,
    c: Color
): @Composable () -> Unit = {
    androidx.compose.material3.Text(
        text = text,
        color = c.copy(alpha = 0.7f),
        fontSize = 11.sp,
        maxLines = 1,
        overflow = androidx.compose.ui.text.style.TextOverflow.Ellipsis
    )
}

/**
 * A dropdown field that:
 * 1. Shows existing lookup values from master_lookups (filtered by typing)
 * 2. Has a "+ Tambah Baru" entry at the bottom
 * 3. Clicking "Tambah Baru" opens a small inline dialog to insert a new value
 *
 * @param value             current selected value
 * @param onValueChange     callback when value changes (selection or typed)
 * @param label             field label text
 * @param lookupOptions     list of existing lookup names from ViewModel
 * @param lookupCategory    the master_lookups kategori (e.g. "MATERIAL")
 * @param onSaveLookup      callback to save a new lookup (kategori, nama, onDone)
 * @param textPrimary       theme text color
 * @param subCardBg         theme sub-card background
 * @param modifier          modifier for the field
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun LookupDropdownField(
    value: String,
    onValueChange: (String) -> Unit,
    label: String,
    lookupOptions: List<String>,
    lookupCategory: String,
    onSaveLookup: (kategori: String, nama: String, onDone: () -> Unit) -> Unit,
    textPrimary: Color,
    subCardBg: Color,
    modifier: Modifier = Modifier,
    placeholder: String = ""
) {
    var expanded by remember { mutableStateOf(false) }
    var filterText by remember { mutableStateOf(value) }
    var showAddDialog by remember { mutableStateOf(false) }

    // Sync filterText only when external value actually changes to something different
    LaunchedEffect(value) {
        if (value != filterText && !expanded) {
            filterText = value
        }
    }

    val filteredOptions = remember(lookupOptions, filterText) {
        if (filterText.isBlank()) {
            lookupOptions
        } else {
            val matches = lookupOptions.filter { it.contains(filterText, ignoreCase = true) }
            if (matches.isNotEmpty()) matches else lookupOptions
        }
    }

    ExposedDropdownMenuBox(
        expanded = expanded,
        onExpandedChange = { expanded = it },
        modifier = modifier
    ) {
        OutlinedTextField(
            value = filterText,
            onValueChange = { typed ->
                filterText = typed
                onValueChange(typed)
                if (expanded) expanded = false
            },
            label = formFieldLabel(label, textPrimary),
            placeholder = if (placeholder.isNotEmpty()) stitchPlaceholder(placeholder, textPrimary) else null,
            trailingIcon = {
                ExposedDropdownMenuDefaults.TrailingIcon(expanded = expanded)
            },
            modifier = Modifier
                .menuAnchor()
                .fillMaxWidth(),
            textStyle = stitchTextFieldStyle(textPrimary),
            colors = stitchTextFieldColors(textPrimary, subCardBg),
            singleLine = true
        )

        ExposedDropdownMenu(
            expanded = expanded && (filteredOptions.isNotEmpty() || lookupOptions.isNotEmpty()),
            onDismissRequest = { expanded = false }
        ) {
            filteredOptions.forEach { option ->
                val isSelected = option.equals(value, ignoreCase = true)
                DropdownMenuItem(
                    text = {
                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            horizontalArrangement = Arrangement.SpaceBetween,
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Text(
                                text = option,
                                color = if (isSelected) ApexRed else textPrimary,
                                fontWeight = if (isSelected) FontWeight.Bold else FontWeight.Normal
                            )
                            if (isSelected) {
                                Icon(
                                    Icons.Default.Check,
                                    contentDescription = null,
                                    tint = ApexRed,
                                    modifier = Modifier.size(16.dp)
                                )
                            }
                        }
                    },
                    onClick = {
                        filterText = option
                        onValueChange(option)
                        expanded = false
                    }
                )
            }

            // Divider before "Tambah Baru"
            if (filteredOptions.isNotEmpty()) {
                HorizontalDivider(modifier = Modifier.padding(horizontal = 8.dp))
            }

            // "+ Tambah Baru" option
            DropdownMenuItem(
                text = {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Icon(
                            Icons.Default.Add,
                            contentDescription = null,
                            tint = ApexRed,
                            modifier = Modifier.size(18.dp)
                        )
                        Spacer(modifier = Modifier.width(6.dp))
                        Text(
                            "+ Tambah Baru",
                            color = ApexRed,
                            fontWeight = FontWeight.SemiBold,
                            fontSize = 13.sp
                        )
                    }
                },
                onClick = {
                    expanded = false
                    showAddDialog = true
                }
            )
        }
    }

    // Inline "Add New" dialog
    if (showAddDialog) {
        AddNewLookupDialog(
            kategori = lookupCategory,
            labelHint = label,
            onDismiss = { showAddDialog = false },
            onSave = { newName ->
                onSaveLookup(lookupCategory, newName) {
                    filterText = newName
                    onValueChange(newName)
                    showAddDialog = false
                }
            },
            textPrimary = textPrimary,
            subCardBg = subCardBg
        )
    }
}

@Composable
fun AddNewLookupDialog(
    kategori: String,
    labelHint: String,
    onDismiss: () -> Unit,
    onSave: (String) -> Unit,
    textPrimary: Color,
    subCardBg: Color
) {
    val isDark = MaterialTheme.colorScheme.background.red < 0.5f
    val cardBg = if (isDark) CardDark else Color.White

    var newValue by remember { mutableStateOf("") }
    var errorMsg by remember { mutableStateOf<String?>(null) }

    Dialog(onDismissRequest = onDismiss) {
        Card(
            modifier = Modifier
                .fillMaxWidth()
                .padding(16.dp),
            shape = RoundedCornerShape(12.dp),
            colors = CardDefaults.cardColors(containerColor = cardBg)
        ) {
            Column(
                modifier = Modifier.padding(20.dp),
                verticalArrangement = Arrangement.spacedBy(12.dp)
            ) {
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.SpaceBetween,
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Text(
                        "Tambah $labelHint Baru",
                        style = MaterialTheme.typography.titleSmall.copy(
                            fontWeight = FontWeight.Bold,
                            color = textPrimary
                        )
                    )
                    IconButton(onClick = onDismiss, modifier = Modifier.size(24.dp)) {
                        Icon(Icons.Default.Close, contentDescription = "Tutup", tint = textPrimary)
                    }
                }

                OutlinedTextField(
                    value = newValue,
                    onValueChange = {
                        newValue = it.uppercase()
                        errorMsg = null
                    },
                    label = stitchLabel("Nama $labelHint", textPrimary),
                    placeholder = stitchPlaceholder("Masukkan nama baru…", textPrimary),
                    modifier = Modifier.fillMaxWidth(),
                    textStyle = stitchTextFieldStyle(textPrimary),
                    colors = stitchTextFieldColors(textPrimary, subCardBg),
                    singleLine = true
                )

                if (errorMsg != null) {
                    Text(
                        text = errorMsg!!,
                        color = ApexRed,
                        style = MaterialTheme.typography.bodySmall
                    )
                }

                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.spacedBy(10.dp)
                ) {
                    OutlinedButton(
                        onClick = onDismiss,
                        modifier = Modifier.weight(1f)
                    ) {
                        Text("Batal")
                    }
                    Button(
                        onClick = {
                            val trimmed = newValue.trim()
                            if (trimmed.isBlank()) {
                                errorMsg = "Nama tidak boleh kosong"
                                return@Button
                            }
                            onSave(trimmed)
                        },
                        modifier = Modifier.weight(1f),
                        colors = ButtonDefaults.buttonColors(containerColor = ApexRed)
                    ) {
                        Text("Simpan", color = Color.White)
                    }
                }
            }
        }
    }
}

// =============================================================================
// PRODUCT FORM DIALOG — with auto-generate Kode & Nama + lookup dropdowns
// =============================================================================

@Composable
fun ProductFormDialog(
    productToEdit: ProductEntity? = null,
    isDuplicate: Boolean = false,
    materialOptions: List<String> = emptyList(),
    warnaOptions: List<String> = emptyList(),
    bottomTypeOptions: List<String> = emptyList(),
    merkOptions: List<String> = emptyList(),
    ukuranOptions: List<String> = emptyList(),
    modelOptions: List<String> = emptyList(),
    kategoriOptions: List<String> = emptyList(),
    onSaveLookup: (kategori: String, nama: String, onDone: () -> Unit) -> Unit = { _, _, _ -> },
    onGenerateNextModel: (suspend (material: String, ukuran: String, kategori: String) -> String)? = null,
    onDismiss: () -> Unit,
    onSave: (ProductEntity, Boolean) -> Unit
) {
    val isDark = MaterialTheme.colorScheme.background.red < 0.5f
    val cardBg = if (isDark) CardDark else Color.White
    val subCardBg = if (isDark) CardDarkElevated else SurfaceContainerLow
    val textPrimary = MaterialTheme.colorScheme.onBackground
    val textSecondary = if (isDark) TextSecondary else TextSecondaryLight

    var isNewProduct = productToEdit == null || isDuplicate
    var isAutoGenerate by remember { mutableStateOf(isNewProduct) }

    var kode by remember { mutableStateOf(if (isDuplicate) "" else (productToEdit?.kodeBarang ?: "")) }
    var nama by remember { mutableStateOf(if (isDuplicate) "${productToEdit?.namaBarang ?: ""} (Salinan)" else (productToEdit?.namaBarang ?: "")) }
    var merk by remember { mutableStateOf(productToEdit?.merk ?: "Indopack") }
    var material by remember { mutableStateOf(productToEdit?.material ?: "") }
    var bottomType by remember { mutableStateOf(productToEdit?.bottomType ?: "") }
    var model by remember { mutableStateOf(productToEdit?.model ?: "") }
    var ukuran by remember { mutableStateOf(productToEdit?.ukuran ?: "") }
    var warna by remember { mutableStateOf(productToEdit?.warna ?: "") }
    var hargaBeliStr by remember { mutableStateOf(productToEdit?.hargaBeli?.takeIf { it > 0 }?.let { Formatters.formatInputRibuan(it.toLong().toString()) } ?: "") }
    var hargaJualStr by remember { mutableStateOf((productToEdit?.hargaJual?.takeIf { it > 0 } ?: productToEdit?.harga)?.takeIf { it > 0 }?.let { Formatters.formatInputRibuan(it.toLong().toString()) } ?: "") }
    var stockStr by remember { mutableStateOf(if (isDuplicate) "0" else (productToEdit?.stockQty?.toString() ?: "")) }
    // kosong = default menurut kategori (cup 1000, tutup tanpa MOQ)
    var moqStr by remember { mutableStateOf(productToEdit?.moq?.toString() ?: "") }
    var stokMinStr by remember { mutableStateOf(productToEdit?.reorderPoint?.toString() ?: "") }
    var areaCetakStr by remember { mutableStateOf(productToEdit?.areaCetak ?: "") }
    var stokMaksStr by remember { mutableStateOf(productToEdit?.stokMaks?.takeIf { it > 0 }?.toString() ?: "") }
    var kategoriName by remember {
        mutableStateOf(
            productToEdit?.kategori?.let {
                if (it == "BODY") "Body Wadah" else if (it == "TUTUP") "Tutup Lid" else it
            } ?: "Body Wadah"
        )
    }
    var kategoriIndex by remember {
        mutableStateOf(
            if (productToEdit?.kategori == "TUTUP" || productToEdit?.kategori?.contains("Tutup", ignoreCase = true) == true || productToEdit?.kategori?.contains("Lid", ignoreCase = true) == true) 1 else 0
        )
    }

    var errorMessage by remember { mutableStateOf<String?>(null) }

    // Coroutine scope for auto-generate (needs suspend call for model number)
    val coroutineScope = rememberCoroutineScope()

    // Build Kode & Nama from current field values + model
    fun buildKodeAndNama(mat: String, uk: String, bType: String, mdl: String, col: String, isTutup: Boolean) {
        if (mat.isBlank() && uk.isBlank() && bType.isBlank()) return

        val ukClean = uk.replace("OZ", "").replace("MM", "").replace(" ", "").trim()
        val bInit = when {
            bType.contains("Oval", ignoreCase = true) -> "O"
            bType.contains("Flat", ignoreCase = true) -> "F"
            bType.contains("Datar", ignoreCase = true) -> "F"
            bType.isNotBlank() -> bType.take(1).uppercase()
            else -> "X"
        }
        val colInit = when {
            col.contains("BENING", ignoreCase = true) -> "BNG"
            col.contains("HITAM", ignoreCase = true) -> "HTM"
            col.contains("PUTIH", ignoreCase = true) -> "PTH"
            col.contains("COKLAT", ignoreCase = true) -> "CKL"
            col.isNotBlank() -> col.take(3).uppercase()
            else -> "X"
        }
        val mdlClean = mdl.uppercase().ifBlank { if (isTutup) "L001" else "C001" }

        if (isTutup) {
            kode = "LID-${mat}${ukClean}-${mdlClean}-${colInit}"
            nama = "Tutup LID ${mat} ${uk} ${bType}".trim()
        } else {
            kode = "${mat}-${mat}${ukClean}-${mdlClean}-${bInit}-${colInit}"
            nama = "${mat} ${uk} ${bType}".trim()
        }
    }

    // Auto-generate: when key fields change, fetch next model number from DB then build kode/nama
    LaunchedEffect(material, ukuran, bottomType, warna, kategoriIndex, isAutoGenerate) {
        if (!isAutoGenerate) return@LaunchedEffect
        if (material.isBlank() && ukuran.isBlank()) return@LaunchedEffect
        kotlinx.coroutines.delay(350) // Debounce 350ms pengetikan stabil agar UI tidak tersendat / getar

        val kategori = if (kategoriIndex == 0) "BODY" else "TUTUP"

        // Get next model number from DB (auto-increment)
        val nextModel = if (onGenerateNextModel != null && material.isNotBlank() && ukuran.isNotBlank()) {
            onGenerateNextModel(material, ukuran, kategori)
        } else {
            if (kategori == "TUTUP") "L001" else "C001"
        }
        model = nextModel

        buildKodeAndNama(material, ukuran, bottomType, nextModel, warna, kategoriIndex == 1)
    }

    Dialog(
        onDismissRequest = onDismiss,
        properties = androidx.compose.ui.window.DialogProperties(
            usePlatformDefaultWidth = false
        )
    ) {
        Card(
            modifier = Modifier
                .fillMaxWidth(0.95f)
                .fillMaxHeight(0.92f)
                .padding(vertical = 12.dp),
            shape = RoundedCornerShape(16.dp),
            colors = CardDefaults.cardColors(containerColor = cardBg)
        ) {
            Column(
                modifier = Modifier
                    .fillMaxSize()
                    .padding(20.dp)
                    .verticalScroll(rememberScrollState()),
                verticalArrangement = Arrangement.spacedBy(12.dp)
            ) {
                // ── Header + Auto-SKU toggle ──
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.SpaceBetween,
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Text(
                        text = if (isDuplicate) "Salin & Duplikat SKU" else if (isNewProduct) "Tambah Barang Baru" else "Edit Data Barang",
                        style = MaterialTheme.typography.titleMedium.copy(
                            fontWeight = FontWeight.Bold,
                            color = textPrimary
                        )
                    )
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Text("Auto-SKU", fontSize = 11.sp, color = textSecondary)
                        Spacer(modifier = Modifier.width(4.dp))
                        Switch(
                            checked = isAutoGenerate,
                            onCheckedChange = { isAutoGenerate = it },
                            modifier = Modifier.scale(0.8f)
                        )
                    }
                }

                // ── Kategori Produk (Lookup dari master_lookups tipe KATEGORI) ──
                LookupDropdownField(
                    value = kategoriName,
                    onValueChange = { selected ->
                        kategoriName = selected
                        kategoriIndex = if (selected.contains("Tutup", ignoreCase = true) || selected.contains("Lid", ignoreCase = true) || selected.contains("CAP", ignoreCase = true)) 1 else 0
                    },
                    label = "Kategori Produk",
                    lookupOptions = if (kategoriOptions.isNotEmpty()) kategoriOptions else listOf("Body Wadah", "Tutup Lid", com.gudangku.admin.data.repository.KATEGORI_BAHAN),
                    lookupCategory = "KATEGORI",
                    onSaveLookup = onSaveLookup,
                    textPrimary = textPrimary,
                    subCardBg = subCardBg,
                    modifier = Modifier.fillMaxWidth(),
                    placeholder = "Pilih Kategori Produk"
                )

                // ── Kode SKU (auto or manual) ──
                OutlinedTextField(
                    value = kode,
                    onValueChange = { if (!isAutoGenerate) kode = it.uppercase() },
                    label = stitchLabel(if (isAutoGenerate) "Kode SKU (Auto-Generated)" else "Kode SKU (Manual)", textPrimary),
                    placeholder = stitchPlaceholder("Contoh: PP-PP22-C001-F-BNG", textPrimary),
                    enabled = !isAutoGenerate && isNewProduct,
                    modifier = Modifier.fillMaxWidth(),
                    textStyle = stitchTextFieldStyle(textPrimary),
                    colors = stitchTextFieldColors(textPrimary, subCardBg)
                )

                // ── Nama Barang (auto or manual) ──
                OutlinedTextField(
                    value = nama,
                    onValueChange = { if (!isAutoGenerate) nama = it },
                    label = stitchLabel(if (isAutoGenerate) "Nama Barang (Auto-Generated)" else "Nama Barang (Manual)", textPrimary),
                    placeholder = stitchPlaceholder("Contoh: PP 22 OZ Flat (bening)", textPrimary),
                    enabled = !isAutoGenerate,
                    modifier = Modifier.fillMaxWidth(),
                    textStyle = stitchTextFieldStyle(textPrimary),
                    colors = stitchTextFieldColors(textPrimary, subCardBg)
                )

                // ── Row 1: Merk (dropdown) + Material (dropdown) ──
                Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    LookupDropdownField(
                        value = merk,
                        onValueChange = { merk = it },
                        label = "Merk",
                        lookupOptions = merkOptions,
                        lookupCategory = "MEREK",
                        onSaveLookup = onSaveLookup,
                        textPrimary = textPrimary,
                        subCardBg = subCardBg,
                        modifier = Modifier.weight(1f),
                        placeholder = "Indopack"
                    )
                    LookupDropdownField(
                        value = material,
                        onValueChange = { material = it },
                        label = "Material",
                        lookupOptions = materialOptions,
                        lookupCategory = "MATERIAL",
                        onSaveLookup = onSaveLookup,
                        textPrimary = textPrimary,
                        subCardBg = subCardBg,
                        modifier = Modifier.weight(1f),
                        placeholder = "PP / PET"
                    )
                }

                // ── Row 2: Ukuran (dropdown) + Warna (dropdown) ──
                Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    LookupDropdownField(
                        value = ukuran,
                        onValueChange = { ukuran = it },
                        label = "Ukuran",
                        lookupOptions = ukuranOptions,
                        lookupCategory = "UKURAN",
                        onSaveLookup = onSaveLookup,
                        textPrimary = textPrimary,
                        subCardBg = subCardBg,
                        modifier = Modifier.weight(1f),
                        placeholder = "22 OZ"
                    )
                    LookupDropdownField(
                        value = warna,
                        onValueChange = { warna = it },
                        label = "Warna",
                        lookupOptions = warnaOptions,
                        lookupCategory = "WARNA",
                        onSaveLookup = onSaveLookup,
                        textPrimary = textPrimary,
                        subCardBg = subCardBg,
                        modifier = Modifier.weight(1f),
                        placeholder = "BENING"
                    )
                }

                // ── Row 3: Bottom Type (dropdown) + Model (dropdown) ──
                Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    LookupDropdownField(
                        value = bottomType,
                        onValueChange = { bottomType = it },
                        label = "Tipe Bawah",
                        lookupOptions = bottomTypeOptions,
                        lookupCategory = "BOTTOM_TYPE",
                        onSaveLookup = onSaveLookup,
                        textPrimary = textPrimary,
                        subCardBg = subCardBg,
                        modifier = Modifier.weight(1f),
                        placeholder = "Flat / Oval"
                    )
                    LookupDropdownField(
                        value = model,
                        onValueChange = {
                            model = it
                            if (isAutoGenerate) {
                                buildKodeAndNama(material, ukuran, bottomType, it, warna, kategoriIndex == 1)
                            }
                        },
                        label = "Model",
                        lookupOptions = modelOptions,
                        lookupCategory = "MODEL",
                        onSaveLookup = onSaveLookup,
                        textPrimary = textPrimary,
                        subCardBg = subCardBg,
                        modifier = Modifier.weight(1f),
                        placeholder = if (kategoriIndex == 1) "L001" else "C001"
                    )
                }

                // ── Row 4: Harga Beli (dari Supplier) + Harga Jual (ke Customer) ──
                Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    OutlinedTextField(
                        value = hargaBeliStr,
                        onValueChange = { hargaBeliStr = Formatters.formatInputRibuan(it) },
                        label = formFieldLabel("Harga Beli (Modal)", textPrimary),
                        placeholder = stitchPlaceholder("Contoh: 350", textPrimary),
                        modifier = Modifier.weight(1f),
                        singleLine = true,
                        textStyle = stitchTextFieldStyle(textPrimary),
                        colors = stitchTextFieldColors(textPrimary, subCardBg)
                    )
                    OutlinedTextField(
                        value = hargaJualStr,
                        onValueChange = { hargaJualStr = Formatters.formatInputRibuan(it) },
                        keyboardOptions = androidx.compose.foundation.text.KeyboardOptions(keyboardType = androidx.compose.ui.text.input.KeyboardType.Number),
                        label = formFieldLabel("Harga Jual", textPrimary),
                        placeholder = stitchPlaceholder("Contoh: 450", textPrimary),
                        modifier = Modifier.weight(1f),
                        singleLine = true,
                        textStyle = stitchTextFieldStyle(textPrimary),
                        colors = stitchTextFieldColors(textPrimary, subCardBg)
                    )
                }

                // ── Row 5: Stock Saat Ini ──
                OutlinedTextField(
                    value = stockStr,
                    onValueChange = { stockStr = it.filter { c -> c.isDigit() } },
                    label = formFieldLabel(if (isNewProduct) "Stok Awal (Pcs)" else "Stok Saat Ini (Pcs)", textPrimary),
                    // Stok barang yang sudah ada hanya berubah lewat mutasi supaya kartu stok selalu cocok
                    enabled = isNewProduct,
                    supportingText = if (isNewProduct) null else ({ Text("Ubah stok lewat Stok Opname atau Barang Masuk", fontSize = 11.sp) }),
                    modifier = Modifier.fillMaxWidth(),
                    singleLine = true,
                    textStyle = stitchTextFieldStyle(textPrimary),
                    colors = stitchTextFieldColors(textPrimary, subCardBg)
                )

                // ── MOQ: di bawah ini pesanan perlu ACC Owner ──
                OutlinedTextField(
                    value = moqStr,
                    onValueChange = { moqStr = it.filter { c -> c.isDigit() }.take(7) },
                    label = formFieldLabel("MOQ (pcs per pesanan)", textPrimary),
                    supportingText = { Text("Pesanan di bawah MOQ perlu ACC Owner. Isi 0 kalau tanpa MOQ. Kosong = 1000 (tutup: 0)", fontSize = 11.sp) },
                    modifier = Modifier.fillMaxWidth(),
                    singleLine = true,
                    textStyle = stitchTextFieldStyle(textPrimary),
                    colors = stitchTextFieldColors(textPrimary, subCardBg)
                )

                // ── Aturan restock min/max (Odoo): stok + PO berjalan <= minimal -> saran order sampai maksimal ──
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    OutlinedTextField(
                        value = stokMinStr,
                        onValueChange = { stokMinStr = it.filter { c -> c.isDigit() }.take(7) },
                        label = formFieldLabel("Stok minimal", textPrimary),
                        supportingText = { Text("Kosong = 1000", fontSize = 11.sp) },
                        modifier = Modifier.weight(1f),
                        singleLine = true,
                        textStyle = stitchTextFieldStyle(textPrimary),
                        colors = stitchTextFieldColors(textPrimary, subCardBg)
                    )
                    OutlinedTextField(
                        value = stokMaksStr,
                        onValueChange = { stokMaksStr = it.filter { c -> c.isDigit() }.take(7) },
                        label = formFieldLabel("Stok maksimal", textPrimary),
                        supportingText = { Text("Kosong = 2x minimal", fontSize = 11.sp) },
                        modifier = Modifier.weight(1f),
                        singleLine = true,
                        textStyle = stitchTextFieldStyle(textPrimary),
                        colors = stitchTextFieldColors(textPrimary, subCardBg)
                    )
                }

                // ── Area cetak sablon maksimal di badan cup ──
                OutlinedTextField(
                    value = areaCetakStr,
                    onValueChange = { areaCetakStr = it.take(15) },
                    label = formFieldLabel("Area cetak maks (cm, lebar x tinggi)", textPrimary),
                    supportingText = { Text("Contoh 8x6. Dipakai untuk cek ukuran logo di invoice.", fontSize = 11.sp) },
                    isError = areaCetakStr.isNotBlank() && com.gudangku.admin.data.repository.parseUkuranCm(areaCetakStr) == null,
                    modifier = Modifier.fillMaxWidth(),
                    singleLine = true,
                    textStyle = stitchTextFieldStyle(textPrimary),
                    colors = stitchTextFieldColors(textPrimary, subCardBg)
                )

                // ── Info Estimasi Harga Beli ──
                if (productToEdit != null && (productToEdit.isHargaBeliEstimasi || productToEdit.hargaBeli <= 0 || productToEdit.hargaBeli == productToEdit.hargaJual)) {
                    Surface(
                        shape = RoundedCornerShape(8.dp),
                        color = ApexRedContainer.copy(alpha = 0.5f),
                        modifier = Modifier.fillMaxWidth()
                    ) {
                        Row(
                            modifier = Modifier.padding(horizontal = 10.dp, vertical = 6.dp),
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Text(
                                text = "⚠️ Harga beli saat ini masih estimasi. Masukkan harga modal riil dari supplier lalu simpan untuk verifikasi.",
                                fontSize = 11.sp,
                                fontWeight = FontWeight.Medium,
                                color = ApexRedDark
                            )
                        }
                    }
                }

                // ── Error message ──
                if (errorMessage != null) {
                    Text(
                        text = errorMessage!!,
                        color = ApexRed,
                        style = MaterialTheme.typography.bodySmall
                    )
                }

                // ── Action buttons ──
                Spacer(modifier = Modifier.height(8.dp))
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.spacedBy(10.dp)
                ) {
                    OutlinedButton(
                        onClick = onDismiss,
                        modifier = Modifier.weight(1f),
                        colors = ButtonDefaults.outlinedButtonColors(contentColor = textSecondary)
                    ) {
                        Text("Batal", color = textSecondary)
                    }
                    Button(
                        onClick = {
                            if (kode.isBlank()) {
                                errorMessage = "Kode barang tidak boleh kosong!"
                                return@Button
                            }
                            if (nama.isBlank()) {
                                errorMessage = "Nama barang tidak boleh kosong!"
                                return@Button
                            }
                            val hargaBeliVal = Formatters.parseInputRibuan(hargaBeliStr)
                            val hargaJualVal = Formatters.parseInputRibuan(hargaJualStr)
                            val stockVal = stockStr.toIntOrNull() ?: 0

                            val kategoriFinal = if (kategoriName.contains("Tutup", ignoreCase = true) || kategoriName.contains("Lid", ignoreCase = true)) "TUTUP" else if (kategoriName.contains("Body", ignoreCase = true)) "BODY" else kategoriName.trim()
                            // copy dari barang lama supaya field yang tidak ada di form (UoM, reorder, arsip) tidak ter-reset
                            val entity = (productToEdit ?: ProductEntity(kodeBarang = kode.trim(), namaBarang = nama.trim())).copy(
                                kodeBarang = kode.trim(),
                                namaBarang = nama.trim(),
                                merk = merk.trim(),
                                material = material.trim(),
                                bottomType = bottomType.trim(),
                                model = model.trim(),
                                ukuran = ukuran.trim(),
                                warna = warna.trim(),
                                harga = hargaJualVal,
                                hargaJual = hargaJualVal,
                                hargaBeli = hargaBeliVal,
                                isHargaBeliEstimasi = false,
                                stockQty = stockVal,
                                kategori = kategoriFinal,
                                moq = moqStr.toIntOrNull() ?: if (kategoriFinal == "TUTUP") 0 else 1000,
                                reorderPoint = stokMinStr.toIntOrNull() ?: 1000,
                                stokMaks = stokMaksStr.toIntOrNull() ?: 0,
                                areaCetak = areaCetakStr.trim().takeIf { com.gudangku.admin.data.repository.parseUkuranCm(it) != null },
                                isArchived = if (isDuplicate) false else (productToEdit?.isArchived ?: false),
                                updatedAt = System.currentTimeMillis()
                            )
                            onSave(entity, isNewProduct)
                        },
                        modifier = Modifier.weight(1f),
                        colors = ButtonDefaults.buttonColors(containerColor = ApexRed)
                    ) {
                        Text("Simpan", color = Color.White)
                    }
                }
            }
        }
    }
}