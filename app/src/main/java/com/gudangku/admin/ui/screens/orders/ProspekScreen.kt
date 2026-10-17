package com.gudangku.admin.ui.screens.orders

import android.content.Intent
import android.net.Uri
import android.widget.Toast
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.DeleteOutline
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
import com.gudangku.admin.data.local.entities.ProspekEntity
import com.gudangku.admin.data.repository.TAHAP_PROSPEK
import com.gudangku.admin.ui.navigation.Screen
import com.gudangku.admin.ui.theme.ApexRed
import com.gudangku.admin.utils.PenawaranHarga
import kotlinx.coroutines.launch

/** CRM sederhana (pipeline Odoo): calon customer dari WA/IG/referensi sampai jadi customer. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun ProspekScreen(navController: NavController) {
    val context = LocalContext.current
    val repository = (context.applicationContext as GudangKuApp).repository
    val scope = rememberCoroutineScope()
    val semua by repository.getProspekFlow().collectAsState(initial = emptyList())
    var filter by remember { mutableStateOf("Aktif") }
    var edit by remember { mutableStateOf<ProspekEntity?>(null) }
    var tambah by remember { mutableStateOf(false) }
    val hariIni = remember { java.time.LocalDate.now().toString() }
    val tampil = when (filter) {
        "Aktif" -> semua.filter { it.tahap !in setOf("Deal", "Batal") }
        else -> semua.filter { it.tahap == filter }
    }

    Scaffold(
        containerColor = Color(0xFFF7F5F0),
        topBar = {
            TopAppBar(
                title = { Text("Prospek (CRM)", fontWeight = FontWeight.Bold) },
                navigationIcon = {
                    IconButton(onClick = { navController.popBackStack() }) { Icon(Icons.AutoMirrored.Filled.ArrowBack, contentDescription = "Kembali") }
                },
                colors = TopAppBarDefaults.topAppBarColors(containerColor = Color(0xFFF7F5F0))
            )
        },
        floatingActionButton = {
            FloatingActionButton(onClick = { tambah = true }, containerColor = ApexRed, contentColor = Color.White) {
                Icon(Icons.Default.Add, contentDescription = "Tambah prospek")
            }
        }
    ) { padding ->
        Column(modifier = Modifier.padding(padding)) {
            Row(modifier = Modifier.horizontalScroll(rememberScrollState()).padding(horizontal = 16.dp), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                (listOf("Aktif") + TAHAP_PROSPEK).forEach { t ->
                    val n = if (t == "Aktif") semua.count { it.tahap !in setOf("Deal", "Batal") } else semua.count { it.tahap == t }
                    FilterChip(selected = filter == t, onClick = { filter = t }, label = { Text("$t ($n)", fontSize = 12.sp) })
                }
            }
            LazyColumn(contentPadding = PaddingValues(16.dp, 8.dp, 16.dp, 96.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                if (tampil.isEmpty()) item { Text("Belum ada prospek di sini.", color = Color(0xFF6B7280)) }
                items(tampil, key = { it.id }) { p ->
                    Card(
                        shape = RoundedCornerShape(14.dp),
                        colors = CardDefaults.cardColors(containerColor = Color.White),
                        border = androidx.compose.foundation.BorderStroke(1.dp, Color(0xFFE5E7EB)),
                        modifier = Modifier.fillMaxWidth(),
                        onClick = { edit = p }
                    ) {
                        Column(modifier = Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                            Row(verticalAlignment = Alignment.CenterVertically) {
                                Column(modifier = Modifier.weight(1f)) {
                                    Text(p.nama, fontWeight = FontWeight.Bold, fontSize = 14.sp)
                                    Text(listOfNotNull(p.lokasi, p.sumber).joinToString(" · "), fontSize = 11.sp, color = Color(0xFF6B7280))
                                }
                                IconButton(onClick = { scope.launch { repository.hapusProspek(p) } }) {
                                    Icon(Icons.Default.DeleteOutline, contentDescription = "Hapus prospek", tint = Color(0xFF6B7280))
                                }
                            }
                            p.catatan?.takeIf { it.isNotBlank() }?.let { Text(it, fontSize = 12.sp) }
                            p.followUp?.let { tgl ->
                                val telat = tgl <= hariIni && p.tahap !in setOf("Deal", "Batal")
                                Text("Follow-up: $tgl", fontSize = 11.sp, fontWeight = FontWeight.SemiBold, color = if (telat) ApexRed else Color(0xFF6B7280))
                            }
                            Row(modifier = Modifier.horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                                TAHAP_PROSPEK.forEach { t ->
                                    FilterChip(
                                        selected = p.tahap == t,
                                        onClick = { scope.launch { repository.simpanProspek(p.copy(tahap = t)) } },
                                        label = { Text(t, fontSize = 11.sp) }
                                    )
                                }
                            }
                            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                                p.wa?.takeIf { it.isNotBlank() }?.let { wa ->
                                    OutlinedButton(onClick = {
                                        context.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse("https://wa.me/${PenawaranHarga.normalisasiNomor(wa)}")))
                                    }) { Text("Chat WA") }
                                }
                                val custId = p.customerId
                                if (custId == null) {
                                    OutlinedButton(onClick = {
                                        scope.launch {
                                            val id = repository.jadikanCustomer(p)
                                            Toast.makeText(context, "${p.nama} jadi customer", Toast.LENGTH_SHORT).show()
                                            navController.navigate(Screen.CustomerDetail.createRoute(id))
                                        }
                                    }) { Text("Jadikan Customer") }
                                } else {
                                    TextButton(onClick = { navController.navigate(Screen.CustomerDetail.createRoute(custId)) }) { Text("Lihat customer") }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    if (tambah || edit != null) {
        ProspekDialog(awal = edit, onDismiss = { tambah = false; edit = null }) { p ->
            scope.launch { repository.simpanProspek(p) }
            tambah = false
            edit = null
        }
    }
}

@Composable
private fun ProspekDialog(awal: ProspekEntity?, onDismiss: () -> Unit, onSimpan: (ProspekEntity) -> Unit) {
    var nama by remember { mutableStateOf(awal?.nama ?: "") }
    var wa by remember { mutableStateOf(awal?.wa ?: "") }
    var lokasi by remember { mutableStateOf(awal?.lokasi ?: "") }
    var sumber by remember { mutableStateOf(awal?.sumber ?: "WA") }
    var followUp by remember { mutableStateOf(awal?.followUp ?: java.time.LocalDate.now().plusDays(2).toString()) }
    var catatan by remember { mutableStateOf(awal?.catatan ?: "") }
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(if (awal == null) "Prospek baru" else "Ubah prospek") },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                OutlinedTextField(nama, { nama = it }, label = { Text("Nama kafe / orang") }, singleLine = true)
                OutlinedTextField(wa, { wa = it }, label = { Text("No. WA") }, singleLine = true)
                OutlinedTextField(lokasi, { lokasi = it }, label = { Text("Kota / lokasi") }, singleLine = true)
                Row(modifier = Modifier.horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    listOf("WA", "Instagram", "Referensi", "Datang langsung").forEach { s ->
                        FilterChip(selected = sumber == s, onClick = { sumber = s }, label = { Text(s, fontSize = 11.sp) })
                    }
                }
                OutlinedTextField(followUp, { followUp = it }, label = { Text("Follow-up (yyyy-MM-dd)") }, singleLine = true)
                OutlinedTextField(catatan, { catatan = it }, label = { Text("Catatan (kebutuhan, ukuran cup, dll)") })
            }
        },
        confirmButton = {
            TextButton(enabled = nama.isNotBlank(), onClick = {
                onSimpan(
                    (awal ?: ProspekEntity(id = "PRS-${System.currentTimeMillis()}", nama = nama.trim())).copy(
                        nama = nama.trim(),
                        wa = wa.trim().ifBlank { null },
                        lokasi = lokasi.trim().ifBlank { null },
                        sumber = sumber,
                        followUp = followUp.trim().takeIf { Regex("""\d{4}-\d{2}-\d{2}""").matches(it) },
                        catatan = catatan.trim().ifBlank { null },
                        updatedAt = System.currentTimeMillis()
                    )
                )
            }) { Text("Simpan") }
        },
        dismissButton = { TextButton(onClick = onDismiss) { Text("Batal") } }
    )
}
