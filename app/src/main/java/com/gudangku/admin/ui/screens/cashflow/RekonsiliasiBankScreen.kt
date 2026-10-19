package com.gudangku.admin.ui.screens.cashflow

import android.net.Uri
import android.provider.OpenableColumns
import android.widget.Toast
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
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
import com.gudangku.admin.data.repository.PREFIX_MUTASI_KELUAR
import com.gudangku.admin.data.repository.PREFIX_MUTASI_MASUK
import com.gudangku.admin.ui.theme.ApexRed
import com.gudangku.admin.utils.Formatters
import com.gudangku.admin.utils.ImporMutasiBank
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

/** Rekonsiliasi bank (Odoo: bank statement): impor mutasi rekening, cocokkan otomatis dengan transaksi kas. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun RekonsiliasiBankScreen(navController: NavController) {
    val context = LocalContext.current
    val repository = (context.applicationContext as GudangKuApp).repository
    val scope = rememberCoroutineScope()
    val mutasi by repository.getAllBankMutationsFlow().collectAsState(initial = emptyList())
    val transaksi by repository.getAllCashflowTransactionsFlow().collectAsState(initial = emptyList())
    val transaksiPerId = remember(transaksi) { transaksi.associateBy { it.id } }
    var filter by remember { mutableStateOf("Belum cocok") }
    var sibuk by remember { mutableStateOf(false) }

    val pilihFile = rememberLauncherForActivityResult(ActivityResultContracts.OpenDocument()) { uri: Uri? ->
        if (uri == null) return@rememberLauncherForActivityResult
        var nama = "mutasi.csv"
        context.contentResolver.query(uri, null, null, null, null)?.use { c ->
            val i = c.getColumnIndex(OpenableColumns.DISPLAY_NAME)
            if (c.moveToFirst() && i != -1) nama = c.getString(i)
        }
        sibuk = true
        scope.launch {
            val pesan = runCatching {
                val baris = withContext(Dispatchers.IO) {
                    context.contentResolver.openInputStream(uri)!!.use { ImporMutasiBank.bacaFile(it, nama) }
                        .let { ImporMutasiBank.bacaBaris(it, java.time.LocalDate.now().year) }
                }
                if (baris.isEmpty()) "Format file tidak dikenali. Pakai file mutasi CSV/Excel dari internet banking yang punya kolom tanggal, keterangan, dan nominal."
                else "${repository.imporMutasiBank(baris)} mutasi baru diimpor (${baris.size} baris di file)"
            }.getOrElse { "Gagal membaca file: ${it.message}" }
            sibuk = false
            Toast.makeText(context, pesan, Toast.LENGTH_LONG).show()
        }
    }

    val belum = mutasi.filter { !it.isMatched }
    val tampil = when (filter) {
        "Belum cocok" -> belum
        "Cocok" -> mutasi.filter { it.isMatched }
        else -> mutasi
    }

    Scaffold(
        containerColor = Color(0xFFF7F5F0),
        topBar = {
            TopAppBar(
                title = { Text("Rekonsiliasi Bank", fontWeight = FontWeight.Bold) },
                navigationIcon = {
                    IconButton(onClick = { navController.popBackStack() }) { Icon(Icons.AutoMirrored.Filled.ArrowBack, contentDescription = "Kembali") }
                },
                colors = TopAppBarDefaults.topAppBarColors(containerColor = Color(0xFFF7F5F0))
            )
        }
    ) { padding ->
        LazyColumn(
            modifier = Modifier.padding(padding),
            contentPadding = PaddingValues(16.dp, 8.dp, 16.dp, 32.dp),
            verticalArrangement = Arrangement.spacedBy(10.dp)
        ) {
            item {
                Button(
                    onClick = { pilihFile.launch(arrayOf("text/csv", "text/comma-separated-values", "text/plain", "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet", "application/vnd.ms-excel", "*/*")) },
                    enabled = !sibuk,
                    modifier = Modifier.fillMaxWidth().heightIn(min = 48.dp),
                    colors = ButtonDefaults.buttonColors(containerColor = ApexRed)
                ) { Text(if (sibuk) "Mengimpor..." else "Impor mutasi rekening (CSV / Excel)") }
                Text(
                    "Unduh mutasi dari internet banking (misalnya KlikBCA atau Livin'), lalu impor di sini. Mutasi yang nominal, arah, dan tanggal/keterangannya sama dengan transaksi kas otomatis ditandai cocok. Yang belum cocok berarti belum dicatat di aplikasi, atau salah nominal.",
                    fontSize = 12.sp, color = Color(0xFF6B7280), modifier = Modifier.padding(top = 8.dp)
                )
            }
            item {
                Row(Modifier.horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    listOf("Belum cocok" to belum.size, "Cocok" to (mutasi.size - belum.size), "Semua" to mutasi.size).forEach { (f, n) ->
                        FilterChip(selected = filter == f, onClick = { filter = f }, label = { Text("$f ($n)", fontSize = 12.sp) })
                    }
                }
            }
            if (tampil.isEmpty()) item {
                Text(if (mutasi.isEmpty()) "Belum ada mutasi. Impor file mutasi rekening dulu." else "Tidak ada mutasi di sini.", color = Color(0xFF6B7280))
            }
            items(tampil, key = { it.id }) { m ->
                val masuk = !m.keterangan.startsWith(PREFIX_MUTASI_KELUAR)
                val ket = m.keterangan.removePrefix(PREFIX_MUTASI_MASUK).removePrefix(PREFIX_MUTASI_KELUAR)
                val pasangan = m.matchedTransactionId?.let { transaksiPerId[it] }
                Card(
                    shape = RoundedCornerShape(14.dp),
                    colors = CardDefaults.cardColors(containerColor = Color.White),
                    border = androidx.compose.foundation.BorderStroke(1.dp, Color(0xFFE5E7EB))
                ) {
                    Column(Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Column(Modifier.weight(1f)) {
                                Text(ket.ifBlank { "(tanpa keterangan)" }, fontWeight = FontWeight.SemiBold, fontSize = 14.sp, maxLines = 2)
                                Text(m.tanggal, fontSize = 12.sp, color = Color(0xFF6B7280))
                            }
                            Text(
                                (if (masuk) "+" else "−") + Formatters.formatRupiah(m.nominal),
                                fontWeight = FontWeight.Bold, fontSize = 14.sp,
                                color = if (masuk) Color(0xFF059669) else ApexRed
                            )
                        }
                        Text(
                            if (pasangan != null) "Cocok: ${pasangan.kategori} · ${pasangan.keterangan}".take(90)
                            else "Belum ada di kas aplikasi: catat transaksinya, atau cek nominalnya",
                            fontSize = 12.sp,
                            color = if (pasangan != null) Color(0xFF059669) else Color(0xFF92400E)
                        )
                    }
                }
            }
        }
    }
}
