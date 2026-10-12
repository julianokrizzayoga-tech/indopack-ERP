package com.gudangku.admin.ui.screens.cashflow

import androidx.compose.foundation.layout.*
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.gudangku.admin.data.local.entities.HutangPiutangEntity
import com.gudangku.admin.utils.Formatters

/** Rekening tempat uang masuk/keluar; sama dengan pilihan rekening DP di form pesanan. */
val REKENING_LIST = listOf("BCA", "Mandiri", "BRI", "Kas Tunai")

/**
 * Satu-satunya cara melunasi utang/piutang dari layar mana pun: selalu mencatat kas,
 * boleh dicicil (jumlah awal = sisa).
 */
@OptIn(ExperimentalMaterial3Api::class, ExperimentalLayoutApi::class)
@Composable
fun PelunasanDialog(
    item: HutangPiutangEntity,
    onDismiss: () -> Unit,
    onSave: (jumlah: Double, rekening: String) -> Unit
) {
    val isHutang = item.tipe == "HUTANG"
    var jumlahStr by remember(item.id) { mutableStateOf(Formatters.formatNumber(item.nominal)) }
    var rekening by remember(item.id) { mutableStateOf("BCA") }
    val jumlah = Formatters.parseInputRibuan(jumlahStr)
    val valid = jumlah > 0.0 && jumlah <= item.nominal + 0.5

    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(if (isHutang) "Bayar ke ${item.pihak}" else "Terima dari ${item.pihak}", fontWeight = FontWeight.Bold) },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                Text("Sisa ${Formatters.formatRupiah(item.nominal)} • ${item.keterangan}", fontSize = 13.sp)
                OutlinedTextField(
                    value = jumlahStr,
                    onValueChange = { jumlahStr = Formatters.formatInputRibuan(it) },
                    label = { Text("Jumlah dibayar") },
                    prefix = { Text("Rp ") },
                    singleLine = true,
                    isError = jumlahStr.isNotBlank() && !valid,
                    supportingText = {
                        if (jumlahStr.isNotBlank() && !valid) Text("Isi antara Rp 1 dan sisa tagihan")
                        else if (jumlah in 0.5..(item.nominal - 0.5)) Text("Dicatat sebagai cicilan")
                    },
                    keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number),
                    modifier = Modifier.fillMaxWidth()
                )
                Text(if (isHutang) "Dibayar dari" else "Masuk ke", fontSize = 12.sp, fontWeight = FontWeight.Medium)
                FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    REKENING_LIST.forEach { rek ->
                        FilterChip(selected = rekening == rek, onClick = { rekening = rek }, label = { Text(rek) })
                    }
                }
            }
        },
        confirmButton = {
            Button(onClick = { onSave(jumlah, rekening) }, enabled = valid) {
                Text("Simpan Pembayaran")
            }
        },
        dismissButton = { TextButton(onClick = onDismiss) { Text("Batal") } }
    )
}
