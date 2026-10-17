package com.gudangku.admin.ui.screens.stock

import android.content.Context
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import com.gudangku.admin.data.local.entities.ProductEntity
import com.gudangku.admin.ui.theme.ApexRed
import com.gudangku.admin.utils.Formatters

private const val PREF_OPNAME = "indopack_opname"
private const val KEY_DRAF = "draf"

/** Hitungan sesi yang belum diterapkan disimpan di HP, supaya bisa dilanjut kalau hitungnya lebih dari sekali duduk. */
private fun bacaDraf(context: Context): Map<String, Int> =
    context.getSharedPreferences(PREF_OPNAME, Context.MODE_PRIVATE).getString(KEY_DRAF, "").orEmpty()
        .lines().mapNotNull { baris ->
            val bagian = baris.split('\t').takeIf { it.size == 2 } ?: return@mapNotNull null
            bagian[1].toIntOrNull()?.let { bagian[0] to it }
        }.toMap()

private fun simpanDraf(context: Context, hitungan: Map<String, Int>) {
    context.getSharedPreferences(PREF_OPNAME, Context.MODE_PRIVATE).edit()
        .putString(KEY_DRAF, hitungan.entries.joinToString("\n") { "${it.key}\t${it.value}" }).apply()
}

/**
 * Sesi stock opname (inventory adjustment Odoo): hitung fisik banyak barang, lihat selisihnya, lalu terapkan sekaligus.
 * Barang yang tidak diisi tidak diubah.
 */
@Composable
fun SesiOpnameDialog(
    products: List<ProductEntity>,
    onDismiss: () -> Unit,
    onTerapkan: (hitungan: Map<String, Int>, onSelesai: () -> Unit) -> Unit
) {
    val context = LocalContext.current
    val hitungan = remember { mutableStateMapOf<String, Int>().apply { putAll(bacaDraf(context)) } }
    var cari by remember { mutableStateOf("") }
    var konfirmasi by remember { mutableStateOf(false) }
    val aktif = remember(products) { products.filter { !it.isArchived }.sortedBy { it.namaBarang } }
    val tampil = aktif.filter { cari.isBlank() || "${it.kodeBarang} ${it.namaBarang}".contains(cari, ignoreCase = true) }
    val selisih = aktif.filter { p -> hitungan[p.kodeBarang]?.let { it != p.stockQty } == true }
    val abu = MaterialTheme.colorScheme.onBackground.copy(alpha = 0.6f)

    Dialog(onDismissRequest = onDismiss, properties = DialogProperties(usePlatformDefaultWidth = false)) {
        Surface(modifier = Modifier.fillMaxSize(), color = MaterialTheme.colorScheme.background) {
            Column(modifier = Modifier.padding(16.dp)) {
                Text("Sesi Stock Opname", fontSize = 18.sp, fontWeight = FontWeight.Bold)
                Text("Isi jumlah fisik (pcs) barang yang dihitung. Hitungan tersimpan otomatis sampai diterapkan.", fontSize = 12.sp, color = abu)
                Spacer(Modifier.height(8.dp))
                OutlinedTextField(
                    value = cari,
                    onValueChange = { cari = it },
                    placeholder = { Text("Cari kode / nama barang") },
                    singleLine = true,
                    shape = RoundedCornerShape(14.dp),
                    modifier = Modifier.fillMaxWidth()
                )
                LazyColumn(modifier = Modifier.weight(1f).padding(top = 8.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    items(tampil, key = { it.kodeBarang }) { p ->
                        val fisik = hitungan[p.kodeBarang]
                        val beda = fisik?.minus(p.stockQty)
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Column(modifier = Modifier.weight(1f)) {
                                Text(p.namaBarang, fontSize = 13.sp, fontWeight = FontWeight.SemiBold)
                                Text(
                                    "Sistem ${Formatters.formatNumber(p.stockQty)}" +
                                        (beda?.takeIf { it != 0 }?.let { " · selisih ${if (it > 0) "+" else ""}${Formatters.formatNumber(it)}" } ?: ""),
                                    fontSize = 11.sp,
                                    color = if (beda != null && beda != 0) ApexRed else abu
                                )
                            }
                            OutlinedTextField(
                                value = fisik?.toString() ?: "",
                                onValueChange = { v ->
                                    val angka = v.filter { it.isDigit() }.take(7)
                                    if (angka.isEmpty()) hitungan.remove(p.kodeBarang) else hitungan[p.kodeBarang] = angka.toInt()
                                    simpanDraf(context, hitungan)
                                },
                                placeholder = { Text("Fisik") },
                                singleLine = true,
                                keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number),
                                modifier = Modifier.width(110.dp)
                            )
                        }
                    }
                }
                Text(
                    "${hitungan.size} barang dihitung · ${selisih.size} ada selisih",
                    fontSize = 12.sp,
                    fontWeight = FontWeight.SemiBold,
                    modifier = Modifier.padding(vertical = 8.dp)
                )
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    OutlinedButton(onClick = onDismiss, modifier = Modifier.weight(1f)) { Text("Tutup") }
                    Button(
                        onClick = { konfirmasi = true },
                        enabled = selisih.isNotEmpty(),
                        colors = ButtonDefaults.buttonColors(containerColor = ApexRed),
                        modifier = Modifier.weight(1f)
                    ) { Text("Terapkan") }
                }
            }
        }
    }

    if (konfirmasi) {
        AlertDialog(
            onDismissRequest = { konfirmasi = false },
            title = { Text("Terapkan hasil opname?") },
            text = { Text("Stok ${selisih.size} barang disesuaikan ke hitungan fisik. Selisihnya tercatat sebagai kerugian/keuntungan persediaan.") },
            confirmButton = {
                TextButton(onClick = {
                    konfirmasi = false
                    onTerapkan(hitungan.toMap()) {
                        hitungan.clear()
                        simpanDraf(context, emptyMap())
                        onDismiss()
                    }
                }) { Text("Terapkan", color = ApexRed) }
            },
            dismissButton = { TextButton(onClick = { konfirmasi = false }) { Text("Batal") } }
        )
    }
}
