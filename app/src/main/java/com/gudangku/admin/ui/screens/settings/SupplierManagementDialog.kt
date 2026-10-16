package com.gudangku.admin.ui.screens.settings

import android.widget.Toast
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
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
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import com.gudangku.admin.data.local.entities.SupplierEntity
import com.gudangku.admin.data.repository.IndopackRepository
import com.gudangku.admin.ui.theme.*
import kotlinx.coroutines.launch
import java.util.UUID

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun SupplierManagementDialog(
    repository: IndopackRepository,
    onDismiss: () -> Unit
) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val currentThemeMode by ThemeManager.themeMode.collectAsState()
    val isSystemDark = androidx.compose.foundation.isSystemInDarkTheme()
    val isDark = when (currentThemeMode) {
        AppThemeMode.LIGHT -> false
        AppThemeMode.DARK -> true
        AppThemeMode.SYSTEM -> isSystemDark
    }

    val suppliers by repository.getAllSuppliersFlow().collectAsState(initial = emptyList())

    var isAddingNew by remember { mutableStateOf(false) }
    var editingSupplier by remember { mutableStateOf<SupplierEntity?>(null) }
    var supplierToDelete by remember { mutableStateOf<SupplierEntity?>(null) }
    var detailSupplier by remember { mutableStateOf<SupplierEntity?>(null) }

    var inputNama by remember { mutableStateOf("") }
    var inputKontak by remember { mutableStateOf("") }
    var inputAlamat by remember { mutableStateOf("") }
    var inputPic by remember { mutableStateOf("") }
    var inputNpwp by remember { mutableStateOf("") }
    var inputRekening by remember { mutableStateOf("") }
    var inputTermin by remember { mutableStateOf("30") }
    var inputCatatan by remember { mutableStateOf("") }
    var inputTarif by remember { mutableStateOf("") }
    var inputMarketing by remember { mutableStateOf(false) }
    var searchQuery by remember { mutableStateOf("") }

    val filteredSuppliers = remember(suppliers, searchQuery) {
        if (searchQuery.isBlank()) suppliers
        else suppliers.filter {
            it.nama.contains(searchQuery, ignoreCase = true) ||
            (it.kontak?.contains(searchQuery, ignoreCase = true) == true) ||
            it.alamat.contains(searchQuery, ignoreCase = true)
        }
    }

    val cardBg = if (isDark) CardDark else Color.White
    val surfaceLow = if (isDark) CardDarkElevated else Color(0xFFF8F9FA)
    val borderCol = if (isDark) BorderDark else Color(0xFFE2E8F0)
    val textPrimaryCol = if (isDark) TextPrimary else Color(0xFF1E293B)
    val textSecondaryCol = if (isDark) TextSecondary else Color(0xFF64748B)

    Dialog(
        onDismissRequest = onDismiss,
        properties = DialogProperties(usePlatformDefaultWidth = false)
    ) {
        Card(
            modifier = Modifier
                .fillMaxWidth(0.95f)
                .fillMaxHeight(0.88f)
                .padding(vertical = 12.dp),
            shape = RoundedCornerShape(16.dp),
            colors = CardDefaults.cardColors(containerColor = cardBg),
            border = androidx.compose.foundation.BorderStroke(1.dp, borderCol)
        ) {
            Column(
                modifier = Modifier
                    .fillMaxSize()
                    .padding(16.dp)
            ) {
                // Header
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
                            shape = CircleShape,
                            color = ApexRed.copy(alpha = 0.1f),
                            modifier = Modifier.size(36.dp)
                        ) {
                            Box(contentAlignment = Alignment.Center) {
                                Icon(
                                    imageVector = Icons.Default.LocalShipping,
                                    contentDescription = null,
                                    tint = ApexRed,
                                    modifier = Modifier.size(20.dp)
                                )
                            }
                        }
                        Column {
                            Text(
                                text = "Kelola Master Supplier",
                                fontSize = 16.sp,
                                fontWeight = FontWeight.Bold,
                                color = textPrimaryCol
                            )
                            Text(
                                text = "Daftar supplier untuk input otomatis restock",
                                fontSize = 11.sp,
                                color = textSecondaryCol
                            )
                        }
                    }

                    IconButton(onClick = onDismiss, modifier = Modifier.size(32.dp)) {
                        Icon(Icons.Default.Close, contentDescription = "Tutup", tint = textSecondaryCol)
                    }
                }

                Spacer(modifier = Modifier.height(12.dp))

                // Mode: Form Input (Tambah / Edit) vs Mode: Daftar Supplier
                if (isAddingNew || editingSupplier != null) {
                    // Form Tambah / Edit Supplier
                    Card(
                        shape = RoundedCornerShape(12.dp),
                        colors = CardDefaults.cardColors(containerColor = surfaceLow),
                        border = androidx.compose.foundation.BorderStroke(1.dp, borderCol),
                        modifier = Modifier.fillMaxWidth()
                    ) {
                        Column(
                            modifier = Modifier.padding(14.dp),
                            verticalArrangement = Arrangement.spacedBy(10.dp)
                        ) {
                            Text(
                                text = if (editingSupplier != null) "Edit Data Supplier" else "Tambah Supplier Rekanan Baru",
                                fontSize = 13.sp,
                                fontWeight = FontWeight.Bold,
                                color = ApexRed
                            )

                            OutlinedTextField(
                                value = inputNama,
                                onValueChange = { inputNama = it },
                                label = { Text("Nama Supplier / Pabrik *") },
                                placeholder = { Text("Contoh: PT Sumber Makmur Plasindo") },
                                singleLine = true,
                                modifier = Modifier.fillMaxWidth(),
                                shape = RoundedCornerShape(8.dp)
                            )

                            OutlinedTextField(
                                value = inputKontak,
                                onValueChange = { inputKontak = it },
                                label = { Text("Nomor Kontak / WhatsApp") },
                                placeholder = { Text("Contoh: 081234567890") },
                                singleLine = true,
                                modifier = Modifier.fillMaxWidth(),
                                shape = RoundedCornerShape(8.dp)
                            )

                            OutlinedTextField(
                                value = inputAlamat,
                                onValueChange = { inputAlamat = it },
                                label = { Text("Alamat / Lokasi Pabrik") },
                                placeholder = { Text("Contoh: Jl. Industri Raya No. 12") },
                                singleLine = true,
                                modifier = Modifier.fillMaxWidth(),
                                shape = RoundedCornerShape(8.dp)
                            )

                            OutlinedTextField(
                                value = inputPic,
                                onValueChange = { inputPic = it },
                                label = { Text("Nama PIC") },
                                placeholder = { Text("Contoh: Pak Budi") },
                                singleLine = true,
                                modifier = Modifier.fillMaxWidth(),
                                shape = RoundedCornerShape(8.dp)
                            )

                            OutlinedTextField(
                                value = inputRekening,
                                onValueChange = { inputRekening = it },
                                label = { Text("Rekening Bank") },
                                placeholder = { Text("Contoh: BCA 1234567890 a.n. CV Plastik Jaya") },
                                singleLine = true,
                                modifier = Modifier.fillMaxWidth(),
                                shape = RoundedCornerShape(8.dp)
                            )

                            OutlinedTextField(
                                value = inputNpwp,
                                onValueChange = { inputNpwp = it },
                                label = { Text("NPWP (opsional)") },
                                placeholder = { Text("Contoh: 01.234.567.8-901.000") },
                                singleLine = true,
                                modifier = Modifier.fillMaxWidth(),
                                shape = RoundedCornerShape(8.dp)
                            )

                            OutlinedTextField(
                                value = inputTermin,
                                onValueChange = { inputTermin = it.filter { c -> c.isDigit() } },
                                label = { Text("Termin Bayar (hari)") },
                                placeholder = { Text("Contoh: 30") },
                                singleLine = true,
                                modifier = Modifier.fillMaxWidth(),
                                shape = RoundedCornerShape(8.dp)
                            )

                            OutlinedTextField(
                                value = inputTarif,
                                onValueChange = { inputTarif = it.filter { c -> c.isDigit() }.take(7) },
                                label = { Text("Tarif jasa sablon per pcs (Rp)") },
                                placeholder = { Text("Isi untuk mitra sablon, contoh: 35") },
                                supportingText = { Text("Produksi selesai = utang otomatis (qty + reject) × tarif", fontSize = 10.sp) },
                                singleLine = true,
                                modifier = Modifier.fillMaxWidth(),
                                shape = RoundedCornerShape(8.dp)
                            )

                            Row(verticalAlignment = Alignment.CenterVertically) {
                                Checkbox(checked = inputMarketing, onCheckedChange = { inputMarketing = it })
                                Column {
                                    Text("Marketing (dapat fee penjualan)", fontSize = 13.sp)
                                    Text("Fee otomatis saat invoice lunas, % dari harga jual sesuai tabel", fontSize = 10.sp, color = textSecondaryCol)
                                }
                            }

                            OutlinedTextField(
                                value = inputCatatan,
                                onValueChange = { inputCatatan = it },
                                label = { Text("Catatan") },
                                placeholder = { Text("Contoh: kirim tiap Selasa & Jumat") },
                                singleLine = true,
                                modifier = Modifier.fillMaxWidth(),
                                shape = RoundedCornerShape(8.dp)
                            )

                            Row(
                                modifier = Modifier.fillMaxWidth(),
                                horizontalArrangement = Arrangement.spacedBy(8.dp)
                            ) {
                                OutlinedButton(
                                    onClick = {
                                        isAddingNew = false
                                        editingSupplier = null
                                        inputNama = ""
                                        inputKontak = ""
                                        inputAlamat = ""
                                        inputPic = ""; inputNpwp = ""; inputRekening = ""; inputTermin = "30"; inputCatatan = ""; inputTarif = ""; inputMarketing = false
                                    },
                                    modifier = Modifier.weight(1f),
                                    shape = RoundedCornerShape(8.dp)
                                ) {
                                    Text("Batal")
                                }

                                Button(
                                    onClick = {
                                        if (inputNama.isBlank()) {
                                            Toast.makeText(context, "Nama supplier tidak boleh kosong!", Toast.LENGTH_SHORT).show()
                                            return@Button
                                        }
                                        val entity = SupplierEntity(
                                            id = editingSupplier?.id ?: UUID.randomUUID().toString(),
                                            nama = inputNama.trim(),
                                            kontak = inputKontak.trim().takeIf { it.isNotBlank() },
                                            alamat = inputAlamat.trim(),
                                            pic = inputPic.trim().ifBlank { null },
                                            npwp = inputNpwp.trim().ifBlank { null },
                                            rekening = inputRekening.trim().ifBlank { null },
                                            terminHari = inputTermin.toIntOrNull()?.coerceIn(0, 365) ?: 30,
                                            catatan = inputCatatan.trim().ifBlank { null },
                                            tarifSablonPerPcs = inputTarif.toDoubleOrNull() ?: 0.0,
                                            isMarketing = inputMarketing,
                                            createdAt = editingSupplier?.createdAt ?: System.currentTimeMillis()
                                        )
                                        scope.launch {
                                            repository.saveSupplier(entity)
                                            Toast.makeText(
                                                context,
                                                if (editingSupplier != null) "Supplier berhasil diperbarui!" else "Supplier berhasil ditambahkan!",
                                                Toast.LENGTH_SHORT
                                            ).show()
                                            isAddingNew = false
                                            editingSupplier = null
                                            inputNama = ""
                                            inputKontak = ""
                                            inputAlamat = ""
                                            inputPic = ""; inputNpwp = ""; inputRekening = ""; inputTermin = "30"; inputCatatan = ""; inputTarif = ""; inputMarketing = false
                                        }
                                    },
                                    modifier = Modifier.weight(1f),
                                    shape = RoundedCornerShape(8.dp),
                                    colors = ButtonDefaults.buttonColors(containerColor = ApexRed)
                                ) {
                                    Icon(Icons.Default.Save, contentDescription = null, modifier = Modifier.size(16.dp))
                                    Spacer(modifier = Modifier.width(4.dp))
                                    Text("Simpan")
                                }
                            }
                        }
                    }
                } else {
                    // Tombol Tambah & Kolom Pencarian
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.spacedBy(8.dp),
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        OutlinedTextField(
                            value = searchQuery,
                            onValueChange = { searchQuery = it },
                            placeholder = { Text("Cari supplier...", fontSize = 12.sp) },
                            singleLine = true,
                            leadingIcon = { Icon(Icons.Default.Search, contentDescription = null, modifier = Modifier.size(18.dp)) },
                            trailingIcon = {
                                if (searchQuery.isNotEmpty()) {
                                    IconButton(onClick = { searchQuery = "" }) {
                                        Icon(Icons.Default.Clear, contentDescription = "Clear", modifier = Modifier.size(16.dp))
                                    }
                                }
                            },
                            modifier = Modifier.weight(1f),
                            shape = RoundedCornerShape(10.dp)
                        )

                        Button(
                            onClick = {
                                inputNama = ""
                                inputKontak = ""
                                inputAlamat = ""
                                isAddingNew = true
                            },
                            shape = RoundedCornerShape(10.dp),
                            colors = ButtonDefaults.buttonColors(containerColor = ApexRed),
                            modifier = Modifier.height(48.dp)
                        ) {
                            Icon(Icons.Default.Add, contentDescription = null, modifier = Modifier.size(16.dp))
                            Spacer(modifier = Modifier.width(4.dp))
                            Text("Tambah", fontSize = 12.sp, fontWeight = FontWeight.Bold)
                        }
                    }

                    Spacer(modifier = Modifier.height(10.dp))

                    // Daftar Supplier
                    if (filteredSuppliers.isEmpty()) {
                        Box(
                            modifier = Modifier
                                .weight(1f)
                                .fillMaxWidth()
                                .clip(RoundedCornerShape(12.dp))
                                .background(surfaceLow)
                                .padding(24.dp),
                            contentAlignment = Alignment.Center
                        ) {
                            Column(horizontalAlignment = Alignment.CenterHorizontally) {
                                Icon(Icons.Default.LocalShipping, contentDescription = null, tint = textSecondaryCol, modifier = Modifier.size(40.dp))
                                Spacer(modifier = Modifier.height(8.dp))
                                Text(
                                    text = if (searchQuery.isBlank()) "Belum ada daftar supplier tersimpan." else "Supplier tidak ditemukan.",
                                    fontSize = 12.sp,
                                    fontWeight = FontWeight.Medium,
                                    color = textSecondaryCol
                                )
                                Spacer(modifier = Modifier.height(4.dp))
                                Text(
                                    text = "Klik tombol '+ Tambah' untuk mendaftarkan supplier rekanan.",
                                    fontSize = 10.sp,
                                    color = textSecondaryCol
                                )
                            }
                        }
                    } else {
                        LazyColumn(
                            modifier = Modifier.weight(1f),
                            verticalArrangement = Arrangement.spacedBy(8.dp)
                        ) {
                            items(filteredSuppliers, key = { it.id }) { sup ->
                                Surface(
                                    shape = RoundedCornerShape(10.dp),
                                    color = surfaceLow,
                                    border = androidx.compose.foundation.BorderStroke(1.dp, borderCol),
                                    modifier = Modifier
                                        .fillMaxWidth()
                                        .clickable { detailSupplier = sup }
                                ) {
                                    Row(
                                        modifier = Modifier
                                            .fillMaxWidth()
                                            .padding(12.dp),
                                        horizontalArrangement = Arrangement.SpaceBetween,
                                        verticalAlignment = Alignment.CenterVertically
                                    ) {
                                        Column(modifier = Modifier.weight(1f)) {
                                            Text(
                                                text = sup.nama,
                                                fontSize = 13.sp,
                                                fontWeight = FontWeight.Bold,
                                                color = textPrimaryCol,
                                                maxLines = 1,
                                                overflow = TextOverflow.Ellipsis
                                            )
                                            if (!sup.kontak.isNullOrBlank() || sup.alamat.isNotBlank()) {
                                                Spacer(modifier = Modifier.height(2.dp))
                                                Text(
                                                    text = listOfNotNull(
                                                        sup.kontak?.takeIf { it.isNotBlank() }?.let { "Telp: $it" },
                                                        sup.alamat.takeIf { it.isNotBlank() }
                                                    ).joinToString(" • "),
                                                    fontSize = 11.sp,
                                                    color = textSecondaryCol,
                                                    maxLines = 1,
                                                    overflow = TextOverflow.Ellipsis
                                                )
                                            }
                                        }

                                        Row(horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                                            IconButton(
                                                onClick = {
                                                    editingSupplier = sup
                                                    inputNama = sup.nama
                                                    inputKontak = sup.kontak ?: ""
                                                    inputAlamat = sup.alamat
                                                    inputPic = sup.pic.orEmpty(); inputNpwp = sup.npwp.orEmpty()
                                                    inputRekening = sup.rekening.orEmpty(); inputTermin = sup.terminHari.toString()
                                                    inputCatatan = sup.catatan.orEmpty()
                                                    inputTarif = sup.tarifSablonPerPcs.takeIf { it > 0 }?.toLong()?.toString().orEmpty()
                                                    inputMarketing = sup.isMarketing
                                                },
                                                modifier = Modifier.size(32.dp)
                                            ) {
                                                Icon(Icons.Default.Edit, contentDescription = "Edit", tint = ApexRed, modifier = Modifier.size(16.dp))
                                            }

                                            IconButton(
                                                onClick = { supplierToDelete = sup },
                                                modifier = Modifier.size(32.dp)
                                            ) {
                                                Icon(Icons.Default.DeleteOutline, contentDescription = "Hapus", tint = Color(0xFFBA1A1A), modifier = Modifier.size(16.dp))
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    detailSupplier?.let { sup ->
        VendorDetailDialog(supplier = sup, repository = repository, onDismiss = { detailSupplier = null })
    }

    // Dialog Konfirmasi Hapus
    if (supplierToDelete != null) {
        val target = supplierToDelete!!
        AlertDialog(
            onDismissRequest = { supplierToDelete = null },
            title = { Text("Hapus Supplier?") },
            text = { Text("Apakah Anda yakin ingin menghapus '${target.nama}' dari daftar master supplier?") },
            confirmButton = {
                Button(
                    onClick = {
                        scope.launch {
                            repository.deleteSupplier(target)
                            Toast.makeText(context, "Supplier '${target.nama}' berhasil dihapus.", Toast.LENGTH_SHORT).show()
                            supplierToDelete = null
                        }
                    },
                    colors = ButtonDefaults.buttonColors(containerColor = Color(0xFFBA1A1A))
                ) {
                    Text("Hapus")
                }
            },
            dismissButton = {
                OutlinedButton(onClick = { supplierToDelete = null }) {
                    Text("Batal")
                }
            }
        )
    }
}
