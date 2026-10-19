package com.gudangku.admin.ui.screens.reports

import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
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
import com.gudangku.admin.data.repository.AnalisisCustomer
import com.gudangku.admin.ui.theme.ApexRed
import com.gudangku.admin.utils.Formatters
import java.time.LocalDate

/** Analisis penjualan per customer (Odoo: sales analysis): siapa yang paling menguntungkan dan siapa yang lama bayar. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun AnalisisCustomerScreen(navController: NavController) {
    val repository = (LocalContext.current.applicationContext as GudangKuApp).repository
    val periode = listOf("Bulan ini", "3 bulan", "12 bulan")
    var pilih by remember { mutableStateOf("Bulan ini") }
    var data by remember { mutableStateOf<List<AnalisisCustomer>?>(null) }
    LaunchedEffect(pilih) {
        data = null
        val hari = LocalDate.now()
        val dari = when (pilih) {
            "Bulan ini" -> hari.withDayOfMonth(1)
            "3 bulan" -> hari.minusMonths(3)
            else -> hari.minusMonths(12)
        }
        data = repository.analisisCustomer(dari.toString(), hari.toString())
    }

    Scaffold(
        containerColor = Color(0xFFF7F5F0),
        topBar = {
            TopAppBar(
                title = { Text("Analisis per Customer", fontWeight = FontWeight.Bold) },
                navigationIcon = { IconButton(onClick = { navController.popBackStack() }) { Icon(Icons.AutoMirrored.Filled.ArrowBack, contentDescription = "Kembali") } },
                colors = TopAppBarDefaults.topAppBarColors(containerColor = Color(0xFFF7F5F0))
            )
        }
    ) { padding ->
        LazyColumn(Modifier.padding(padding), contentPadding = PaddingValues(16.dp, 8.dp, 16.dp, 32.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
            item {
                Row(Modifier.horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    periode.forEach { p -> FilterChip(selected = pilih == p, onClick = { pilih = p }, label = { Text(p) }) }
                }
                Text("Urut dari laba terbesar. Laba memakai biaya nyata (modal FIFO, jasa sablon, ongkir, fee) per pesanan.",
                    fontSize = 12.sp, color = Color(0xFF6B7280), modifier = Modifier.padding(top = 6.dp))
            }
            val semua = data
            if (semua == null) item { Box(Modifier.fillMaxWidth().padding(24.dp), contentAlignment = Alignment.Center) { CircularProgressIndicator(color = ApexRed) } }
            else if (semua.isEmpty()) item { Text("Belum ada pesanan di periode ini.", color = Color(0xFF6B7280)) }
            else {
                item {
                    Card(shape = RoundedCornerShape(14.dp), colors = CardDefaults.cardColors(containerColor = Color(0xFF111827))) {
                        Row(Modifier.fillMaxWidth().padding(14.dp)) {
                            Column(Modifier.weight(1f)) {
                                Text("Omzet", color = Color(0xFFD1D5DB), fontSize = 12.sp)
                                Text(Formatters.formatRupiah(semua.sumOf { it.omzet }), color = Color.White, fontWeight = FontWeight.Bold)
                            }
                            Column(Modifier.weight(1f)) {
                                Text("Laba", color = Color(0xFFD1D5DB), fontSize = 12.sp)
                                Text(Formatters.formatRupiah(semua.sumOf { it.laba }), color = Color.White, fontWeight = FontWeight.Bold)
                            }
                            Column(Modifier.weight(1f)) {
                                Text("Customer", color = Color(0xFFD1D5DB), fontSize = 12.sp)
                                Text("${semua.size}", color = Color.White, fontWeight = FontWeight.Bold)
                            }
                        }
                    }
                }
                items(semua, key = { it.customerId }) { c -> BarisCustomer(c) }
            }
        }
    }
}

@Composable
private fun BarisCustomer(c: AnalisisCustomer) {
    Card(
        shape = RoundedCornerShape(14.dp),
        colors = CardDefaults.cardColors(containerColor = Color.White),
        border = androidx.compose.foundation.BorderStroke(1.dp, Color(0xFFE5E7EB))
    ) {
        Column(Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(c.nama, fontWeight = FontWeight.Bold, fontSize = 15.sp, modifier = Modifier.weight(1f))
                c.marginPersen?.let { m ->
                    Text("margin ${"%.1f".format(m)}%", fontWeight = FontWeight.Bold, fontSize = 13.sp,
                        color = when { m < 10 -> ApexRed; m < 15 -> Color(0xFF92400E); else -> Color(0xFF059669) })
                }
            }
            Row {
                Angka("Omzet", Formatters.formatRupiah(c.omzet), Modifier.weight(1f))
                Angka("Laba", Formatters.formatRupiah(c.laba), Modifier.weight(1f))
            }
            Row {
                Angka("Pesanan", "${c.jumlahPesanan}", Modifier.weight(1f))
                Angka("Rata-rata bayar", c.rataHariBayar?.let { "${it.toInt()} hari" } ?: "-", Modifier.weight(1f))
            }
            if (c.piutang > 0.5) Text("Piutang terbuka ${Formatters.formatRupiah(c.piutang)}", fontSize = 12.sp, color = ApexRed, fontWeight = FontWeight.SemiBold)
        }
    }
}

@Composable
private fun Angka(label: String, nilai: String, modifier: Modifier) {
    Column(modifier) {
        Text(label, fontSize = 11.sp, color = Color(0xFF6B7280))
        Text(nilai, fontSize = 14.sp, fontWeight = FontWeight.SemiBold)
    }
}
