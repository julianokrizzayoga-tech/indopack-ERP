package com.gudangku.admin.ui.screens.production

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.filled.Tune
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.navigation.NavController
import com.gudangku.admin.GudangKuApp
import com.gudangku.admin.data.local.entities.CompanyProfileEntity
import com.gudangku.admin.data.repository.ALASAN_REJECT_BAWAAN
import com.gudangku.admin.data.repository.ALASAN_TELAT_BAWAAN
import com.gudangku.admin.data.repository.IndopackRepository
import com.gudangku.admin.data.repository.daftarAlasan
import com.gudangku.admin.ui.theme.ApexRed
import com.gudangku.admin.utils.Formatters
import java.time.LocalDate
import java.time.format.DateTimeFormatter
import java.util.Locale

private val Hijau = Color(0xFF059669)
private val Kuning = Color(0xFFD97706)
private val Abu = Color(0xFF6B7280)
private val hariPendek = DateTimeFormatter.ofPattern("EEE", Locale("id", "ID"))
private val tglPanjang = DateTimeFormatter.ofPattern("EEEE, d MMM yyyy", Locale("id", "ID"))

fun jamTeks(jam: Double): String = if (jam % 1.0 == 0.0) jam.toLong().toString() else String.format(Locale("id", "ID"), "%.1f", jam)

fun tanggalTeks(t: LocalDate): String = t.format(DateTimeFormatter.ofPattern("d MMM", Locale("id", "ID")))

/** Pilih alasan dari daftar (bisa diatur owner) atau ketik sendiri lewat "Lainnya". */
@OptIn(ExperimentalLayoutApi::class)
@Composable
fun PilihAlasan(label: String, pilihan: List<String>, nilai: String, onChange: (String) -> Unit) {
    var lainnya by remember { mutableStateOf(nilai.isNotBlank() && nilai !in pilihan) }
    Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
        Text(label, fontWeight = FontWeight.Bold, fontSize = 12.sp)
        FlowRow(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
            pilihan.forEach { p ->
                FilterChip(selected = !lainnya && nilai == p, onClick = { lainnya = false; onChange(p) }, label = { Text(p, fontSize = 11.sp) })
            }
            FilterChip(selected = lainnya, onClick = { lainnya = true; onChange("") }, label = { Text("Lainnya", fontSize = 11.sp) })
        }
        if (lainnya) {
            OutlinedTextField(
                value = nilai, onValueChange = { onChange(it.take(80)) }, singleLine = true,
                label = { Text("Tulis alasannya", fontSize = 12.sp) }, modifier = Modifier.fillMaxWidth()
            )
        }
    }
}

