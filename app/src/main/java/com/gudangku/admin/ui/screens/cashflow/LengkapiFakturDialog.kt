package com.gudangku.admin.ui.screens.cashflow

import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import com.gudangku.admin.data.local.entities.HutangPiutangEntity
import com.gudangku.admin.ui.theme.*
import com.gudangku.admin.utils.Formatters

/** Baris peringatan di kartu utang supplier yang fakturnya belum datang. */
@Composable
fun MenungguFakturBanner(onLengkapi: () -> Unit) {
    Surface(
        shape = RoundedCornerShape(10.dp),
        color = Color(0xFFFEF3C7),
        modifier = Modifier.fillMaxWidth()
    ) {
        Row(
            modifier = Modifier.padding(horizontal = 10.dp, vertical = 6.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(8.dp)
        ) {
            Text("MENUNGGU FAKTUR", fontSize = 10.sp, fontWeight = FontWeight.Bold, color = Color(0xFF92400E), modifier = Modifier.weight(1f))
            TextButton(onClick = onLengkapi, contentPadding = PaddingValues(horizontal = 8.dp, vertical = 0.dp)) {
                Text("Lengkapi Faktur", fontSize = 12.sp, fontWeight = FontWeight.Bold, color = ApexRed)
            }
        }
    }
}

/**
 * Faktur supplier datang belakangan: isi nomor, tanggal, biaya tambahan/potongan.
 * Tampilan mengikuti dialog "Catat Pembayaran Masuk".
 */
@Composable
fun LengkapiFakturDialog(
    item: HutangPiutangEntity,
    onDismiss: () -> Unit,
    onSave: (nomorFaktur: String, tanggalFaktur: String, biayaTambahan: Double, potongan: Double) -> Unit
) {
    val isDark = MaterialTheme.colorScheme.background.red < 0.5f
    val cardBg = if (isDark) CardDark else Color.White
    val borderCol = if (isDark) BorderDark else BorderLight
    val textPrimary = MaterialTheme.colorScheme.onBackground
    val textSecondary = if (isDark) TextSecondary else TextSecondaryLight

    var nomor by remember(item.id) { mutableStateOf("") }
    var tanggal by remember(item.id) { mutableStateOf(Formatters.getCurrentDateStr()) }
    var biayaStr by remember(item.id) { mutableStateOf("") }
    var potonganStr by remember(item.id) { mutableStateOf("") }
    val biaya = Formatters.parseInputRibuan(biayaStr)
    val potongan = Formatters.parseInputRibuan(potonganStr)
    val total = item.nominal + biaya - potongan
    val valid = nomor.isNotBlank() && tanggal.length >= 10 && total > 0.0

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
                    "Lengkapi Faktur ${item.pihak}",
                    style = MaterialTheme.typography.titleMedium.copy(fontWeight = FontWeight.Bold, color = textPrimary)
                )
                Text("Utang dari barang diterima: ${Formatters.formatRupiah(item.nominal)}", fontSize = 12.sp, color = textSecondary)
                Text(
                    "Isi setelah kertas faktur/nota tagihan dari supplier datang: salin nomor faktur & tanggal yang tertulis di kertas itu. " +
                        "Jatuh tempo bayar dihitung dari tanggal faktur. Kalau supplier tidak memberi faktur, isi nomor surat jalan / PO dan tanggal barang datang.",
                    fontSize = 11.sp,
                    color = textSecondary
                )
                OutlinedTextField(
                    value = nomor, onValueChange = { nomor = it },
                    label = { Text("No. faktur supplier") }, singleLine = true,
                    modifier = Modifier.fillMaxWidth(), colors = fieldColors
                )
                OutlinedTextField(
                    value = tanggal, onValueChange = { tanggal = it },
                    label = { Text("Tanggal faktur (yyyy-MM-dd)") }, singleLine = true,
                    modifier = Modifier.fillMaxWidth(), colors = fieldColors
                )
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    OutlinedTextField(
                        value = biayaStr, onValueChange = { biayaStr = Formatters.formatInputRibuan(it) },
                        label = { Text("Ongkir / biaya lain") }, singleLine = true,
                        modifier = Modifier.weight(1f), colors = fieldColors
                    )
                    OutlinedTextField(
                        value = potonganStr, onValueChange = { potonganStr = Formatters.formatInputRibuan(it) },
                        keyboardOptions = androidx.compose.foundation.text.KeyboardOptions(keyboardType = androidx.compose.ui.text.input.KeyboardType.Number),
                        label = { Text("Potongan") }, singleLine = true,
                        modifier = Modifier.weight(1f), colors = fieldColors
                    )
                }
                Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
                    Text("Total faktur", fontSize = 13.sp, color = textSecondary)
                    Text(Formatters.formatRupiah(total), fontSize = 14.sp, fontWeight = FontWeight.Bold, color = ApexRed)
                }
                Text("Jatuh tempo dihitung dari tanggal faktur + termin supplier.", fontSize = 11.sp, color = textSecondary)
                Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    OutlinedButton(
                        onClick = onDismiss,
                        modifier = Modifier.weight(1f),
                        colors = ButtonDefaults.outlinedButtonColors(contentColor = textPrimary)
                    ) { Text("Batal") }
                    Button(
                        onClick = { onSave(nomor, tanggal.take(10), biaya, potongan) },
                        enabled = valid,
                        modifier = Modifier.weight(1f),
                        colors = ButtonDefaults.buttonColors(containerColor = ApexRed)
                    ) { Text("Simpan Faktur", color = Color.White) }
                }
            }
        }
    }
}
