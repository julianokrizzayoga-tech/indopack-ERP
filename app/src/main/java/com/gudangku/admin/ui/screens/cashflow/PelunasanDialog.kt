package com.gudangku.admin.ui.screens.cashflow

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import kotlinx.coroutines.launch
import com.gudangku.admin.data.local.entities.HutangPiutangEntity
import com.gudangku.admin.ui.theme.*
import com.gudangku.admin.utils.Formatters

/** Rekening/kas aktif dari Pengaturan > Metode Pembayaran; daftar cadangan kalau belum diatur. */
@Composable
fun rememberRekeningList(): List<String> {
    val context = androidx.compose.ui.platform.LocalContext.current
    return remember {
        com.gudangku.admin.utils.PaymentMethodStore.getAll(context)
            .filter { it.aktif && (it.jenis == "BANK" || it.jenis == "TUNAI") }
            .map { it.nama }
            .distinct()
            .ifEmpty { listOf("BCA", "Mandiri", "BRI", "Kas Tunai") }
    }
}

/** Nama rekening yang berarti uang tunai (tidak lewat bank). */
fun isRekeningTunai(nama: String) = nama.contains("Tunai", ignoreCase = true)

/** Tombol pilih foto bukti transfer (dipakai semua dialog pembayaran). Upload dilakukan saat simpan. */
@Composable
fun BuktiTransferPicker(uri: android.net.Uri?, onPick: (android.net.Uri) -> Unit) {
    val launcher = androidx.activity.compose.rememberLauncherForActivityResult(
        androidx.activity.result.contract.ActivityResultContracts.PickVisualMedia()
    ) { picked -> if (picked != null) onPick(picked) }
    OutlinedButton(
        onClick = {
            launcher.launch(
                androidx.activity.result.PickVisualMediaRequest(
                    androidx.activity.result.contract.ActivityResultContracts.PickVisualMedia.ImageOnly
                )
            )
        },
        modifier = Modifier.fillMaxWidth(),
        border = BorderStroke(1.dp, if (uri == null) ApexRed else StitchTertiary),
        colors = ButtonDefaults.outlinedButtonColors(contentColor = if (uri == null) ApexRed else StitchTertiaryDark)
    ) {
        Text(if (uri == null) "Lampirkan foto bukti transfer (wajib)" else "Bukti transfer terlampir · ganti", fontSize = 12.sp)
    }
}

/** Simpan foto bukti ke penyimpanan app + cloud; null kalau gagal. */
suspend fun uploadBuktiTransfer(context: android.content.Context, uri: android.net.Uri): String? =
    com.gudangku.admin.utils.StorageHelper.saveAndUploadImage(context, uri, "payments", "proof")

/**
 * Satu-satunya cara melunasi utang/piutang dari layar mana pun: selalu mencatat kas,
 * boleh dicicil (jumlah awal = sisa). Tampilan mengikuti dialog "Catat Pembayaran Masuk" di detail pesanan.
 */