/** Beban jam per hari kerja ala Odoo work center: antrean diisi maju, hari penuh = jamnya habis. */
@Composable
fun KartuKapasitasJam(
    jadwal: IndopackRepository.HasilJadwal?,
    cardBg: Color,
    subCardBg: Color,
    borderCol: Color,
    textPrimary: Color,
    textSecondary: Color,
    onTanggal: (LocalDate) -> Unit,
    onAtur: () -> Unit,
    onLaporan: () -> Unit
) {
    val hariIni = LocalDate.now()
    val telat = jadwal?.tugas?.filter { it.rencana.telat }.orEmpty()
    Card(
        colors = CardDefaults.cardColors(containerColor = cardBg),
        shape = RoundedCornerShape(12.dp),
        border = androidx.compose.foundation.BorderStroke(1.dp, if (telat.isNotEmpty()) ApexRed.copy(alpha = 0.6f) else borderCol),
        modifier = Modifier.fillMaxWidth()
    ) {
        Column(Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Column(Modifier.weight(1f)) {
                    Text("Kapasitas Produksi (jam)", fontSize = 12.sp, fontWeight = FontWeight.Bold, color = textPrimary)
                    val bebanHariIni = jadwal?.beban?.get(hariIni) ?: 0.0
                    val kapHariIni = jadwal?.kapasitas(hariIni) ?: 0.0
                    Text(
                        if (kapHariIni <= 0.0) "Hari ini libur" else "Hari ini ${jamTeks(bebanHariIni)} / ${jamTeks(kapHariIni)} jam • sisa ${jamTeks((kapHariIni - bebanHariIni).coerceAtLeast(0.0))} jam",
                        fontSize = 11.sp, color = textSecondary
                    )
                }
                TextButton(onClick = onLaporan, contentPadding = PaddingValues(horizontal = 8.dp)) { Text("Laporan", fontSize = 11.sp, color = ApexRed) }
                Surface(
                    shape = RoundedCornerShape(8.dp), color = subCardBg,
                    border = androidx.compose.foundation.BorderStroke(1.dp, borderCol),
                    modifier = Modifier.height(30.dp).clickable(onClick = onAtur)
                ) {
                    Row(Modifier.padding(horizontal = 8.dp), verticalAlignment = Alignment.CenterVertically) {
                        Icon(Icons.Default.Tune, contentDescription = null, tint = ApexRed, modifier = Modifier.size(12.dp))
                        Spacer(Modifier.width(4.dp))
                        Text("Atur", fontSize = 10.sp, fontWeight = FontWeight.Bold, color = ApexRed)
                    }
                }
            }
            Row(Modifier.horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                (0L until 14L).map { hariIni.plusDays(it) }.forEach { tgl ->
                    val kap = jadwal?.kapasitas(tgl) ?: 0.0
                    val beban = jadwal?.beban?.get(tgl) ?: 0.0
                    val warna = when {
                        kap <= 0.0 -> Abu
                        beban >= kap - 1e-6 -> ApexRed
                        beban >= kap * 0.8 -> Kuning
                        else -> Hijau
                    }
                    Column(
                        Modifier.width(52.dp).clip(RoundedCornerShape(10.dp)).background(subCardBg).clickable { onTanggal(tgl) }.padding(vertical = 6.dp),
                        horizontalAlignment = Alignment.CenterHorizontally
                    ) {
                        Text(tgl.format(hariPendek), fontSize = 10.sp, color = textSecondary)
                        Text("${tgl.dayOfMonth}", fontSize = 15.sp, fontWeight = FontWeight.Bold, color = if (tgl == hariIni) ApexRed else textPrimary)
                        Text(if (kap <= 0.0) "libur" else "${jamTeks(beban)}/${jamTeks(kap)}", fontSize = 10.sp, color = textSecondary)
                        Spacer(Modifier.height(4.dp))
                        Box(Modifier.width(36.dp).height(4.dp).clip(RoundedCornerShape(2.dp)).background(if (kap <= 0.0) Color.Transparent else warna))
                    }
                }
            }
            if (telat.isNotEmpty()) {
                Text(
                    "${telat.size} order diperkirakan lewat deadline: " + telat.take(3).joinToString(", ") { it.task.nomorTask } + if (telat.size > 3) ", ..." else "",
                    fontSize = 11.sp, color = ApexRed, fontWeight = FontWeight.SemiBold
                )
            }
            Text("Ketuk tanggal untuk lembur, buka Sabtu/Minggu, atau libur.", fontSize = 10.sp, color = textSecondary)
        }
    }
}

@Composable
fun AturJamTanggalDialog(tanggal: LocalDate, jamSekarang: Double, jamBawaan: Double, onSimpan: (Double?) -> Unit, onDismiss: () -> Unit) {
    var teks by remember { mutableStateOf(jamTeks(jamSekarang)) }
    val jam = teks.replace(',', '.').toDoubleOrNull()
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text("Jam kerja ${tanggal.format(tglPanjang)}", fontSize = 15.sp, fontWeight = FontWeight.Bold) },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                OutlinedTextField(
                    value = teks, onValueChange = { teks = it.filter { c -> c.isDigit() || c == ',' || c == '.' }.take(4) },
                    label = { Text("Jam kerja (0 = libur)") }, singleLine = true,
                    keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Decimal), modifier = Modifier.fillMaxWidth()
                )
                Text("Tanpa diatur: ${if (jamBawaan > 0) "${jamTeks(jamBawaan)} jam" else "libur"}.", fontSize = 11.sp, color = Abu)
                Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    AssistChip(onClick = { teks = "0" }, label = { Text("Libur", fontSize = 11.sp) })
                    AssistChip(onClick = { teks = "8" }, label = { Text("8 jam", fontSize = 11.sp) })
                    AssistChip(onClick = { teks = "13" }, label = { Text("Lembur 13", fontSize = 11.sp) })
                }
            }
        },
        confirmButton = {
            Button(onClick = { onSimpan(jam) }, enabled = jam != null && jam in 0.0..24.0, colors = ButtonDefaults.buttonColors(containerColor = ApexRed)) { Text("Simpan") }
        },
        dismissButton = { TextButton(onClick = { onSimpan(null) }) { Text("Kembali normal") } }
    )
}

