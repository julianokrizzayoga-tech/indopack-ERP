package com.gudangku.admin.ui.screens.stock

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
import com.gudangku.admin.data.repository.SelisihPembelian
import com.gudangku.admin.data.repository.StokLambat
import com.gudangku.admin.ui.theme.ApexRed
import com.gudangku.admin.utils.Formatters

private val Latar = Color(0xFFF7F5F0)
private val Abu = Color(0xFF6B7280)

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun Kerangka(judul: String, navController: NavController, isi: @Composable (PaddingValues) -> Unit) {
    Scaffold(
        containerColor = Latar,
        topBar = {
            TopAppBar(
                title = { Text(judul, fontWeight = FontWeight.Bold) },
                navigationIcon = { IconButton(onClick = { navController.popBackStack() }) { Icon(Icons.AutoMirrored.Filled.ArrowBack, contentDescription = "Kembali") } },
                colors = TopAppBarDefaults.topAppBarColors(containerColor = Latar)
            )
        },
        content = isi
    )
}

@Composable
private fun Kartu(isi: @Composable ColumnScope.() -> Unit) {
    Card(
        shape = RoundedCornerShape(14.dp),
        colors = CardDefaults.cardColors(containerColor = Color.White),
        border = androidx.compose.foundation.BorderStroke(1.dp, Color(0xFFE5E7EB))
    ) { Column(Modifier.fillMaxWidth().padding(14.dp), verticalArrangement = Arrangement.spacedBy(4.dp), content = isi) }
}

/** Odoo 3-way matching: PO vs barang diterima vs faktur supplier (90 hari terakhir). */
@Composable
fun CocokPembelianScreen(navController: NavController) {
    val repository = (LocalContext.current.applicationContext as GudangKuApp).repository
    var data by remember { mutableStateOf<List<SelisihPembelian>?>(null) }
    LaunchedEffect(Unit) { data = repository.cocokPembelian() }
    Kerangka("Cocokkan Pembelian", navController) { padding ->
        LazyColumn(Modifier.padding(padding), contentPadding = PaddingValues(16.dp, 8.dp, 16.dp, 32.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
            item {
                Text("PO yang sudah diterima dalam 90 hari dibandingkan dengan barang yang benar-benar masuk (Barang Masuk yang menarik PO) dan faktur supplier. Cek ke supplier sebelum membayar.",
                    fontSize = 12.sp, color = Abu)
            }
            val semua = data
            when {
                semua == null -> item { Box(Modifier.fillMaxWidth().padding(24.dp), contentAlignment = Alignment.Center) { CircularProgressIndicator(color = ApexRed) } }
                semua.isEmpty() -> item { Text("Semua PO cocok dengan barang masuk dan faktur.", color = Color(0xFF059669), fontWeight = FontWeight.SemiBold) }
                else -> items(semua, key = { it.poId }) { s ->
                    Kartu {
                        Text(s.nomorPO, fontWeight = FontWeight.Bold, color = ApexRed)
                        Text(s.supplier, fontSize = 12.sp, color = Abu)
                        s.masalah.forEach { Text("• $it", fontSize = 13.sp) }
                    }
                }
            }
        }
    }
}

/** Stok lambat laku (Odoo: inventory aging): modal yang mengendap di barang yang lama tidak keluar. */
@Composable
fun StokLambatScreen(navController: NavController) {
    val repository = (LocalContext.current.applicationContext as GudangKuApp).repository
    var hari by remember { mutableStateOf(60) }
    var data by remember { mutableStateOf<List<StokLambat>?>(null) }
    LaunchedEffect(hari) { data = null; data = repository.stokLambatLaku(hari) }
    Kerangka("Stok Lambat Laku", navController) { padding ->
        LazyColumn(Modifier.padding(padding), contentPadding = PaddingValues(16.dp, 8.dp, 16.dp, 32.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
            item {
                Row(Modifier.horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    listOf(30, 60, 90, 180).forEach { h -> FilterChip(selected = hari == h, onClick = { hari = h }, label = { Text("Tidak keluar $h hari") }) }
                }
                val semua = data.orEmpty()
                if (semua.isNotEmpty()) Text("Modal mengendap ${Formatters.formatRupiah(semua.sumOf { it.nilai })} di ${semua.size} barang. Pertimbangkan promo, jual ke customer lama, atau stop restock.",
                    fontSize = 12.sp, color = Abu, modifier = Modifier.padding(top = 6.dp))
            }
            val semua = data
            when {
                semua == null -> item { Box(Modifier.fillMaxWidth().padding(24.dp), contentAlignment = Alignment.Center) { CircularProgressIndicator(color = ApexRed) } }
                semua.isEmpty() -> item { Text("Tidak ada barang yang diam selama $hari hari.", color = Color(0xFF059669), fontWeight = FontWeight.SemiBold) }
                else -> items(semua, key = { it.kodeBarang }) { s ->
                    Kartu {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Column(Modifier.weight(1f)) {
                                Text(s.namaBarang, fontWeight = FontWeight.Bold, fontSize = 14.sp)
                                Text("${s.kodeBarang} · stok ${Formatters.formatNumber(s.stok)}", fontSize = 12.sp, color = Abu)
                            }
                            Column(horizontalAlignment = Alignment.End) {
                                Text(Formatters.formatRupiah(s.nilai), fontWeight = FontWeight.Bold, fontSize = 14.sp)
                                Text(s.hariDiam?.let { "diam $it hari" } ?: "belum pernah keluar", fontSize = 12.sp, color = ApexRed)
                            }
                        }
                    }
                }
            }
        }
    }
}