@Composable
fun PelunasanDialog(
    item: HutangPiutangEntity,
    onDismiss: () -> Unit,
    onSave: (jumlah: Double, rekening: String, buktiPath: String?) -> Unit
) {
    val context = androidx.compose.ui.platform.LocalContext.current
    val scope = rememberCoroutineScope()
    var buktiUri by remember(item.id) { mutableStateOf<android.net.Uri?>(null) }
    var menyimpan by remember(item.id) { mutableStateOf(false) }
    val isDark = MaterialTheme.colorScheme.background.red < 0.5f
    val cardBg = if (isDark) CardDark else Color.White
    val borderCol = if (isDark) BorderDark else BorderLight
    val textPrimary = MaterialTheme.colorScheme.onBackground
    val textSecondary = if (isDark) TextSecondary else TextSecondaryLight

    val isHutang = item.tipe == "HUTANG"
    var jumlahStr by remember(item.id) { mutableStateOf(Formatters.formatNumber(item.nominal)) }
    val rekeningList = rememberRekeningList()
    var rekening by remember(item.id) { mutableStateOf(rekeningList.first()) }
    val jumlah = Formatters.parseInputRibuan(jumlahStr)
    // Pembayaran invoice lewat transfer wajib bukti (aturan sama dengan Catat Pembayaran di detail pesanan)
    val wajibBukti = !isHutang && item.id.startsWith(INVOICE_PIUTANG_PREFIX) && !isRekeningTunai(rekening)
    val valid = jumlah > 0.0 && jumlah <= item.nominal + 0.5 && (!wajibBukti || buktiUri != null) && !menyimpan

    val fieldColors = OutlinedTextFieldDefaults.colors(
        focusedBorderColor = ApexRed,
        unfocusedBorderColor = borderCol,
        focusedTextColor = textPrimary,
        unfocusedTextColor = textPrimary,
        focusedLabelColor = ApexRed,
        unfocusedLabelColor = textSecondary
    )

    Dialog(onDismissRequest = onDismiss) {
        Card(
            modifier = Modifier.fillMaxWidth().padding(8.dp),
            shape = RoundedCornerShape(14.dp),
            colors = CardDefaults.cardColors(containerColor = cardBg)
        ) {
            Column(modifier = Modifier.padding(18.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                Text(
                    if (isHutang) "Bayar ke ${item.pihak}" else "Terima dari ${item.pihak}",
                    style = MaterialTheme.typography.titleMedium.copy(fontWeight = FontWeight.Bold, color = textPrimary)
                )
                Text("Sisa ${Formatters.formatRupiah(item.nominal)} • ${item.keterangan}", fontSize = 12.sp, color = textSecondary)

                OutlinedTextField(
                    value = jumlahStr,
                    onValueChange = { jumlahStr = Formatters.formatInputRibuan(it) },
                    label = { Text("Jumlah (Rp)") },
                    singleLine = true,
                    isError = jumlahStr.isNotBlank() && !valid,
                    supportingText = {
                        if (jumlahStr.isNotBlank() && !valid) Text("Isi antara Rp 1 dan sisa tagihan")
                        else if (jumlah in 0.5..(item.nominal - 0.5)) Text("Dicatat sebagai cicilan")
                    },
                    modifier = Modifier.fillMaxWidth(),
                    colors = fieldColors
                )

                Text(if (isHutang) "Dibayar dari" else "Masuk ke", fontSize = 12.sp, fontWeight = FontWeight.Medium, color = textSecondary)
                Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    rekeningList.forEach { rek ->
                        val isSel = rekening == rek
                        Surface(
                            shape = RoundedCornerShape(12.dp),
                            color = if (isSel) ApexRed else cardBg,
                            border = if (isSel) null else BorderStroke(1.dp, borderCol),
                            modifier = Modifier.clickable { rekening = rek }
                        ) {
                            Text(
                                text = rek,
                                fontSize = 12.sp,
                                fontWeight = if (isSel) FontWeight.Bold else FontWeight.Normal,
                                color = if (isSel) Color.White else textPrimary,
                                modifier = Modifier.padding(horizontal = 10.dp, vertical = 5.dp)
                            )
                        }
                    }
                }

                if (wajibBukti) {
                    BuktiTransferPicker(buktiUri) { buktiUri = it }
                }

                Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    OutlinedButton(
                        onClick = onDismiss,
                        modifier = Modifier.weight(1f),
                        colors = ButtonDefaults.outlinedButtonColors(contentColor = textPrimary)
                    ) {
                        Text("Batal")
                    }
                    Button(
                        onClick = {
                            val uri = buktiUri
                            if (!wajibBukti || uri == null) {
                                onSave(jumlah, rekening, null)
                            } else {
                                menyimpan = true
                                scope.launch {
                                    val path = uploadBuktiTransfer(context, uri)
                                    menyimpan = false
                                    if (path == null) {
                                        android.widget.Toast.makeText(context, "Gagal menyimpan foto bukti transfer", android.widget.Toast.LENGTH_SHORT).show()
                                    } else {
                                        onSave(jumlah, rekening, path)
                                    }
                                }
                            }
                        },
                        enabled = valid,
                        modifier = Modifier.weight(1f),
                        colors = ButtonDefaults.buttonColors(containerColor = ApexRed)
                    ) {
                        Text("Simpan Kas", color = Color.White)
                    }
                }
            }
        }
    }
}