@Composable
fun AturanProduksiDialog(
    profil: CompanyProfileEntity?,
    kecepatanNyata: List<IndopackRepository.KecepatanNyata>,
    onSimpan: (jamKerja: Double, screenBaru: Double, screenAda: Double, cup: Int, bowl: Int, alasanTelat: List<String>, alasanReject: List<String>) -> Unit,
    onDismiss: () -> Unit
) {
    val p = profil ?: CompanyProfileEntity()
    var jamKerja by remember { mutableStateOf(jamTeks(p.jamKerjaPerHari)) }
    var screenBaru by remember { mutableStateOf(jamTeks(p.jamScreenBaru)) }
    var screenAda by remember { mutableStateOf(jamTeks(p.jamScreenAda)) }
    var cup by remember { mutableStateOf(p.pcsPerJamCup.toString()) }
    var bowl by remember { mutableStateOf(p.pcsPerJamBowl.toString()) }
    var telat by remember { mutableStateOf(daftarAlasan(p.alasanTelat, ALASAN_TELAT_BAWAAN).joinToString("\n")) }
    var reject by remember { mutableStateOf(daftarAlasan(p.alasanReject, ALASAN_REJECT_BAWAAN).joinToString("\n")) }
    fun angka(s: String) = s.replace(',', '.').toDoubleOrNull()
    val valid = angka(jamKerja)?.let { it in 0.0..24.0 } == true && angka(screenBaru) != null && angka(screenAda) != null &&
        (cup.toIntOrNull() ?: 0) > 0 && (bowl.toIntOrNull() ?: 0) > 0

    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text("Atur Produksi", fontWeight = FontWeight.Bold) },
        text = {
            Column(Modifier.verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Text("Jam per order = screening + qty ÷ kecepatan. Senin–Jumat memakai jam kerja di bawah; Sabtu–Minggu libur kecuali dibuka di kalender.", fontSize = 11.sp, color = Abu)
                IsianAngka("Jam kerja per hari", jamKerja, { jamKerja = it }, Modifier.fillMaxWidth())
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    IsianAngka("Screening logo baru (jam)", screenBaru, { screenBaru = it }, Modifier.weight(1f))
                    IsianAngka("Screen sudah ada (jam)", screenAda, { screenAda = it }, Modifier.weight(1f))
                }
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    IsianAngka("Cup (pcs/jam)", cup, { cup = it.filter(Char::isDigit) }, Modifier.weight(1f))
                    IsianAngka("Bowl (pcs/jam)", bowl, { bowl = it.filter(Char::isDigit) }, Modifier.weight(1f))
                }
                kecepatanNyata.forEach { k ->
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Text(
                            "${if (k.bowl) "Bowl" else "Cup"} nyata: ${Formatters.formatNumber(k.pcsPerJam)} pcs/jam (dari ${k.sampel} task terakhir)",
                            fontSize = 11.sp, color = Hijau, modifier = Modifier.weight(1f)
                        )
                        TextButton(onClick = { if (k.bowl) bowl = k.pcsPerJam.toString() else cup = k.pcsPerJam.toString() }) { Text("Pakai", fontSize = 11.sp) }
                    }
                }
                if (kecepatanNyata.isEmpty()) Text("Kecepatan nyata muncul setelah minimal 3 task yang dimulai & diselesaikan di hari yang sama.", fontSize = 10.sp, color = Abu)
                OutlinedTextField(value = telat, onValueChange = { telat = it }, label = { Text("Alasan telat (satu per baris)", fontSize = 11.sp) }, minLines = 3, modifier = Modifier.fillMaxWidth())
                OutlinedTextField(value = reject, onValueChange = { reject = it }, label = { Text("Alasan reject (satu per baris)", fontSize = 11.sp) }, minLines = 3, modifier = Modifier.fillMaxWidth())
            }
        },
        confirmButton = {
            Button(
                onClick = { onSimpan(angka(jamKerja)!!, angka(screenBaru)!!, angka(screenAda)!!, cup.toInt(), bowl.toInt(), telat.lines(), reject.lines()) },
                enabled = valid, colors = ButtonDefaults.buttonColors(containerColor = ApexRed)
            ) { Text("Simpan") }
        },
        dismissButton = { TextButton(onClick = onDismiss) { Text("Batal") } }
    )
}

@Composable
private fun IsianAngka(label: String, nilai: String, onUbah: (String) -> Unit, modifier: Modifier) = OutlinedTextField(
    value = nilai, onValueChange = { onUbah(it.filter { c -> c.isDigit() || c == ',' || c == '.' }.take(6)) },
    label = { Text(label, fontSize = 11.sp) }, singleLine = true,
    keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Decimal), modifier = modifier
)

