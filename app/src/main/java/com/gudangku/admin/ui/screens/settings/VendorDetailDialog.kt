package com.gudangku.admin.ui.screens.settings

import android.content.Intent
import android.net.Uri
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.ArrowBack
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import com.gudangku.admin.data.local.entities.SupplierEntity
import com.gudangku.admin.data.repository.IndopackRepository
import com.gudangku.admin.data.repository.VendorSummary
import com.gudangku.admin.ui.theme.*
import com.gudangku.admin.utils.Formatters
import com.gudangku.admin.utils.PenawaranHarga

/** Detail vendor ala Odoo: data lengkap, ringkasan pembelian & utang, harga terakhir per barang, riwayat PO. */
@Composable
fun VendorDetailDialog(
    supplier: SupplierEntity,
    repository: IndopackRepository,
    onDismiss: () -> Unit
) {
    val context = LocalContext.current
    val isDark = MaterialTheme.colorScheme.background.red < 0.5f
    val bgPage = if (isDark) MaterialTheme.colorScheme.background else Color(0xFFF7F5F0)
    val cardBg = if (isDark) CardDark else Color.White
    val borderCol = if (isDark) BorderDark else BorderLight
    val textPrimary = MaterialTheme.colorScheme.onBackground
    val textSecondary = if (isDark) TextSecondary else TextSecondaryLight

    var summary by remember(supplier.id) { mutableStateOf<VendorSummary?>(null) }
    LaunchedEffect(supplier.id) { summary = repository.getVendorSummary(supplier) }

    @Composable
    fun Kartu(content: @Composable ColumnScope.() -> Unit) {
        Card(
            modifier = Modifier.fillMaxWidth(),
            shape = RoundedCornerShape(14.dp),
            colors = CardDefaults.cardColors(containerColor = cardBg),
            border = BorderStroke(1.dp, borderCol)
        ) {
            Column(modifier = Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(6.dp), content = content)
        }
    }

    @Composable
    fun Judul(text: String) = Text(text, fontSize = 11.sp, fontWeight = FontWeight.Bold, letterSpacing = 0.6.sp, color = textSecondary)

    Dialog(onDismissRequest = onDismiss, properties = DialogProperties(usePlatformDefaultWidth = false)) {
        Column(modifier = Modifier.fillMaxSize().background(bgPage)) {
            Row(
                modifier = Modifier.fillMaxWidth().background(cardBg).padding(horizontal = 4.dp, vertical = 6.dp),
                verticalAlignment = Alignment.CenterVertically
            ) {
                IconButton(onClick = onDismiss) {
                    Icon(Icons.Default.ArrowBack, contentDescription = "Kembali", tint = textPrimary)
                }
                Column(modifier = Modifier.weight(1f)) {
                    Text(supplier.nama, fontSize = 17.sp, fontWeight = FontWeight.Bold, color = textPrimary)
                    Text("Detail Vendor", fontSize = 12.sp, color = textSecondary)
                }
                val nomor = PenawaranHarga.normalisasiNomor(supplier.kontak)
                if (nomor.isNotEmpty()) {
                    TextButton(onClick = {
                        runCatching { context.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse("https://wa.me/$nomor"))) }
                    }) { Text("Chat WA", color = Color(0xFF059669), fontWeight = FontWeight.Bold) }
                }
            }

            val s = summary
            if (s == null) {
                Box(modifier = Modifier.fillMaxSize(), contentAlignment = Alignment.Center) { CircularProgressIndicator(color = ApexRed) }
                return@Column
            }

            LazyColumn(
                modifier = Modifier.fillMaxSize(),
                contentPadding = PaddingValues(16.dp),
                verticalArrangement = Arrangement.spacedBy(10.dp)
            ) {
                item {
                    Kartu {
                        Judul("DATA VENDOR")
                        listOf(
                            "PIC" to supplier.pic,
                            "WhatsApp" to supplier.kontak,
                            "Alamat" to supplier.alamat,
                            "NPWP" to supplier.npwp,
                            "Rekening" to supplier.rekening,
                            "Termin" to "${supplier.terminHari} hari",
                            "Catatan" to supplier.catatan
                        ).filter { !it.second.isNullOrBlank() }.forEach { (label, value) ->
                            Row {
                                Text(label, fontSize = 12.sp, color = textSecondary, modifier = Modifier.width(80.dp))
                                Text(value.orEmpty(), fontSize = 13.sp, color = textPrimary)
                            }
                        }
                    }
                }
                item {
                    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        listOf(
                            "PO" to "${s.pos.size}",
                            "Total beli" to Formatters.formatRupiah(s.totalPembelian),
                            "Utang" to Formatters.formatRupiah(s.utangBelumLunas)
                        ).forEach { (label, value) ->
                            Card(
                                modifier = Modifier.weight(1f),
                                shape = RoundedCornerShape(14.dp),
                                colors = CardDefaults.cardColors(containerColor = cardBg),
                                border = BorderStroke(1.dp, borderCol)
                            ) {
                                Column(modifier = Modifier.padding(10.dp)) {
                                    Text(label, fontSize = 11.sp, color = textSecondary)
                                    Text(
                                        value,
                                        fontSize = 13.sp,
                                        fontWeight = FontWeight.Bold,
                                        color = if (label == "Utang" && s.utangBelumLunas > 0) ApexRed else textPrimary
                                    )
                                }
                            }
                        }
                    }
                }
                item {
                    Kartu {
                        Judul("HARGA BELI TERAKHIR")
                        if (s.hargaTerakhir.isEmpty()) {
                            Text("Belum ada PO dari vendor ini.", fontSize = 12.sp, color = textSecondary)
                        }
                        s.hargaTerakhir.forEach { h ->
                            Row(verticalAlignment = Alignment.CenterVertically) {
                                Column(modifier = Modifier.weight(1f)) {
                                    Text(h.namaBarang, fontSize = 13.sp, fontWeight = FontWeight.SemiBold, color = textPrimary)
                                    Text("${h.kodeBarang} · ${h.tanggal}", fontSize = 11.sp, color = textSecondary)
                                }
                                Column(horizontalAlignment = Alignment.End) {
                                    Text(Formatters.formatRupiah(h.hargaTerakhir), fontSize = 13.sp, fontWeight = FontWeight.Bold, color = textPrimary)
                                    h.hargaSebelumnya?.takeIf { it != h.hargaTerakhir }?.let { lama ->
                                        val naik = h.hargaTerakhir > lama
                                        Text(
                                            (if (naik) "▲ naik dari " else "▼ turun dari ") + Formatters.formatRupiah(lama),
                                            fontSize = 11.sp,
                                            color = if (naik) ApexRed else Color(0xFF059669)
                                        )
                                    }
                                }
                            }
                        }
                    }
                }
                item { Judul("RIWAYAT PO") }
                if (s.pos.isEmpty()) {
                    item { Text("Belum ada PO.", fontSize = 12.sp, color = textSecondary) }
                }
                items(s.pos, key = { it.id }) { po ->
                    Kartu {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Text(po.nomorPO, fontFamily = FontFamily.Monospace, fontSize = 12.sp, fontWeight = FontWeight.Bold, color = ApexRed, modifier = Modifier.weight(1f))
                            Text(po.status, fontSize = 11.sp, fontWeight = FontWeight.Bold, color = textSecondary)
                        }
                        Row {
                            Text("Dipesan ${po.tanggalPesan}" + (po.diterimaTanggal?.let { " · diterima $it" } ?: ""), fontSize = 11.sp, color = textSecondary, modifier = Modifier.weight(1f))
                            Text(Formatters.formatRupiah(po.totalHarga), fontSize = 13.sp, fontWeight = FontWeight.Bold, color = textPrimary)
                        }
                    }
                }
            }
        }
    }
}
