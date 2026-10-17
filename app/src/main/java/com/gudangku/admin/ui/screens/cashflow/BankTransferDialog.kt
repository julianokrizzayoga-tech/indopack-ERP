package com.gudangku.admin.ui.screens.cashflow

import android.net.Uri
import android.widget.Toast
import kotlinx.coroutines.launch
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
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
import com.gudangku.admin.ui.theme.*
import com.gudangku.admin.data.repository.KATEGORI_TRANSFER_INTERNAL
import com.gudangku.admin.utils.Formatters

data class BankTransferCategory(val name: String, val icon: ImageVector)

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun BankTransferDialog(
    viewModel: CashflowViewModel,
    onDismiss: () -> Unit,
    onSuccess: () -> Unit
) {
    val context = LocalContext.current
    val isDark = MaterialTheme.colorScheme.background.red < 0.5f

    val cardBg = if (isDark) CardDark else Color.White
    val subCardBg = if (isDark) CardDarkElevated else SurfaceContainerLow
    val borderCol = if (isDark) BorderDark else BorderLight
    val textPrimary = MaterialTheme.colorScheme.onBackground
    val textSecondary = if (isDark) TextSecondary else TextSecondaryLight

    var txType by remember { mutableStateOf("inflow") } // "inflow" vs "outflow"
    var nominalInput by remember { mutableStateOf("") }
    var selectedBank by remember { mutableStateOf("BCA") }
    var namaPemilik by remember { mutableStateOf("") }
    var noRekening by remember { mutableStateOf("") }
    var noReferensi by remember { mutableStateOf("") }
    var selectedCategory by remember { mutableStateOf("Operasional Pabrik") }
    var tujuanRekening by remember { mutableStateOf("Mandiri") }
    val isInternal = selectedCategory == KATEGORI_TRANSFER_INTERNAL
    var catatan by remember { mutableStateOf("") }
    var buktiPath by remember { mutableStateOf<String?>(null) }

    val scope = rememberCoroutineScope()

    val galleryLauncher = rememberLauncherForActivityResult(
        contract = ActivityResultContracts.GetContent()
    ) { uri: Uri? ->
        uri?.let { selectedUri ->
            scope.launch {
                val saved = com.gudangku.admin.utils.StorageHelper.saveAndUploadImage(context, selectedUri, "transfers", "tf")
                if (saved == null) {
                    Toast.makeText(context, "Gagal menyimpan foto bukti transfer!", Toast.LENGTH_SHORT).show()
                    buktiPath = null
                } else {
                    buktiPath = saved
                    Toast.makeText(context, "Bukti transfer dipilih!", Toast.LENGTH_SHORT).show()
                }
            }
        }
    }

    val transferCategories = listOf(
        // Uang customer & supplier tidak dicatat di sini: lewat pesanan / Utang-Piutang agar tagihannya ikut berkurang
        BankTransferCategory(KATEGORI_TRANSFER_INTERNAL, Icons.Default.SwapHoriz),
        BankTransferCategory("Operasional Pabrik", Icons.Default.PrecisionManufacturing),
        BankTransferCategory("Pendapatan Lain", Icons.Default.Payments),
        BankTransferCategory("Biaya Admin Bank", Icons.Default.AccountBalance)
    )

    ModalBottomSheet(
        onDismissRequest = onDismiss,
        containerColor = cardBg,
        shape = RoundedCornerShape(topStart = 28.dp, topEnd = 28.dp),
        dragHandle = {
            Box(
                modifier = Modifier
                    .padding(top = 10.dp, bottom = 4.dp)
                    .width(48.dp)
                    .height(5.dp)
                    .background(borderCol, CircleShape)
            )
        }
    ) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = 20.dp)
                .padding(bottom = 36.dp)
                .verticalScroll(rememberScrollState()),
            verticalArrangement = Arrangement.spacedBy(16.dp)
        ) {
            // Top App Bar Navigation
            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.SpaceBetween,
                verticalAlignment = Alignment.CenterVertically
            ) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    IconButton(
                        onClick = onDismiss,
                        modifier = Modifier.size(32.dp)
                    ) {
                        Icon(Icons.Default.ArrowBack, contentDescription = "Kembali", tint = textPrimary)
                    }
                    Spacer(modifier = Modifier.width(8.dp))
                    Column {
                        Text("Transaksi Transfer Bank", fontWeight = FontWeight.Bold, fontSize = 17.sp, color = textPrimary)
                        Text("PT IndoPack Lestari • Ledger Mutasi", fontSize = 11.sp, color = textSecondary)
                    }
                }

                Surface(
                    shape = RoundedCornerShape(20.dp),
                    color = StitchTertiaryContainer
                ) {
                    Row(
                        modifier = Modifier.padding(horizontal = 8.dp, vertical = 4.dp),
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Box(modifier = Modifier.size(6.dp).background(StitchTertiaryDark, CircleShape))
                        Spacer(modifier = Modifier.width(4.dp))
                        Text("Buku Kas", fontSize = 10.sp, fontWeight = FontWeight.Bold, color = StitchTertiaryDark)
                    }
                }
            }

            // 1. Transaction Type Toggle
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .height(46.dp)
                    .clip(RoundedCornerShape(12.dp))
                    .background(subCardBg)
                    .padding(4.dp)
            ) {
                val isInflow = txType == "inflow"
                Surface(
                    shape = RoundedCornerShape(9.dp),
                    color = if (isInflow) StitchTertiaryDark else Color.Transparent,
                    modifier = Modifier.weight(1f).fillMaxHeight().clickable { txType = "inflow" }
                ) {
                    Row(
                        horizontalArrangement = Arrangement.Center,
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Icon(
                            Icons.Default.ArrowDownward,
                            contentDescription = null,
                            tint = if (isInflow) Color.White else textSecondary,
                            modifier = Modifier.size(16.dp)
                        )
                        Spacer(modifier = Modifier.width(6.dp))
                        Text(
                            "Uang Masuk",
                            fontWeight = if (isInflow) FontWeight.Bold else FontWeight.Medium,
                            fontSize = 12.sp,
                            color = if (isInflow) Color.White else textSecondary
                        )
                    }
                }

                val isOutflow = txType == "outflow"
                Surface(
                    shape = RoundedCornerShape(9.dp),
                    color = if (isOutflow) ApexRed else Color.Transparent,
                    modifier = Modifier.weight(1f).fillMaxHeight().clickable { txType = "outflow" }
                ) {
                    Row(
                        horizontalArrangement = Arrangement.Center,
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Icon(
                            Icons.Default.ArrowUpward,
                            contentDescription = null,
                            tint = if (isOutflow) Color.White else textSecondary,
                            modifier = Modifier.size(16.dp)
                        )
                        Spacer(modifier = Modifier.width(6.dp))
                        Text(
                            "Uang Keluar / Transfer",
                            fontWeight = if (isOutflow) FontWeight.Bold else FontWeight.Medium,
                            fontSize = 12.sp,
                            color = if (isOutflow) Color.White else textSecondary
                        )
                    }
                }
            }

            // 2. Nominal Input Card
            Card(
                colors = CardDefaults.cardColors(containerColor = cardBg),
                shape = RoundedCornerShape(14.dp),
                border = androidx.compose.foundation.BorderStroke(1.dp, borderCol),
                modifier = Modifier.fillMaxWidth()
            ) {
                Column(modifier = Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.SpaceBetween,
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Text("Besar Nominal Transaksi", fontSize = 12.sp, fontWeight = FontWeight.Bold, color = textPrimary)
                        Surface(shape = RoundedCornerShape(6.dp), color = subCardBg) {
                            Text("IDR Ledger", fontSize = 10.sp, color = textSecondary, modifier = Modifier.padding(horizontal = 6.dp, vertical = 2.dp))
                        }
                    }

                    Surface(
                        shape = RoundedCornerShape(10.dp),
                        color = subCardBg,
                        modifier = Modifier.fillMaxWidth()
                    ) {
                        Row(
                            modifier = Modifier.padding(horizontal = 14.dp, vertical = 10.dp),
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Text("Rp", fontSize = 20.sp, fontWeight = FontWeight.Bold, color = ApexRed)
                            Spacer(modifier = Modifier.width(10.dp))
                            OutlinedTextField(
                                value = nominalInput,
                                onValueChange = { nominalInput = Formatters.formatInputRibuan(it) },
                                keyboardOptions = androidx.compose.foundation.text.KeyboardOptions(keyboardType = androidx.compose.ui.text.input.KeyboardType.Number),
                                singleLine = true,
                                textStyle = LocalTextStyle.current.copy(
                                    fontSize = 20.sp,
                                    fontWeight = FontWeight.Bold,
                                    color = textPrimary
                                ),
                                colors = OutlinedTextFieldDefaults.colors(
                                    focusedBorderColor = Color.Transparent,
                                    unfocusedBorderColor = Color.Transparent
                                ),
                                modifier = Modifier.weight(1f)
                            )
                        }
                    }

                    // Quick Chips
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .horizontalScroll(rememberScrollState()),
                        horizontalArrangement = Arrangement.spacedBy(6.dp)
                    ) {
                        val chips = listOf(
                            1000000L to "+1 Jt",
                            5000000L to "+5 Jt",
                            10000000L to "+10 Jt"
                        )
                        chips.forEach { (amt, label) ->
                            Surface(
                                shape = RoundedCornerShape(20.dp),
                                color = subCardBg,
                                border = androidx.compose.foundation.BorderStroke(1.dp, borderCol),
                                modifier = Modifier.clickable {
                                    val cur = Formatters.parseInputRibuan(nominalInput).toLong()
                                    nominalInput = Formatters.formatInputRibuan((cur + amt).toString())
                                }
                            ) {
                                Text(
                                    text = label,
                                    fontSize = 11.sp,
                                    fontWeight = FontWeight.Medium,
                                    color = textPrimary,
                                    modifier = Modifier.padding(horizontal = 12.dp, vertical = 6.dp)
                                )
                            }
                        }
                    }
                }
            }

            // 3. Detail Bank & Rekening
            Card(
                colors = CardDefaults.cardColors(containerColor = cardBg),
                shape = RoundedCornerShape(14.dp),
                border = androidx.compose.foundation.BorderStroke(1.dp, borderCol),
                modifier = Modifier.fillMaxWidth()
            ) {
                Column(modifier = Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Icon(Icons.Default.AccountBalance, contentDescription = null, tint = ApexRed, modifier = Modifier.size(18.dp))
                        Spacer(modifier = Modifier.width(8.dp))
                        Text("Detail Bank & Rekening", fontSize = 13.sp, fontWeight = FontWeight.Bold, color = textPrimary)
                    }

                    Text("Pilih Rekening Bank Perusahaan/Mitra", fontSize = 11.sp, color = textSecondary)

                    // Bank Pills
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .horizontalScroll(rememberScrollState()),
                        horizontalArrangement = Arrangement.spacedBy(6.dp)
                    ) {
                        listOf("BCA", "Mandiri", "BRI", "BNI", "Permata", "BSI", "Bank Jago", "CIMB").forEach { b ->
                            val isSel = selectedBank == b
                            Surface(
                                shape = RoundedCornerShape(20.dp),
                                color = if (isSel) ApexRed else subCardBg,
                                border = if (isSel) null else androidx.compose.foundation.BorderStroke(1.dp, borderCol),
                                modifier = Modifier.clickable { selectedBank = b }
                            ) {
                                Text(
                                    text = b,
                                    fontSize = 11.sp,
                                    fontWeight = if (isSel) FontWeight.Bold else FontWeight.Normal,
                                    color = if (isSel) Color.White else textPrimary,
                                    modifier = Modifier.padding(horizontal = 12.dp, vertical = 6.dp)
                                )
                            }
                        }
                    }

                    // Inputs
                    OutlinedTextField(
                        value = namaPemilik,
                        onValueChange = { namaPemilik = it },
                        label = { Text("Nama Pemilik Rekening / Pengirim", fontSize = 11.sp) },
                        leadingIcon = { Icon(Icons.Default.Person, contentDescription = null, modifier = Modifier.size(16.dp)) },
                        singleLine = true,
                        modifier = Modifier.fillMaxWidth(),
                        shape = RoundedCornerShape(10.dp)
                    )

                    OutlinedTextField(
                        value = noRekening,
                        onValueChange = { noRekening = it },
                        label = { Text("Nomor Rekening Pengirim / Tujuan", fontSize = 11.sp) },
                        leadingIcon = { Icon(Icons.Default.CreditCard, contentDescription = null, modifier = Modifier.size(16.dp)) },
                        singleLine = true,
                        modifier = Modifier.fillMaxWidth(),
                        shape = RoundedCornerShape(10.dp)
                    )

                    OutlinedTextField(
                        value = noReferensi,
                        onValueChange = { noReferensi = it },
                        label = { Text("Nomor Referensi M-Banking / Mutasi ID", fontSize = 11.sp) },
                        leadingIcon = { Icon(Icons.Default.Tag, contentDescription = null, modifier = Modifier.size(16.dp)) },
                        singleLine = true,
                        modifier = Modifier.fillMaxWidth(),
                        shape = RoundedCornerShape(10.dp)
                    )
                }
            }

            // 4. Kategori & Alokasi Jurnal
            Card(
                colors = CardDefaults.cardColors(containerColor = cardBg),
                shape = RoundedCornerShape(14.dp),
                border = androidx.compose.foundation.BorderStroke(1.dp, borderCol),
                modifier = Modifier.fillMaxWidth()
            ) {
                Column(modifier = Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Icon(Icons.Default.Category, contentDescription = null, tint = ApexRed, modifier = Modifier.size(18.dp))
                        Spacer(modifier = Modifier.width(8.dp))
                        Text("Kategori & Alokasi Jurnal", fontSize = 13.sp, fontWeight = FontWeight.Bold, color = textPrimary)
                    }

                    Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                        transferCategories.chunked(2).forEach { pair ->
                            Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                                pair.forEach { cat ->
                                    val isSel = selectedCategory == cat.name
                                    Surface(
                                        shape = RoundedCornerShape(10.dp),
                                        color = if (isSel) ApexRed else subCardBg,
                                        border = if (isSel) null else androidx.compose.foundation.BorderStroke(1.dp, borderCol),
                                        modifier = Modifier.weight(1f).clickable { selectedCategory = cat.name }
                                    ) {
                                        Row(
                                            modifier = Modifier.padding(horizontal = 10.dp, vertical = 9.dp),
                                            verticalAlignment = Alignment.CenterVertically
                                        ) {
                                            Icon(
                                                cat.icon,
                                                contentDescription = null,
                                                tint = if (isSel) Color.White else ApexRed,
                                                modifier = Modifier.size(16.dp)
                                            )
                                            Spacer(modifier = Modifier.width(6.dp))
                                            Text(
                                                cat.name,
                                                fontSize = 11.sp,
                                                fontWeight = if (isSel) FontWeight.Bold else FontWeight.Medium,
                                                color = if (isSel) Color.White else textPrimary,
                                                maxLines = 1
                                            )
                                        }
                                    }
                                }
                            }
                        }
                    }

                    if (isInternal) {
                        Text("Pindah dari $selectedBank ke", fontSize = 11.sp, color = textSecondary)
                        Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                            rememberRekeningList().filter { it != selectedBank }.forEach { rek ->
                                val isSel = tujuanRekening == rek
                                Surface(
                                    shape = RoundedCornerShape(20.dp),
                                    color = if (isSel) ApexRed else subCardBg,
                                    border = if (isSel) null else androidx.compose.foundation.BorderStroke(1.dp, borderCol),
                                    modifier = Modifier.clickable { tujuanRekening = rek }
                                ) {
                                    Text(
                                        text = rek,
                                        fontSize = 11.sp,
                                        fontWeight = if (isSel) FontWeight.Bold else FontWeight.Normal,
                                        color = if (isSel) Color.White else textPrimary,
                                        modifier = Modifier.padding(horizontal = 12.dp, vertical = 6.dp)
                                    )
                                }
                            }
                        }
                        Text("Saldo per rekening berubah, total kas dan laba tidak.", fontSize = 11.sp, color = textSecondary)
                    } else {
                        Text(
                            "Uang dari customer dicatat di halaman pesanan, dan pembayaran ke supplier di Utang/Piutang, supaya tagihannya ikut berkurang.",
                            fontSize = 11.sp,
                            color = textSecondary
                        )
                    }

                    OutlinedTextField(
                        value = catatan,
                        onValueChange = { catatan = it },
                        label = { Text("Catatan Transaksi / Keterangan Batch", fontSize = 11.sp) },
                        minLines = 2,
                        modifier = Modifier.fillMaxWidth(),
                        shape = RoundedCornerShape(10.dp)
                    )
                }
            }

            // 5. Bukti Transfer Bank
            Card(
                colors = CardDefaults.cardColors(containerColor = cardBg),
                shape = RoundedCornerShape(14.dp),
                border = androidx.compose.foundation.BorderStroke(1.dp, borderCol),
                modifier = Modifier.fillMaxWidth()
            ) {
                Column(modifier = Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.SpaceBetween,
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Icon(Icons.Default.Receipt, contentDescription = null, tint = StitchTertiaryDark, modifier = Modifier.size(18.dp))
                            Spacer(modifier = Modifier.width(8.dp))
                            Text("Bukti Transfer Bank", fontSize = 13.sp, fontWeight = FontWeight.Bold, color = textPrimary)
                        }
                        Surface(shape = RoundedCornerShape(6.dp), color = StitchTertiaryContainer) {
                            Text("Siap Lampir", fontSize = 9.sp, fontWeight = FontWeight.Bold, color = StitchTertiaryDark, modifier = Modifier.padding(horizontal = 6.dp, vertical = 2.dp))
                        }
                    }

                    Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        Button(
                            onClick = { galleryLauncher.launch("image/*") },
                            modifier = Modifier.weight(1f),
                            shape = RoundedCornerShape(10.dp),
                            colors = ButtonDefaults.buttonColors(containerColor = subCardBg, contentColor = textPrimary)
                        ) {
                            Icon(Icons.Default.PhotoCamera, contentDescription = null, modifier = Modifier.size(16.dp))
                            Spacer(modifier = Modifier.width(6.dp))
                            Text("Foto Struk", fontSize = 11.sp, fontWeight = FontWeight.SemiBold)
                        }

                        Button(
                            onClick = { galleryLauncher.launch("image/*") },
                            modifier = Modifier.weight(1f),
                            shape = RoundedCornerShape(10.dp),
                            colors = ButtonDefaults.buttonColors(containerColor = subCardBg, contentColor = textPrimary)
                        ) {
                            Icon(Icons.Default.UploadFile, contentDescription = null, modifier = Modifier.size(16.dp))
                            Spacer(modifier = Modifier.width(6.dp))
                            Text("Upload Bukti", fontSize = 11.sp, fontWeight = FontWeight.SemiBold)
                        }
                    }
                }
            }

            // 6. Action Buttons
            Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                OutlinedButton(
                    onClick = onDismiss,
                    shape = RoundedCornerShape(10.dp),
                    modifier = Modifier.weight(1f).height(46.dp)
                ) {
                    Text("Batal", fontWeight = FontWeight.SemiBold, fontSize = 13.sp)
                }

                Button(
                    onClick = {
                        val nom = Formatters.parseInputRibuan(nominalInput)
                        if (nom <= 0.0) {
                            Toast.makeText(context, "Nominal tidak boleh kosong!", Toast.LENGTH_SHORT).show()
                            return@Button
                        }

                        if (isInternal) {
                            viewModel.recordInternalTransfer(selectedBank, tujuanRekening, nom, catatan) { onSuccess() }
                            return@Button
                        }
                        val fullKet = "$selectedCategory: $catatan (Ref: $noReferensi • a.n $namaPemilik • Rek: $noRekening)"
                        viewModel.saveCashTransaction(
                            nominal = nom,
                            tanggal = Formatters.getCurrentDateStr(),
                            kategori = selectedCategory,
                            tipe = if (txType == "inflow") "MASUK" else "KELUAR",
                            metode = "Transfer Bank",
                            sumberDana = selectedBank,
                            keterangan = fullKet,
                            buktiPath = buktiPath,
                            onSuccess = {
                                Toast.makeText(context, "Mutasi Transfer Bank Berhasil Disimpan!", Toast.LENGTH_SHORT).show()
                                onSuccess()
                            }
                        )
                    },
                    shape = RoundedCornerShape(10.dp),
                    colors = ButtonDefaults.buttonColors(containerColor = ApexRed),
                    modifier = Modifier.weight(1.5f).height(46.dp)
                ) {
                    Icon(Icons.Default.Send, contentDescription = null, modifier = Modifier.size(16.dp))
                    Spacer(modifier = Modifier.width(6.dp))
                    Text("Simpan Transfer", fontWeight = FontWeight.Bold, fontSize = 13.sp)
                }
            }
        }
    }
}
