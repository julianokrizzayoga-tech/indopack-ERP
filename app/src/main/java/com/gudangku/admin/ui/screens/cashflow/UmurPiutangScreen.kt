package com.gudangku.admin.ui.screens.cashflow

import android.content.Intent
import android.net.Uri
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.navigation.NavController
import com.gudangku.admin.GudangKuApp
import com.gudangku.admin.data.repository.PiutangCustomer
import com.gudangku.admin.ui.theme.ApexRed
import com.gudangku.admin.utils.Formatters
import com.gudangku.admin.utils.PenawaranHarga
import com.gudangku.admin.utils.PengingatTagihan

/** Umur piutang (aged receivable Odoo): siapa yang telat bayar, berapa lama, dan tombol tagih lewat WA. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun UmurPiutangScreen(navController: NavController) {
    val context = LocalContext.current
    val repository = (context.applicationContext as GudangKuApp).repository
    var daftar by remember { mutableStateOf<List<PiutangCustomer>?>(null) }
    LaunchedEffect(Unit) { daftar = repository.umurPiutang() }

    Scaffold(
        containerColor = Color(0xFFF7F5F0),
        topBar = {
            TopAppBar(
                title = { Text("Umur Piutang", fontWeight = FontWeight.Bold) },
                navigationIcon = {
                    IconButton(onClick = { navController.popBackStack() }) { Icon(Icons.AutoMirrored.Filled.ArrowBack, contentDescription = "Kembali") }
                },
                colors = TopAppBarDefaults.topAppBarColors(containerColor = Color(0xFFF7F5F0))
            )
        }
    ) { padding ->
        val semua = daftar
        if (semua == null) {
            Box(Modifier.fillMaxSize().padding(padding), contentAlignment = Alignment.Center) { CircularProgressIndicator(color = ApexRed) }
            return@Scaffold
        }
        LazyColumn(
            modifier = Modifier.padding(padding),
            contentPadding = PaddingValues(16.dp, 8.dp, 16.dp, 32.dp),
            verticalArrangement = Arrangement.spacedBy(10.dp)
        ) {
            item {
                Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    Ringkas("Total piutang", semua.sumOf { it.total }, Color(0xFF111827), Modifier.weight(1f))
                    Ringkas("Telat > 30 hari", semua.sumOf { it.telat31sd60 + it.telatLebih60 }, ApexRed, Modifier.weight(1f))
                }
                Text(
                    "Hanya pesanan yang sudah dikirim. Tagih yang telat lebih dari 30 hari; tahan pesanan baru untuk yang lebih dari 60 hari.",
                    fontSize = 12.sp, color = Color(0xFF6B7280), modifier = Modifier.padding(top = 8.dp)
                )
            }
            if (semua.isEmpty()) item { Text("Tidak ada piutang. Semua tagihan sudah lunas.", color = Color(0xFF6B7280)) }
            items(semua, key = { it.customerId }) { c ->
                Card(
                    shape = RoundedCornerShape(14.dp),
                    colors = CardDefaults.cardColors(containerColor = Color.White),
                    border = androidx.compose.foundation.BorderStroke(1.dp, Color(0xFFE5E7EB))
                ) {
                    Column(Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Column(Modifier.weight(1f)) {
                                Text(c.nama, fontWeight = FontWeight.Bold, fontSize = 15.sp)
                                Text(
                                    if (c.hariTerlamaTelat > 0) "Telat ${c.hariTerlamaTelat} hari · ${c.tagihan.size} tagihan" else "Belum jatuh tempo · ${c.tagihan.size} tagihan",
                                    fontSize = 12.sp, color = if (c.hariTerlamaTelat > 30) ApexRed else Color(0xFF6B7280)
                                )
                            }
                            Text(Formatters.formatRupiah(c.total), fontWeight = FontWeight.Bold, fontSize = 15.sp)
                        }
                        Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                            Kelompok("Belum", c.belumJatuhTempo, Color(0xFFECFDF5), Color(0xFF059669), Modifier.weight(1f))
                            Kelompok("1–30 hr", c.telat1sd30, Color(0xFFFEF3C7), Color(0xFF92400E), Modifier.weight(1f))
                            Kelompok("31–60 hr", c.telat31sd60, Color(0xFFFFEDD5), Color(0xFF9A3412), Modifier.weight(1f))
                            Kelompok("> 60 hr", c.telatLebih60, Color(0xFFFEE2E2), ApexRed, Modifier.weight(1f))
                        }
                        OutlinedButton(
                            onClick = {
                                val pesan = PengingatTagihan.pesanRekap(c.nama, c.tagihan, PengingatTagihan.rekeningUtama(context))
                                val nomor = PenawaranHarga.normalisasiNomor(c.phone)
                                runCatching {
                                    context.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse("https://wa.me/$nomor?text=" + Uri.encode(pesan))))
                                }
                            },
                            modifier = Modifier.fillMaxWidth()
                        ) { Text(if (c.phone.isNullOrBlank()) "Kirim rekap tagihan (pilih kontak di WA)" else "Tagih via WA", color = ApexRed) }
                    }
                }
            }
        }
    }
}

@Composable
private fun Ringkas(label: String, nilai: Double, warna: Color, modifier: Modifier) {
    Card(
        modifier = modifier,
        shape = RoundedCornerShape(14.dp),
        colors = CardDefaults.cardColors(containerColor = Color.White),
        border = androidx.compose.foundation.BorderStroke(1.dp, Color(0xFFE5E7EB))
    ) {
        Column(Modifier.padding(12.dp)) {
            Text(label, fontSize = 12.sp, color = Color(0xFF6B7280))
            Text(Formatters.formatRupiah(nilai), fontWeight = FontWeight.Bold, fontSize = 16.sp, color = warna)
        }
    }
}

/** Angka ringkas untuk kotak sempit: 1,2 jt / 650 rb. */
private fun singkat(v: Double): String = when {
    v >= 1_000_000 -> String.format("%.1f jt", v / 1_000_000).replace('.', ',')
    else -> "${(v / 1000).toInt()} rb"
}

@Composable
private fun Kelompok(label: String, nilai: Double, latar: Color, warna: Color, modifier: Modifier) {
    val ada = nilai > 0.5
    Surface(modifier = modifier, shape = RoundedCornerShape(8.dp), color = if (ada) latar else Color(0xFFF3F4F6)) {
        Column(Modifier.padding(6.dp)) {
            Text(label, fontSize = 10.sp, color = if (ada) warna else Color(0xFF9CA3AF), fontWeight = FontWeight.Bold, maxLines = 1)
            Text(if (ada) singkat(nilai) else "-", fontSize = 12.sp, color = if (ada) warna else Color(0xFF9CA3AF), maxLines = 1)
        }
    }
}
