package com.gudangku.admin.ui.screens.masterlist

import android.widget.Toast
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.Close
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.navigation.NavController
import com.gudangku.admin.GudangKuApp
import com.gudangku.admin.data.local.entities.HppCustomerEntity
import com.gudangku.admin.data.local.entities.ProductEntity
import com.gudangku.admin.data.repository.RincianHpp
import com.gudangku.admin.data.repository.isBahan
import com.gudangku.admin.ui.theme.ApexRed
import com.gudangku.admin.utils.BomPillarHelper
import com.gudangku.admin.utils.Formatters
import kotlinx.coroutines.launch

private val Latar = Color(0xFFF7F5F0)
private val Garis = Color(0xFFE5E7EB)
private val Abu = Color(0xFF6B7280)
private const val STANDAR = ""

/**
 * HPP per customer (Odoo: cost produk dari stok + pricelist/biaya per customer). Modal cup & tutup selalu dari stok;
 * di sini hanya biaya yang beda per customer: sablon, fee marketing, ongkir kirim, diskon, biaya tambahan, harga jual.
 * "Standar" = resep untuk customer yang belum punya resep sendiri.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun HppCustomerScreen(navController: NavController, customerAwal: String? = null) {
    val context = LocalContext.current
    val repository = (context.applicationContext as GudangKuApp).repository
    val scope = rememberCoroutineScope()
    val customers by repository.getAllCustomersFlow().collectAsState(initial = emptyList())
    val produk by repository.getAllProductsFlow().collectAsState(initial = emptyList())
    val adaResep by repository.customerDenganHppFlow().collectAsState(initial = emptyList())
    var pilihan by remember { mutableStateOf(customerAwal ?: STANDAR) }
    val resepCustomer by remember(pilihan) { repository.hppCustomerFlow(pilihan) }.collectAsState(initial = emptyList())
    val resepStandar by repository.getAllBomsFlow().collectAsState(initial = emptyList())
    val kodeDiDaftar = if (pilihan == STANDAR) resepStandar.map { it.kodeBarang } else resepCustomer.map { it.kodeBarang }
    var rincian by remember { mutableStateOf<Map<String, RincianHpp>>(emptyMap()) }
    LaunchedEffect(pilihan, kodeDiDaftar, produk) {
        rincian = kodeDiDaftar.associateWith { repository.rincianHpp(pilihan.ifEmpty { null }, it) }
    }
    var pilihCustomer by remember { mutableStateOf(false) }
    var pilihBarang by remember { mutableStateOf(false) }
    var salinDari by remember { mutableStateOf(false) }
    var edit by remember { mutableStateOf<String?>(null) } // kodeBarang yang sedang diedit
    val namaPilihan = if (pilihan == STANDAR) "Standar (semua customer)" else customers.firstOrNull { it.id == pilihan }?.let { it.namaBisnis?.takeIf { n -> n.isNotBlank() } ?: it.namaCustomer } ?: pilihan
    val produkPerKode = produk.associateBy { it.kodeBarang }

    Scaffold(
        containerColor = Latar,
        topBar = {
            TopAppBar(
                title = { Text("HPP per Customer", fontWeight = FontWeight.Bold) },
                navigationIcon = { IconButton(onClick = { navController.popBackStack() }) { Icon(Icons.AutoMirrored.Filled.ArrowBack, contentDescription = "Kembali") } },
                colors = TopAppBarDefaults.topAppBarColors(containerColor = Latar)
            )
        },
        floatingActionButton = {
            ExtendedFloatingActionButton(onClick = { pilihBarang = true }, containerColor = ApexRed, contentColor = Color.White,
                icon = { Icon(Icons.Default.Add, contentDescription = null) }, text = { Text("Tambah barang") })
        }
    ) { padding ->
        LazyColumn(Modifier.padding(padding), contentPadding = PaddingValues(16.dp, 8.dp, 16.dp, 96.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
            item {
                OutlinedButton(onClick = { pilihCustomer = true }, modifier = Modifier.fillMaxWidth().heightIn(min = 48.dp)) {
                    Text("Customer: $namaPilihan", fontWeight = FontWeight.SemiBold, maxLines = 1)
                }
                Text(
                    if (pilihan == STANDAR) "Resep standar dipakai untuk customer yang belum punya resep sendiri. Modal cup selalu dari harga beli di stok."
                    else "Resep khusus customer ini. Harga jual di sini otomatis jadi harga saat membuat invoice untuk customer ini.",
                    fontSize = 12.sp, color = Abu, modifier = Modifier.padding(top = 6.dp)
                )
                if (pilihan != STANDAR) TextButton(onClick = { salinDari = true }) { Text("Salin resep dari customer lain", color = ApexRed) }
            }
            if (kodeDiDaftar.isEmpty()) item { Text("Belum ada resep. Tekan \"Tambah barang\".", color = Abu) }
            items(kodeDiDaftar, key = { it }) { kode ->
                val r = rincian[kode]
                Card(
                    modifier = Modifier.fillMaxWidth().clickable { edit = kode },
                    shape = RoundedCornerShape(14.dp),
                    colors = CardDefaults.cardColors(containerColor = Color.White),
                    border = androidx.compose.foundation.BorderStroke(1.dp, Garis)
                ) {
                    Row(Modifier.padding(14.dp), verticalAlignment = Alignment.CenterVertically) {
                        Column(Modifier.weight(1f)) {
                            Text(produkPerKode[kode]?.namaBarang ?: kode, fontWeight = FontWeight.Bold, fontSize = 14.sp)
                            Text("HPP ${r?.let { Formatters.formatRupiah(it.total) } ?: "-"}/pcs · modal cup ${r?.let { Formatters.formatRupiah(it.modalCup) } ?: "-"}", fontSize = 12.sp, color = Abu)
                        }
                        Column(horizontalAlignment = Alignment.End) {
                            r?.hargaJual?.let { Text(Formatters.formatRupiah(it), fontWeight = FontWeight.Bold, fontSize = 14.sp) }
                            r?.marginPersen?.let { m ->
                                Text("margin ${"%.1f".format(m)}%", fontSize = 12.sp, fontWeight = FontWeight.Bold,
                                    color = when { m < 10 -> ApexRed; m < 15 -> Color(0xFF92400E); else -> Color(0xFF059669) })
                            }
                            if (r != null && pilihan != STANDAR) Text(
                                (if (r.dibawahTarget) "di bawah target · " else "") + "saran ${Formatters.formatRupiah(r.hargaSaran)}",
                                fontSize = 11.sp, color = if (r.dibawahTarget) ApexRed else Abu
                            )
                        }
                    }
                }
            }
        }
    }

    if (pilihCustomer) DialogPilih(
        judul = "Pilih customer",
        pilihan = listOf(STANDAR to "Standar (semua customer)") + customers.sortedByDescending { it.id in adaResep }
            .map { it.id to ((it.namaBisnis?.takeIf { n -> n.isNotBlank() } ?: it.namaCustomer) + if (it.id in adaResep) "  · punya resep" else "") },
        onPilih = { pilihan = it; pilihCustomer = false },
        onTutup = { pilihCustomer = false }
    )
    if (salinDari) DialogPilih(
        judul = "Salin semua resep dari",
        pilihan = customers.filter { it.id in adaResep && it.id != pilihan }.map { it.id to (it.namaBisnis?.takeIf { n -> n.isNotBlank() } ?: it.namaCustomer) },
        onPilih = { dari ->
            salinDari = false
            scope.launch { Toast.makeText(context, "${repository.salinHppCustomer(dari, pilihan)} resep disalin", Toast.LENGTH_SHORT).show() }
        },
        onTutup = { salinDari = false }
    )
    if (pilihBarang) DialogPilih(
        judul = "Pilih barang",
        pilihan = produk.filter { !it.isArchived && !it.kategori.equals("TUTUP", ignoreCase = true) && !it.isBahan() && it.kodeBarang !in kodeDiDaftar }
            .map { it.kodeBarang to "${it.namaBarang} (${it.kodeBarang})" },
        onPilih = { pilihBarang = false; edit = it },
        onTutup = { pilihBarang = false }
    )
    var bawaan by remember(pilihan) { mutableStateOf<Pair<Double, Double?>?>(null) }
    LaunchedEffect(pilihan) { bawaan = repository.bawaanHpp(pilihan.takeIf { it != STANDAR }) }
    edit?.let { kode ->
        EditorHpp(
            kode = kode,
            bawaanSablon = bawaan?.first,
            bawaanOngkir = bawaan?.second,
            produk = produkPerKode[kode],
            tutupList = produk.filter { it.kategori.equals("TUTUP", ignoreCase = true) && !it.isArchived },
            bahanList = produk.filter { it.isBahan() && !it.isArchived },
            awalCustomer = resepCustomer.firstOrNull { it.kodeBarang == kode },
            awalStandar = resepStandar.firstOrNull { it.kodeBarang == kode },
            standar = pilihan == STANDAR,
            onSimpan = { tutup, sablon, fee, ongkir, diskon, catatan, hargaJual, targetMargin ->
                scope.launch {
                    if (pilihan == STANDAR) repository.simpanHppStandar(kode, tutup?.hargaBeli ?: 0.0, sablon, fee, ongkir, diskon, catatan)
                    else repository.simpanHppCustomer(HppCustomerEntity(id = "", customerId = pilihan, kodeBarang = kode, kodeTutup = tutup?.kodeBarang,
                        modalSablon = sablon, feeMarketing = fee, ongkirKirim = ongkir, diskon = diskon, hargaJual = hargaJual, targetMargin = targetMargin, catatan = catatan))
                    rincian = rincian + (kode to repository.rincianHpp(pilihan.ifEmpty { null }, kode))
                    edit = null
                }
            },
            onHapus = {
                scope.launch {
                    if (pilihan == STANDAR) repository.deleteProductBom(kode) else repository.hapusHppCustomer("$pilihan|$kode")
                    edit = null
                }
            },
            onTutup = { edit = null }
        )
    }
}

@Composable
private fun DialogPilih(judul: String, pilihan: List<Pair<String, String>>, onPilih: (String) -> Unit, onTutup: () -> Unit) {
    var cari by remember { mutableStateOf("") }
    AlertDialog(
        onDismissRequest = onTutup,
        title = { Text(judul) },
        text = {
            Column {
                OutlinedTextField(value = cari, onValueChange = { cari = it }, label = { Text("Cari") }, singleLine = true, modifier = Modifier.fillMaxWidth())
                Spacer(Modifier.height(8.dp))
                val tampil = pilihan.filter { it.second.contains(cari, ignoreCase = true) }
                if (tampil.isEmpty()) Text("Tidak ada pilihan.", color = Abu)
                Column(Modifier.heightIn(max = 360.dp).verticalScroll(rememberScrollState())) {
                    tampil.forEach { (id, nama) -> TextButton(onClick = { onPilih(id) }, modifier = Modifier.fillMaxWidth()) { Text(nama, modifier = Modifier.fillMaxWidth()) } }
                }
            }
        },
        confirmButton = { TextButton(onClick = onTutup) { Text("Tutup") } }
    )
}

@Composable
private fun EditorHpp(
    kode: String,
    bawaanSablon: Double?,
    bawaanOngkir: Double?,
    produk: ProductEntity?,
    tutupList: List<ProductEntity>,
    bahanList: List<ProductEntity>,
    awalCustomer: HppCustomerEntity?,
    awalStandar: com.gudangku.admin.data.local.entities.ProductBomEntity?,
    standar: Boolean,
    onSimpan: (tutup: ProductEntity?, sablon: Double, fee: Double, ongkir: Double, diskon: Double, catatan: String?, hargaJual: Double, targetMargin: Double) -> Unit,
    onHapus: () -> Unit,
    onTutup: () -> Unit
) {
    fun teks(v: Double?) = v?.takeIf { it > 0.0 }?.toLong()?.let { Formatters.formatInputRibuan(it.toString()) } ?: ""
    val catatanAwal = remember { BomPillarHelper.parseCustomPillars(awalCustomer?.catatan ?: awalStandar?.catatan) }
    var tutup by remember {
        mutableStateOf(awalCustomer?.kodeTutup?.let { k -> tutupList.firstOrNull { it.kodeBarang == k } }
            ?: awalStandar?.modalTutup?.takeIf { it > 0.0 }?.let { m -> tutupList.firstOrNull { Math.abs(it.hargaBeli - m) < 0.5 } })
    }
    var sablon by remember { mutableStateOf(teks(awalCustomer?.modalSablon?.takeIf { it > 0.0 } ?: awalStandar?.modalSablon?.takeIf { it > 0.0 } ?: bawaanSablon)) }
    var fee by remember { mutableStateOf(teks(awalCustomer?.feeMarketing ?: awalStandar?.feeMarketing)) }
    var ongkir by remember { mutableStateOf(teks(awalCustomer?.ongkirKirim?.takeIf { it > 0.0 } ?: awalStandar?.ongkirEst?.takeIf { it > 0.0 } ?: bawaanOngkir)) }
    var diskon by remember { mutableStateOf(teks(awalCustomer?.diskon ?: awalStandar?.diskon)) }
    var hargaJual by remember { mutableStateOf(teks(awalCustomer?.hargaJual ?: produk?.hargaJual)) }
    var target by remember {
        mutableStateOf((awalCustomer?.targetMargin?.takeIf { it > 0.0 } ?: com.gudangku.admin.data.repository.TARGET_MARGIN_BAWAAN).toString().removeSuffix(".0").replace('.', ','))
    }
    var catatan by remember { mutableStateOf(catatanAwal.first) }
    val tambahan = remember { mutableStateListOf<Pair<String, String>>().apply { addAll(catatanAwal.second.map { it.name to teks(it.amount) }) } }
    var pilihTutup by remember { mutableStateOf(false) }
    // Bahan produksi per pcs (Odoo BoM): kode bahan -> jumlah per pcs dalam satuan stok bahan
    val bahan = remember {
        mutableStateListOf<Pair<String, String>>().apply {
            addAll(BomPillarHelper.parseBahan(awalCustomer?.catatan ?: awalStandar?.catatan).map { it.kode to it.perPcs.toString().removeSuffix(".0").replace('.', ',') })
        }
    }
    var pilihBahan by remember { mutableStateOf(false) }
    fun angkaDesimal(t: String) = t.replace(',', '.').toDoubleOrNull() ?: 0.0
    val nBahan = bahan.sumOf { (k, q) -> angkaDesimal(q) * (bahanList.firstOrNull { it.kodeBarang == k }?.hargaBeli ?: 0.0) }

    val cup = produk?.hargaBeli ?: 0.0
    val nTambahan = tambahan.sumOf { Formatters.parseInputRibuan(it.second) }
    val total = cup + (tutup?.hargaBeli ?: 0.0) + Formatters.parseInputRibuan(sablon) + Formatters.parseInputRibuan(fee) +
        Formatters.parseInputRibuan(ongkir) + nTambahan + nBahan - Formatters.parseInputRibuan(diskon)
    val jual = Formatters.parseInputRibuan(hargaJual)
    val margin = if (jual > 0.0) (jual - total) / jual * 100 else null
    val targetPersen = (target.replace(',', '.').toDoubleOrNull() ?: 0.0).coerceIn(0.0, 90.0)
    // Odoo pricelist: harga = HPP / (1 - target margin), dibulatkan ke atas per Rp 5
    val hargaSaran = if (targetPersen > 0.0) Math.ceil(total / (1 - targetPersen / 100.0) / 5.0) * 5.0 else 0.0

    @Composable
    fun Uang(label: String, nilai: String, ubah: (String) -> Unit) = OutlinedTextField(
        value = nilai, onValueChange = { ubah(Formatters.formatInputRibuan(it.filter(Char::isDigit))) }, label = { Text(label) },
        singleLine = true, keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number), prefix = { Text("Rp ") },
        modifier = Modifier.fillMaxWidth()
    )

    AlertDialog(
        onDismissRequest = onTutup,
        title = { Text(produk?.namaBarang ?: kode, fontWeight = FontWeight.Bold) },
        text = {
            Column(Modifier.verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Surface(shape = RoundedCornerShape(10.dp), color = Color(0xFFF3F4F6)) {
                    Column(Modifier.fillMaxWidth().padding(10.dp)) {
                        Text("Modal cup (dari stok): ${Formatters.formatRupiah(cup)}/pcs", fontWeight = FontWeight.SemiBold, fontSize = 13.sp)
                        Text("Ubah lewat harga beli barang di Stok, bukan di sini.", fontSize = 11.sp, color = Abu)
                    }
                }
                OutlinedButton(onClick = { pilihTutup = true }, modifier = Modifier.fillMaxWidth()) {
                    Text(tutup?.let { "Tutup: ${it.namaBarang} (${Formatters.formatRupiah(it.hargaBeli)})" } ?: "Tanpa tutup (ketuk untuk pilih)", maxLines = 1)
                }
                Uang("Sablon (Rp/pcs)", sablon) { sablon = it }
                Uang("Fee marketing (Rp/pcs)", fee) { fee = it }
                Uang("Ongkir kirim ke customer (Rp/pcs)", ongkir) { ongkir = it }
                Uang("Diskon / potongan (Rp/pcs)", diskon) { diskon = it }
                Text("Bahan produksi per pcs (cat, lis)", fontWeight = FontWeight.SemiBold, fontSize = 13.sp)
                Text("Dipotong otomatis dari stok saat produksi selesai. Isi dalam satuan stok bahan, misal 0,25 gram.", fontSize = 11.sp, color = Abu)
                bahan.forEachIndexed { i, (kodeB, qtyB) ->
                    val p = bahanList.firstOrNull { it.kodeBarang == kodeB }
                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                        Column(Modifier.weight(1.3f)) {
                            Text(p?.namaBarang ?: kodeB, fontSize = 13.sp, fontWeight = FontWeight.SemiBold)
                            Text("${Formatters.formatRupiah(angkaDesimal(qtyB) * (p?.hargaBeli ?: 0.0))}/pcs", fontSize = 11.sp, color = Abu)
                        }
                        OutlinedTextField(value = qtyB, onValueChange = { bahan[i] = kodeB to it.filter { c -> c.isDigit() || c == ',' || c == '.' } },
                            label = { Text("${p?.unit ?: ""}/pcs") }, singleLine = true,
                            keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Decimal), modifier = Modifier.weight(1f))
                        IconButton(onClick = { bahan.removeAt(i) }) { Icon(Icons.Default.Close, contentDescription = "Hapus bahan ${p?.namaBarang ?: kodeB}") }
                    }
                }
                TextButton(onClick = { pilihBahan = true }, enabled = bahanList.isNotEmpty()) {
                    Text(if (bahanList.isEmpty()) "Belum ada barang kategori Bahan Produksi di stok" else "+ Bahan produksi", color = ApexRed)
                }
                Text("Biaya tambahan", fontWeight = FontWeight.SemiBold, fontSize = 13.sp)
                tambahan.forEachIndexed { i, (nama, nilai) ->
                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                        OutlinedTextField(value = nama, onValueChange = { tambahan[i] = it to nilai }, label = { Text("Nama") }, singleLine = true, modifier = Modifier.weight(1.3f))
                        OutlinedTextField(value = nilai, onValueChange = { tambahan[i] = nama to Formatters.formatInputRibuan(it.filter(Char::isDigit)) }, label = { Text("Rp/pcs") },
                            singleLine = true, keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number), modifier = Modifier.weight(1f))
                        IconButton(onClick = { tambahan.removeAt(i) }) { Icon(Icons.Default.Close, contentDescription = "Hapus biaya $nama") }
                    }
                }
                TextButton(onClick = { tambahan.add("" to "") }) { Text("+ Biaya tambahan (dus, sedotan, packing…)", color = ApexRed) }
                if (!standar) {
                    OutlinedTextField(
                        value = target, onValueChange = { target = it.filter { c -> c.isDigit() || c == ',' || c == '.' } },
                        label = { Text("Target margin (%)") }, singleLine = true,
                        keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Decimal), modifier = Modifier.fillMaxWidth()
                    )
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Text("Harga saran ${Formatters.formatRupiah(hargaSaran)}/pcs", fontSize = 13.sp, fontWeight = FontWeight.SemiBold, modifier = Modifier.weight(1f))
                        TextButton(onClick = { hargaJual = Formatters.formatInputRibuan(hargaSaran.toLong().toString()) }) { Text("Pakai harga saran", color = ApexRed) }
                    }
                    Uang("Harga jual ke customer ini (Rp/pcs)", hargaJual) { hargaJual = it }
                }
                OutlinedTextField(value = catatan, onValueChange = { catatan = it }, label = { Text("Catatan / spesifikasi") }, modifier = Modifier.fillMaxWidth())
                Surface(shape = RoundedCornerShape(10.dp), color = Color(0xFF111827)) {
                    Row(Modifier.fillMaxWidth().padding(12.dp), verticalAlignment = Alignment.CenterVertically) {
                        Text("HPP ${Formatters.formatRupiah(total)}/pcs", color = Color.White, fontWeight = FontWeight.Bold, modifier = Modifier.weight(1f))
                        margin?.let { Text("margin ${"%.1f".format(it)}%", color = if (it < 10) Color(0xFFFCA5A5) else Color(0xFF6EE7B7), fontWeight = FontWeight.Bold) }
                    }
                }
                if (awalCustomer != null || (standar && awalStandar != null)) TextButton(onClick = onHapus) { Text("Hapus resep ini", color = ApexRed) }
            }
        },
        confirmButton = {
            Button(onClick = {
                val pilar = tambahan.filter { it.first.isNotBlank() }.map { BomPillarHelper.CustomPillar(it.first.trim(), Formatters.parseInputRibuan(it.second)) }
                onSimpan(tutup, Formatters.parseInputRibuan(sablon), Formatters.parseInputRibuan(fee), Formatters.parseInputRibuan(ongkir),
                    Formatters.parseInputRibuan(diskon),
                    BomPillarHelper.encodeBahan(BomPillarHelper.encodeCustomPillars(catatan, pilar),
                        bahan.map { (k, q) -> BomPillarHelper.BahanResep(k, angkaDesimal(q)) }).ifBlank { null }, jual,
                    if (targetPersen == com.gudangku.admin.data.repository.TARGET_MARGIN_BAWAAN) 0.0 else targetPersen)
            }, colors = ButtonDefaults.buttonColors(containerColor = ApexRed)) { Text("Simpan") }
        },
        dismissButton = { TextButton(onClick = onTutup) { Text("Batal") } }
    )

    if (pilihBahan) DialogPilih(
        judul = "Pilih bahan produksi",
        pilihan = bahanList.filter { b -> bahan.none { it.first == b.kodeBarang } }.map { it.kodeBarang to "${it.namaBarang} · ${Formatters.formatRupiah(it.hargaBeli)}/${it.unit}" },
        onPilih = { k -> bahan.add(k to ""); pilihBahan = false },
        onTutup = { pilihBahan = false }
    )
    if (pilihTutup) DialogPilih(
        judul = "Pilih tutup",
        pilihan = listOf("" to "Tanpa tutup") + tutupList.map { it.kodeBarang to "${it.namaBarang} · ${Formatters.formatRupiah(it.hargaBeli)}" },
        onPilih = { k -> tutup = tutupList.firstOrNull { it.kodeBarang == k }; pilihTutup = false },
        onTutup = { pilihTutup = false }
    )
}
