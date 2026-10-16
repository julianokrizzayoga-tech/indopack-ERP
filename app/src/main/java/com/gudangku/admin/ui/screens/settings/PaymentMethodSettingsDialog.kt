package com.gudangku.admin.ui.screens.settings

import androidx.compose.foundation.background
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
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import com.gudangku.admin.ui.theme.*
import com.gudangku.admin.utils.PaymentMethod
import com.gudangku.admin.utils.PaymentMethodStore

@Composable
fun PaymentMethodSettingsDialog(
    onDismiss: () -> Unit
) {
    val context = LocalContext.current
    val isDark = MaterialTheme.colorScheme.background.red < 0.5f
    val cardBg = if (isDark) CardDark else Color.White
    val subCardBg = if (isDark) CardDarkElevated else SurfaceContainerLow
    val borderCol = if (isDark) BorderDark else BorderLight
    val textPrimary = MaterialTheme.colorScheme.onBackground
    val textSecondary = if (isDark) TextSecondary else TextSecondaryLight

    val allMethods by PaymentMethodStore.methodsFlow.collectAsState()
    var selectedTab by remember { mutableStateOf("SEMUA") } // "SEMUA", "MASUK", "KELUAR"
    var showFormDialog by remember { mutableStateOf(false) }
    var editingMethod by remember { mutableStateOf<PaymentMethod?>(null) }
    var methodToDelete by remember { mutableStateOf<PaymentMethod?>(null) }

    val filteredList = remember(allMethods, selectedTab) {
        when (selectedTab) {
            "MASUK" -> allMethods.filter { it.tipe == "MASUK" || it.tipe == "SEMUA" }
            "KELUAR" -> allMethods.filter { it.tipe == "KELUAR" || it.tipe == "SEMUA" }
            else -> allMethods
        }
    }

    Dialog(
        onDismissRequest = onDismiss,
        properties = DialogProperties(usePlatformDefaultWidth = false)
    ) {
        Card(
            shape = RoundedCornerShape(20.dp),
            colors = CardDefaults.cardColors(containerColor = cardBg),
            modifier = Modifier
                .fillMaxWidth(0.94f)
                .fillMaxHeight(0.88f)
                .padding(vertical = 16.dp)
        ) {
            Column(
                modifier = Modifier
                    .fillMaxSize()
                    .padding(20.dp)
            ) {
                // Header Dialog
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.SpaceBetween,
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Row(
                        verticalAlignment = Alignment.CenterVertically,
                        modifier = Modifier.weight(1f)
                    ) {
                        Surface(
                            shape = RoundedCornerShape(10.dp),
                            color = ApexRed.copy(alpha = 0.1f),
                            modifier = Modifier.size(40.dp)
                        ) {
                            Box(contentAlignment = Alignment.Center) {
                                Icon(
                                    imageVector = Icons.Default.AccountBalanceWallet,
                                    contentDescription = null,
                                    tint = ApexRed,
                                    modifier = Modifier.size(20.dp)
                                )
                            }
                        }
                        Spacer(modifier = Modifier.width(12.dp))
                        Column {
                            Text(
                                text = "Metode Pembayaran",
                                fontSize = 16.sp,
                                fontWeight = FontWeight.Bold,
                                color = textPrimary
                            )
                            Text(
                                text = "Kelola rekening & kas masuk/keluar",
                                fontSize = 11.sp,
                                color = textSecondary
                            )
                        }
                    }

                    IconButton(
                        onClick = onDismiss,
                        modifier = Modifier.size(36.dp)
                    ) {
                        Icon(
                            imageVector = Icons.Default.Close,
                            contentDescription = "Tutup",
                            tint = textSecondary,
                            modifier = Modifier.size(20.dp)
                        )
                    }
                }

                Spacer(modifier = Modifier.height(14.dp))

                // Segmented Tabs Filter: Semua, Pemasukan (Masuk), Pengeluaran (Keluar)
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .clip(RoundedCornerShape(10.dp))
                        .background(subCardBg)
                        .padding(3.dp),
                    horizontalArrangement = Arrangement.spacedBy(4.dp)
                ) {
                    listOf(
                        "SEMUA" to "Semua (${allMethods.size})",
                        "MASUK" to "Pemasukan",
                        "KELUAR" to "Pengeluaran"
                    ).forEach { (key, label) ->
                        val isSel = selectedTab == key
                        Surface(
                            shape = RoundedCornerShape(8.dp),
                            color = if (isSel) cardBg else Color.Transparent,
                            border = if (isSel) androidx.compose.foundation.BorderStroke(1.dp, borderCol.copy(alpha = 0.5f)) else null,
                            modifier = Modifier
                                .weight(1f)
                                .clickable { selectedTab = key }
                        ) {
                            Box(
                                contentAlignment = Alignment.Center,
                                modifier = Modifier.padding(vertical = 7.dp)
                            ) {
                                Text(
                                    text = label,
                                    fontSize = 11.sp,
                                    fontWeight = if (isSel) FontWeight.Bold else FontWeight.Medium,
                                    color = if (isSel) ApexRed else textSecondary
                                )
                            }
                        }
                    }
                }

                Spacer(modifier = Modifier.height(14.dp))

                // List Metode Pembayaran
                if (filteredList.isEmpty()) {
                    Box(
                        modifier = Modifier
                            .weight(1f)
                            .fillMaxWidth(),
                        contentAlignment = Alignment.Center
                    ) {
                        Column(horizontalAlignment = Alignment.CenterHorizontally) {
                            Icon(
                                imageVector = Icons.Default.CreditCardOff,
                                contentDescription = null,
                                tint = textSecondary.copy(alpha = 0.6f),
                                modifier = Modifier.size(40.dp)
                            )
                            Spacer(modifier = Modifier.height(8.dp))
                            Text(
                                text = "Belum ada metode pembayaran",
                                fontSize = 12.sp,
                                fontWeight = FontWeight.Medium,
                                color = textSecondary
                            )
                        }
                    }
                } else {
                    LazyColumn(
                        modifier = Modifier.weight(1f),
                        verticalArrangement = Arrangement.spacedBy(10.dp)
                    ) {
                        items(filteredList, key = { it.id }) { item ->
                            val icon = when (item.jenis) {
                                "TUNAI" -> Icons.Default.Payments
                                "BANK" -> Icons.Default.AccountBalance
                                "QRIS" -> Icons.Default.QrCode
                                "EWALLET" -> Icons.Default.Smartphone
                                else -> Icons.Default.CreditCard
                            }

                            Surface(
                                shape = RoundedCornerShape(12.dp),
                                color = if (item.aktif) subCardBg else subCardBg.copy(alpha = 0.5f),
                                border = androidx.compose.foundation.BorderStroke(
                                    1.dp,
                                    if (item.aktif) borderCol else borderCol.copy(alpha = 0.4f)
                                ),
                                modifier = Modifier.fillMaxWidth()
                            ) {
                                Column(
                                    modifier = Modifier
                                        .fillMaxWidth()
                                        .padding(12.dp)
                                ) {
                                    // Row Atas: Icon + Nama & Badges + Switch
                                    Row(
                                        modifier = Modifier.fillMaxWidth(),
                                        horizontalArrangement = Arrangement.SpaceBetween,
                                        verticalAlignment = Alignment.CenterVertically
                                    ) {
                                        Row(
                                            verticalAlignment = Alignment.CenterVertically,
                                            modifier = Modifier.weight(1f)
                                        ) {
                                            Box(
                                                modifier = Modifier
                                                    .size(36.dp)
                                                    .clip(RoundedCornerShape(8.dp))
                                                    .background(if (item.aktif) ApexRed.copy(alpha = 0.1f) else Color.Gray.copy(alpha = 0.1f)),
                                                contentAlignment = Alignment.Center
                                            ) {
                                                Icon(
                                                    imageVector = icon,
                                                    contentDescription = null,
                                                    tint = if (item.aktif) ApexRed else Color.Gray,
                                                    modifier = Modifier.size(18.dp)
                                                )
                                            }

                                            Spacer(modifier = Modifier.width(10.dp))

                                            Column(modifier = Modifier.weight(1f)) {
                                                Row(
                                                    verticalAlignment = Alignment.CenterVertically,
                                                    horizontalArrangement = Arrangement.spacedBy(6.dp)
                                                ) {
                                                    Text(
                                                        text = item.nama,
                                                        fontWeight = FontWeight.Bold,
                                                        fontSize = 13.sp,
                                                        color = if (item.aktif) textPrimary else textSecondary,
                                                        maxLines = 1,
                                                        overflow = TextOverflow.Ellipsis
                                                    )

                                                    // Badge Tipe (Masuk / Keluar / Keduanya)
                                                    Surface(
                                                        shape = RoundedCornerShape(4.dp),
                                                        color = when (item.tipe) {
                                                            "MASUK" -> StitchTertiaryContainer
                                                            "KELUAR" -> ApexRedContainer
                                                            else -> CardDarkElevated
                                                        }
                                                    ) {
                                                        Text(
                                                            text = when (item.tipe) {
                                                                "MASUK" -> "Masuk"
                                                                "KELUAR" -> "Keluar"
                                                                else -> "Semua Arus"
                                                            },
                                                            fontSize = 9.sp,
                                                            fontWeight = FontWeight.Bold,
                                                            color = when (item.tipe) {
                                                                "MASUK" -> StitchTertiaryDark
                                                                "KELUAR" -> ApexRedDark
                                                                else -> textSecondary
                                                            },
                                                            modifier = Modifier.padding(horizontal = 5.dp, vertical = 2.dp)
                                                        )
                                                    }
                                                }
                                            }
                                        }

                                        // Switch Status Aktif
                                        Switch(
                                            checked = item.aktif,
                                            onCheckedChange = { active ->
                                                val updated = allMethods.map { if (it.id == item.id) it.copy(aktif = active) else it }
                                                PaymentMethodStore.saveMethods(context, updated)
                                            }
                                        )
                                    }

                                    // Baris Bawah: Informasi Rekening/Pemilik & Tombol Aksi (Edit/Hapus)
                                    Spacer(modifier = Modifier.height(8.dp))
                                    HorizontalDivider(color = borderCol.copy(alpha = 0.6f))
                                    Spacer(modifier = Modifier.height(8.dp))

                                    Row(
                                        modifier = Modifier.fillMaxWidth(),
                                        horizontalArrangement = Arrangement.SpaceBetween,
                                        verticalAlignment = Alignment.CenterVertically
                                    ) {
                                        // Rekening & Pemilik
                                        Column(modifier = Modifier.weight(1f)) {
                                            if (item.nomorRekening.isNotBlank() || item.atasNama.isNotBlank()) {
                                                if (item.nomorRekening.isNotBlank()) {
                                                    Text(
                                                        text = "No. Rek: ${item.nomorRekening}",
                                                        fontFamily = FontFamily.Monospace,
                                                        fontWeight = FontWeight.Medium,
                                                        fontSize = 11.sp,
                                                        color = textPrimary
                                                    )
                                                }
                                                if (item.atasNama.isNotBlank()) {
                                                    Text(
                                                        text = "a.n. ${item.atasNama}",
                                                        fontSize = 10.sp,
                                                        color = textSecondary
                                                    )
                                                }
                                            } else {
                                                Text(
                                                    text = "Jenis: ${item.jenis}",
                                                    fontSize = 10.5.sp,
                                                    color = textSecondary
                                                )
                                            }
                                        }

                                        // Action Buttons: Utama, Edit & Hapus
                                        Row(
                                            horizontalArrangement = Arrangement.spacedBy(4.dp),
                                            verticalAlignment = Alignment.CenterVertically
                                        ) {
                                            TextButton(
                                                onClick = {
                                                    PaymentMethodStore.saveMethods(context, allMethods.map { it.copy(utama = it.id == item.id) })
                                                },
                                                contentPadding = PaddingValues(horizontal = 6.dp, vertical = 0.dp),
                                                modifier = Modifier.height(30.dp)
                                            ) {
                                                Text(
                                                    if (item.utama) "★ Utama" else "Jadikan Utama",
                                                    fontSize = 11.sp,
                                                    fontWeight = FontWeight.Bold,
                                                    color = if (item.utama) Color(0xFF059669) else textSecondary
                                                )
                                            }
                                            FilledTonalButton(
                                                onClick = {
                                                    editingMethod = item
                                                    showFormDialog = true
                                                },
                                                shape = RoundedCornerShape(8.dp),
                                                contentPadding = PaddingValues(horizontal = 10.dp, vertical = 0.dp),
                                                modifier = Modifier.height(30.dp)
                                            ) {
                                                Icon(Icons.Default.Edit, contentDescription = "Edit", modifier = Modifier.size(13.dp))
                                                Spacer(modifier = Modifier.width(4.dp))
                                                Text("Edit", fontSize = 11.sp, fontWeight = FontWeight.SemiBold)
                                            }

                                            OutlinedButton(
                                                onClick = { methodToDelete = item },
                                                shape = RoundedCornerShape(8.dp),
                                                border = androidx.compose.foundation.BorderStroke(1.dp, ApexRed.copy(alpha = 0.4f)),
                                                colors = ButtonDefaults.outlinedButtonColors(contentColor = ApexRed),
                                                contentPadding = PaddingValues(horizontal = 8.dp, vertical = 0.dp),
                                                modifier = Modifier.height(30.dp)
                                            ) {
                                                Icon(Icons.Default.DeleteOutline, contentDescription = "Hapus", modifier = Modifier.size(13.dp))
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                Spacer(modifier = Modifier.height(14.dp))

                // Tombol Tambah Metode Baru
                Button(
                    onClick = {
                        editingMethod = null
                        showFormDialog = true
                    },
                    colors = ButtonDefaults.buttonColors(containerColor = ApexRed),
                    shape = RoundedCornerShape(12.dp),
                    modifier = Modifier
                        .fillMaxWidth()
                        .height(44.dp)
                ) {
                    Icon(Icons.Default.Add, contentDescription = null, modifier = Modifier.size(18.dp))
                    Spacer(modifier = Modifier.width(8.dp))
                    Text("Tambah Metode Pembayaran", fontWeight = FontWeight.Bold, fontSize = 13.sp)
                }
            }
        }
    }

    // Modal Form Tambah / Edit
    if (showFormDialog) {
        PaymentMethodFormDialog(
            initial = editingMethod,
            onDismiss = { showFormDialog = false },
            onSave = { saved ->
                val current = allMethods.toMutableList()
                val idx = current.indexOfFirst { it.id == saved.id }
                if (idx >= 0) {
                    current[idx] = saved
                } else {
                    current.add(saved)
                }
                PaymentMethodStore.saveMethods(context, current)
                showFormDialog = false
            }
        )
    }

    // Confirm Delete Dialog
    if (methodToDelete != null) {
        AlertDialog(
            onDismissRequest = { methodToDelete = null },
            icon = {
                Icon(
                    imageVector = Icons.Default.WarningAmber,
                    contentDescription = null,
                    tint = ApexRed,
                    modifier = Modifier.size(28.dp)
                )
            },
            title = {
                Text(
                    text = "Hapus Metode Pembayaran?",
                    fontWeight = FontWeight.Bold,
                    fontSize = 15.sp,
                    color = textPrimary
                )
            },
            text = {
                Text(
                    text = "Metode '${methodToDelete?.nama}' akan dihapus dari pilihan transaksi baru. Riwayat kas yang sudah tercatat sebelumnya tidak akan terpengaruh.",
                    fontSize = 12.sp,
                    color = textSecondary
                )
            },
            confirmButton = {
                Button(
                    onClick = {
                        val toDel = methodToDelete
                        if (toDel != null) {
                            val updated = allMethods.filter { it.id != toDel.id }
                            PaymentMethodStore.saveMethods(context, updated)
                        }
                        methodToDelete = null
                    },
                    colors = ButtonDefaults.buttonColors(containerColor = ApexRed),
                    shape = RoundedCornerShape(8.dp)
                ) {
                    Text("Hapus", color = Color.White, fontWeight = FontWeight.Bold)
                }
            },
            dismissButton = {
                OutlinedButton(
                    onClick = { methodToDelete = null },
                    shape = RoundedCornerShape(8.dp)
                ) {
                    Text("Batal")
                }
            }
        )
    }
}

@Composable
private fun PaymentMethodFormDialog(
    initial: PaymentMethod?,
    onDismiss: () -> Unit,
    onSave: (PaymentMethod) -> Unit
) {
    val isDark = MaterialTheme.colorScheme.background.red < 0.5f
    val cardBg = if (isDark) CardDark else Color.White
    val textPrimary = MaterialTheme.colorScheme.onBackground
    val textSecondary = if (isDark) TextSecondary else TextSecondaryLight
    val borderCol = if (isDark) BorderDark else BorderLight

    var nama by remember { mutableStateOf(initial?.nama ?: "") }
    var jenis by remember { mutableStateOf(initial?.jenis ?: "BANK") } // TUNAI, BANK, EWALLET, QRIS, LAINNYA
    var tipe by remember { mutableStateOf(initial?.tipe ?: "SEMUA") } // SEMUA, MASUK, KELUAR
    var nomorRekening by remember { mutableStateOf(initial?.nomorRekening ?: "") }
    var atasNama by remember { mutableStateOf(initial?.atasNama ?: "") }

    Dialog(
        onDismissRequest = onDismiss,
        properties = DialogProperties(usePlatformDefaultWidth = false)
    ) {
        Card(
            shape = RoundedCornerShape(18.dp),
            colors = CardDefaults.cardColors(containerColor = cardBg),
            modifier = Modifier
                .fillMaxWidth(0.92f)
                .padding(vertical = 16.dp)
        ) {
            Column(
                modifier = Modifier.padding(20.dp),
                verticalArrangement = Arrangement.spacedBy(12.dp)
            ) {
                // Header Form
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.SpaceBetween,
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Text(
                        text = if (initial == null) "Tambah Metode Pembayaran" else "Edit Metode Pembayaran",
                        fontSize = 16.sp,
                        fontWeight = FontWeight.Bold,
                        color = textPrimary
                    )
                    IconButton(
                        onClick = onDismiss,
                        modifier = Modifier.size(32.dp)
                    ) {
                        Icon(
                            imageVector = Icons.Default.Close,
                            contentDescription = "Tutup",
                            tint = textSecondary,
                            modifier = Modifier.size(18.dp)
                        )
                    }
                }

                HorizontalDivider(color = borderCol.copy(alpha = 0.5f))

                // Input Nama Akun
                OutlinedTextField(
                    value = nama,
                    onValueChange = { nama = it },
                    label = { Text("Nama Akun / Kas", fontSize = 12.sp) },
                    placeholder = { Text("Contoh: BCA Operasional, Kas Kecil", fontSize = 12.sp) },
                    singleLine = true,
                    modifier = Modifier.fillMaxWidth(),
                    shape = RoundedCornerShape(10.dp)
                )

                // Jenis Akun Chips
                Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    Text("Jenis Akun", fontSize = 11.sp, fontWeight = FontWeight.Bold, color = textSecondary)
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.spacedBy(6.dp)
                    ) {
                        listOf("BANK" to "Bank", "TUNAI" to "Tunai", "QRIS" to "QRIS", "EWALLET" to "E-Wallet").forEach { (key, label) ->
                            val isSel = jenis == key
                            Surface(
                                shape = RoundedCornerShape(8.dp),
                                color = if (isSel) ApexRed else Color.Transparent,
                                border = androidx.compose.foundation.BorderStroke(1.dp, if (isSel) ApexRed else borderCol),
                                modifier = Modifier
                                    .weight(1f)
                                    .clickable { jenis = key }
                            ) {
                                Box(
                                    contentAlignment = Alignment.Center,
                                    modifier = Modifier.padding(vertical = 7.dp)
                                ) {
                                    Text(
                                        text = label,
                                        fontSize = 11.sp,
                                        fontWeight = if (isSel) FontWeight.Bold else FontWeight.Medium,
                                        color = if (isSel) Color.White else textPrimary
                                    )
                                }
                            }
                        }
                    }
                }

                // Berlaku Untuk (Arus Kas)
                Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    Text("Penggunaan Arus Kas", fontSize = 11.sp, fontWeight = FontWeight.Bold, color = textSecondary)
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.spacedBy(6.dp)
                    ) {
                        listOf("SEMUA" to "Keduanya", "MASUK" to "Pemasukan Saja", "KELUAR" to "Pengeluaran Saja").forEach { (key, label) ->
                            val isSel = tipe == key
                            Surface(
                                shape = RoundedCornerShape(8.dp),
                                color = if (isSel) ApexRed else Color.Transparent,
                                border = androidx.compose.foundation.BorderStroke(1.dp, if (isSel) ApexRed else borderCol),
                                modifier = Modifier
                                    .weight(1f)
                                    .clickable { tipe = key }
                            ) {
                                Box(
                                    contentAlignment = Alignment.Center,
                                    modifier = Modifier.padding(vertical = 7.dp)
                                ) {
                                    Text(
                                        text = label,
                                        fontSize = 10.5.sp,
                                        fontWeight = if (isSel) FontWeight.Bold else FontWeight.Medium,
                                        color = if (isSel) Color.White else textPrimary
                                    )
                                }
                            }
                        }
                    }
                }

                // Opsional Rekening & Atas Nama (Hanya jika Bank / E-Wallet)
                if (jenis == "BANK" || jenis == "EWALLET") {
                    OutlinedTextField(
                        value = nomorRekening,
                        onValueChange = { nomorRekening = it },
                        label = { Text("Nomor Rekening / No HP (Opsional)", fontSize = 12.sp) },
                        placeholder = { Text("Contoh: 1234567890", fontSize = 12.sp) },
                        singleLine = true,
                        modifier = Modifier.fillMaxWidth(),
                        shape = RoundedCornerShape(10.dp)
                    )
                    OutlinedTextField(
                        value = atasNama,
                        onValueChange = { atasNama = it },
                        label = { Text("Atas Nama Rekening (Opsional)", fontSize = 12.sp) },
                        placeholder = { Text("Contoh: PT IndoPack Lestari", fontSize = 12.sp) },
                        singleLine = true,
                        modifier = Modifier.fillMaxWidth(),
                        shape = RoundedCornerShape(10.dp)
                    )
                }

                Spacer(modifier = Modifier.height(4.dp))

                // Action Buttons
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.spacedBy(10.dp)
                ) {
                    OutlinedButton(
                        onClick = onDismiss,
                        modifier = Modifier.weight(1f),
                        shape = RoundedCornerShape(10.dp)
                    ) {
                        Text("Batal")
                    }
                    Button(
                        onClick = {
                            if (nama.isNotBlank()) {
                                onSave(
                                    PaymentMethod(
                                        id = initial?.id ?: "pm_${System.currentTimeMillis()}",
                                        nama = nama.trim(),
                                        tipe = tipe,
                                        jenis = jenis,
                                        nomorRekening = nomorRekening.trim(),
                                        atasNama = atasNama.trim(),
                                        aktif = initial?.aktif ?: true
                                    )
                                )
                            }
                        },
                        colors = ButtonDefaults.buttonColors(containerColor = ApexRed),
                        modifier = Modifier.weight(1.2f),
                        shape = RoundedCornerShape(10.dp),
                        enabled = nama.isNotBlank()
                    ) {
                        Text("Simpan", fontWeight = FontWeight.Bold, color = Color.White)
                    }
                }
            }
        }
    }
}