/** Laporan produksi bulanan: rencana vs nyata, alasan telat terbanyak, reject per alasan. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun LaporanProduksiScreen(navController: NavController) {
    val repository = (LocalContext.current.applicationContext as GudangKuApp).repository
    var bulanLalu by remember { mutableStateOf(false) }
    var data by remember { mutableStateOf<IndopackRepository.LaporanProduksi?>(null) }
    LaunchedEffect(bulanLalu) {
        data = null
        val awal = LocalDate.now().withDayOfMonth(1).let { if (bulanLalu) it.minusMonths(1) else it }
        data = repository.laporanProduksi(awal, awal.plusMonths(1).minusDays(1))
    }
    val latar = Color(0xFFF7F5F0)
    Scaffold(
        containerColor = latar,
        topBar = {
            TopAppBar(
                title = { Text("Laporan Produksi", fontWeight = FontWeight.Bold) },
                navigationIcon = { IconButton(onClick = { navController.popBackStack() }) { Icon(Icons.AutoMirrored.Filled.ArrowBack, contentDescription = "Kembali") } },
                colors = TopAppBarDefaults.topAppBarColors(containerColor = latar)
            )
        }
    ) { padding ->
        LazyColumn(Modifier.padding(padding), contentPadding = PaddingValues(16.dp, 8.dp, 16.dp, 32.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
            item {
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    FilterChip(selected = !bulanLalu, onClick = { bulanLalu = false }, label = { Text("Bulan ini") })
                    FilterChip(selected = bulanLalu, onClick = { bulanLalu = true }, label = { Text("Bulan lalu") })
                }
            }
            val d = data
            if (d == null) {
                item { Box(Modifier.fillMaxWidth().padding(24.dp), contentAlignment = Alignment.Center) { CircularProgressIndicator(color = ApexRed) } }
            } else {
                item {
                    KartuLaporan {
                        val adaNyata = d.baris.filter { it.jamNyata != null }
                        Text("${d.baris.size} task selesai • ${d.baris.count { it.telat }} lewat deadline", fontWeight = FontWeight.Bold)
                        Text("Reject total ${Formatters.formatNumber(d.reject.values.sum())} pcs", fontSize = 13.sp)
                        if (adaNyata.isNotEmpty()) {
                            Text(
                                "Rencana ${jamTeks(adaNyata.sumOf { it.jamRencana })} jam vs nyata ${jamTeks(adaNyata.sumOf { it.jamNyata!! })} jam (${adaNyata.size} task yang selesai di hari yang sama)",
                                fontSize = 12.sp, color = Abu
                            )
                        }
                    }
                }
                if (d.alasanTelat.isNotEmpty()) item {
                    KartuLaporan {
                        Text("Alasan telat", fontWeight = FontWeight.Bold)
                        d.alasanTelat.entries.sortedByDescending { it.value }.forEach { (a, n) -> Text("$a: $n task", fontSize = 13.sp) }
                    }
                }
                if (d.reject.isNotEmpty()) item {
                    KartuLaporan {
                        Text("Reject per alasan", fontWeight = FontWeight.Bold)
                        d.reject.entries.sortedByDescending { it.value }.forEach { (a, n) -> Text("$a: ${Formatters.formatNumber(n)} pcs", fontSize = 13.sp) }
                        Text("\"Cup cacat dari pabrik\" bisa diklaim ke supplier.", fontSize = 11.sp, color = Abu)
                    }
                }
                if (d.baris.isEmpty()) item { Text("Belum ada task selesai di periode ini.", color = Abu) }
                items(d.baris.reversed(), key = { it.task.id }) { b ->
                    KartuLaporan {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Text(b.task.nomorTask, fontFamily = FontFamily.Monospace, color = ApexRed, fontWeight = FontWeight.Bold, fontSize = 12.sp, modifier = Modifier.weight(1f))
                            if (b.telat) Text("TELAT", color = ApexRed, fontWeight = FontWeight.Bold, fontSize = 11.sp)
                        }
                        Text("${b.task.namaBarang} • ${Formatters.formatNumber(b.task.qtyTarget)} pcs", fontSize = 13.sp)
                        Text(
                            "Rencana ${jamTeks(b.jamRencana)} jam" + (b.jamNyata?.let { " • nyata ${jamTeks(it)} jam" } ?: "") + (b.task.operator?.let { " • $it" } ?: ""),
                            fontSize = 12.sp, color = Abu
                        )
                        b.task.alasanTelat?.let { Text("Telat: $it", fontSize = 12.sp, color = ApexRed) }
                        if (b.task.qtyReject > 0) Text("Reject ${b.task.qtyReject} pcs" + (b.task.alasanReject?.let { " ($it)" } ?: ""), fontSize = 12.sp)
                    }
                }
            }
        }
    }
}

@Composable
private fun KartuLaporan(isi: @Composable ColumnScope.() -> Unit) {
    Card(
        shape = RoundedCornerShape(14.dp),
        colors = CardDefaults.cardColors(containerColor = Color.White),
        border = androidx.compose.foundation.BorderStroke(1.dp, Color(0xFFE5E7EB))
    ) { Column(Modifier.fillMaxWidth().padding(14.dp), verticalArrangement = Arrangement.spacedBy(4.dp), content = isi) }
}
