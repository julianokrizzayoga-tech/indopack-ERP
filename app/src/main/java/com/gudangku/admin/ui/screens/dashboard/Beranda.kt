package com.gudangku.admin.ui.screens.dashboard

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowForward
import androidx.compose.material.icons.automirrored.filled.ReceiptLong
import androidx.compose.material.icons.filled.*
import androidx.compose.material3.*
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.gudangku.admin.data.local.entities.ProductEntity
import com.gudangku.admin.data.local.entities.ProductionTaskEntity
import com.gudangku.admin.data.repository.DashboardMetrics
import com.gudangku.admin.data.repository.IndopackRepository
import com.gudangku.admin.data.repository.Tindakan
import com.gudangku.admin.ui.components.*
import com.gudangku.admin.ui.navigation.Screen
import com.gudangku.admin.ui.screens.production.jamTeks
import com.gudangku.admin.utils.Formatters

/** Data Beranda GudangKu v2 (dipisah dari ViewModel supaya bisa dirender dengan data contoh). */
data class BerandaData(
    val tanggal: String,
    val metrics: DashboardMetrics?,
    val tindakan: List<Tindakan>,
    val pendingApprovals: Int,
    val jadwal: IndopackRepository.HasilJadwal?,
    val dikerjakan: List<ProductionTaskEntity>,
    val stokMenipis: List<ProductEntity>
)

fun rpRingkas(v: Double): String = when {
    kotlin.math.abs(v) >= 1_000_000_000 -> "Rp ${String.format(java.util.Locale("id", "ID"), "%.1f", v / 1_000_000_000)} M"
    kotlin.math.abs(v) >= 1_000_000 -> "Rp ${String.format(java.util.Locale("id", "ID"), "%.1f", v / 1_000_000)} jt"
    kotlin.math.abs(v) >= 1_000 -> "Rp ${Math.round(v / 1_000)} rb"
    else -> Formatters.formatRupiah(v)
}

private data class Menu(val label: String, val icon: ImageVector, val rute: String)

@Composable
fun BerandaIsi(d: BerandaData, onNavigate: (String) -> Unit) {
    val m = d.metrics
    val hariIni = java.time.LocalDate.now()
    SoftPage(
        title = "Beranda",
        subtitle = d.tanggal,
        actions = {
            IconButton(onClick = { onNavigate(Screen.PendingApprovals.route) }) {
                BadgedBox(badge = { if (d.pendingApprovals > 0) Badge(containerColor = GK.brand) { Text("${d.pendingApprovals}") } }) {
                    Icon(Icons.Default.NotificationsNone, contentDescription = "Persetujuan menunggu", tint = GK.ink)
                }
            }
            IconButton(onClick = { onNavigate(Screen.Settings.route) }) { Icon(Icons.Default.Settings, contentDescription = "Pengaturan", tint = GK.ink) }
        }
    ) {
        // ── Ringkasan keuangan ──
        item { Box(Modifier.entrance(0)) { TitleView("Ringkasan", "Laporan") { onNavigate(Screen.Reports.route) } } }
        item {
            Panel(Modifier.entrance(1), leaf = 68.dp, padding = PaddingValues(0.dp)) {
                val lunas = if ((m?.totalInvoices ?: 0) > 0) m!!.totalInvoicesLunas.toFloat() / m.totalInvoices else 0f
                Row(Modifier.padding(start = 16.dp, end = 16.dp, top = 18.dp, bottom = 8.dp), verticalAlignment = Alignment.CenterVertically) {
                    Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(14.dp)) {
                        AccentStat("Omset", rpRingkas(m?.totalOmset ?: 0.0), note = "${m?.totalInvoices ?: 0} invoice", icon = Icons.AutoMirrored.Filled.ReceiptLong)
                        AccentStat("Piutang", rpRingkas(m?.totalPiutang ?: 0.0), note = "${m?.totalInvoicesBelumLunas ?: 0} belum lunas", color = GK.amberMid, icon = Icons.Default.AccountBalanceWallet)
                    }
                    Spacer(Modifier.width(12.dp))
                    ArcRing(lunas) {
                        Column(horizontalAlignment = Alignment.CenterHorizontally) {
                            Text("${Math.round(lunas * 100)}%", fontSize = 22.sp, fontWeight = FontWeight.ExtraBold, color = GK.brand)
                            Text("lunas", fontSize = 11.sp, color = GK.muted, fontWeight = FontWeight.SemiBold)
                        }
                    }
                }
                SoftDivider(Modifier.padding(horizontal = 24.dp, vertical = 8.dp))
                val masuk = m?.totalUangMasukInvoice ?: 0.0
                val keluar = m?.totalUangKeluar ?: 0.0
                val hutang = m?.totalHutang ?: 0.0
                val maks = maxOf(masuk, keluar, hutang, 1.0)
                Row(Modifier.fillMaxWidth().padding(start = 24.dp, end = 24.dp, top = 4.dp, bottom = 18.dp), horizontalArrangement = Arrangement.SpaceBetween) {
                    MiniMeter(rpRingkas(masuk), (masuk / maks).toFloat(), "Kas masuk", GK.success)
                    MiniMeter(rpRingkas(keluar), (keluar / maks).toFloat(), "Kas keluar")
                    MiniMeter(rpRingkas(hutang), (hutang / maks).toFloat(), "Hutang", GK.amberMid)
                }
            }
        }

        // ── Perlu tindakan ──
        item { Box(Modifier.entrance(2)) { TitleView("Perlu tindakan", if (d.tindakan.isEmpty()) null else "${d.tindakan.size} tugas") } }
        item {
            if (d.tindakan.isEmpty()) {
                Panel(Modifier.entrance(3).fillMaxWidth()) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Icon(Icons.Default.TaskAlt, null, tint = GK.success)
                        Spacer(Modifier.width(10.dp))
                        Text("Semua beres untuk hari ini.", color = GK.muted, fontWeight = FontWeight.SemiBold)
                    }
                }
            } else {
                LazyRow(Modifier.entrance(3).fillMaxWidth().height(212.dp), contentPadding = PaddingValues(end = 8.dp)) {
                    itemsIndexed(d.tindakan) { i, t -> KartuTugas(t, i) { onNavigate(t.rute) } }
                }
            }
        }

        // ── Produksi (jam) ──
        item { Box(Modifier.entrance(4)) { TitleView("Produksi hari ini", "Jadwal") { onNavigate(Screen.Production.route) } } }
        item {
            val kap = d.jadwal?.kapasitas(hariIni) ?: 0.0
            val beban = d.jadwal?.beban?.get(hariIni) ?: 0.0
            val telat = d.jadwal?.tugas?.count { it.rencana.telat } ?: 0
            Panel(Modifier.entrance(5).fillMaxWidth(), leaf = 48.dp, onClick = { onNavigate(Screen.Production.route) }) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    ArcRing(if (kap > 0) (beban / kap).toFloat() else 0f, size = 92.dp, stroke = 9.dp, color = if (beban >= kap && kap > 0) GK.brand else GK.success, track = GK.successSoft) {
                        Column(horizontalAlignment = Alignment.CenterHorizontally) {
                            Text(if (kap <= 0) "Libur" else "${jamTeks(beban)} j", fontSize = 17.sp, fontWeight = FontWeight.ExtraBold, color = GK.ink)
                            if (kap > 0) Text("dari ${jamTeks(kap)} j", fontSize = 11.sp, color = GK.muted)
                        }
                    }
                    Spacer(Modifier.width(14.dp))
                    Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                        Text(
                            if (d.dikerjakan.isEmpty()) "Belum ada yang dikerjakan" else "${d.dikerjakan.size} sedang dikerjakan",
                            fontWeight = FontWeight.ExtraBold, fontSize = 15.sp, color = GK.ink
                        )
                        d.dikerjakan.take(2).forEach {
                            Text("${it.namaBarang} · ${Formatters.formatNumber(it.qtyTarget)} pcs", fontSize = 12.sp, color = GK.muted, maxLines = 1, overflow = TextOverflow.Ellipsis)
                        }
                        if (telat > 0) Pill("$telat order bakal telat", PillTone.Brand, Icons.Default.Warning) else Pill("Semua sesuai deadline", PillTone.Success)
                    }
                }
            }
        }

        // ── Stok menipis ──
        item { Box(Modifier.entrance(6)) { TitleView("Stok menipis", "Stok") { onNavigate(Screen.Stock.route) } } }
        item {
            Panel(Modifier.entrance(7).fillMaxWidth(), leaf = 48.dp) {
                if (d.stokMenipis.isEmpty()) {
                    Text("Stok semua barang di atas batas minimal.", color = GK.muted, fontWeight = FontWeight.SemiBold)
                } else {
                    d.stokMenipis.take(4).forEachIndexed { i, p ->
                        if (i > 0) Spacer(Modifier.height(12.dp))
                        BarisStok(p)
                    }
                    if (d.stokMenipis.size > 4) {
                        Spacer(Modifier.height(10.dp))
                        Text("+${d.stokMenipis.size - 4} barang lain", fontSize = 12.sp, color = GK.muted)
                    }
                }
            }
        }

        // ── Buat invoice ──
        item {
            Spacer(Modifier.height(16.dp))
            Panel(Modifier.entrance(8).fillMaxWidth(), gradient = GK.redGradient, leaf = 68.dp, padding = PaddingValues(18.dp), onClick = { onNavigate(Screen.CreateInvoice.createRoute()) }) {
                Text("Pesanan baru", color = GK.onBrand, fontSize = 14.sp, fontWeight = FontWeight.SemiBold)
                Spacer(Modifier.height(6.dp))
                Text("Buat invoice", color = Color.White, fontSize = 20.sp, fontWeight = FontWeight.ExtraBold)
                Spacer(Modifier.height(18.dp))
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Icon(Icons.Default.Storefront, null, tint = GK.onBrand, modifier = Modifier.size(18.dp))
                    Spacer(Modifier.width(6.dp))
                    Text("Harga, sablon & jadwal produksi terisi otomatis", color = GK.onBrand, fontSize = 13.sp, modifier = Modifier.weight(1f))
                    Box(Modifier.size(48.dp).shadow(6.dp, CircleShape).clip(CircleShape).background(Color.White), contentAlignment = Alignment.Center) {
                        Icon(Icons.AutoMirrored.Filled.ArrowForward, null, tint = GK.brand)
                    }
                }
            }
        }

        // ── Semua menu ──
        item { Box(Modifier.entrance(9)) { TitleView("Menu") } }
        item {
            val menu = listOf(
                Menu("Invoices", Icons.AutoMirrored.Filled.ReceiptLong, Screen.Invoices.route),
                Menu("Customer", Icons.Default.Groups, Screen.CustomerList.route),
                Menu("Surat Jalan", Icons.Default.LocalShipping, Screen.SuratJalan.route),
                Menu("Restock", Icons.Default.AddShoppingCart, Screen.Restock.route),
                Menu("Hutang Piutang", Icons.Default.AccountBalanceWallet, Screen.HutangPiutang.route),
                Menu("Cashflow", Icons.Default.Payments, Screen.Cashflow.route),
                Menu("HPP Customer", Icons.Default.Calculate, Screen.HppCustomer.createRoute(null)),
                Menu("Masterlist", Icons.Default.TableChart, Screen.MasterListBom.route),
                Menu("Laporan", Icons.Default.Assessment, Screen.Reports.route),
                Menu("Lap. Produksi", Icons.Default.QueryStats, Screen.LaporanProduksi.route),
                Menu("Aktivitas", Icons.Default.History, Screen.ActivityLog.route),
                Menu("Pengaturan", Icons.Default.Settings, Screen.Settings.route)
            )
            Column(Modifier.entrance(10), verticalArrangement = Arrangement.spacedBy(12.dp)) {
                menu.chunked(3).forEach { baris ->
                    Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                        baris.forEach { mn ->
                            Panel(Modifier.weight(1f), padding = PaddingValues(vertical = 14.dp, horizontal = 8.dp), onClick = { onNavigate(mn.rute) }) {
                                Box(Modifier.align(Alignment.CenterHorizontally).size(40.dp).clip(RoundedCornerShape(12.dp)).background(GK.brandSoft), contentAlignment = Alignment.Center) {
                                    Icon(mn.icon, null, tint = GK.brand, modifier = Modifier.size(20.dp))
                                }
                                Spacer(Modifier.height(8.dp))
                                Text(mn.label, fontSize = 12.sp, fontWeight = FontWeight.Bold, color = GK.ink, textAlign = TextAlign.Center, maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.fillMaxWidth())
                            }
                        }
                    }
                }
            }
        }
    }
}

/** Kartu tugas bergradien dengan ikon bulat menyembul (desain DartPad). */
@Composable
private fun KartuTugas(t: Tindakan, i: Int, onClick: () -> Unit) {
    val (brush, glow) = when (i % 3) {
        0 -> GK.redGradient to GK.brand
        1 -> GK.amberGradient to GK.amberMid
        else -> GK.greenGradient to GK.success
    }
    Box(Modifier.width(148.dp).fillMaxHeight()) {
        Panel(
            Modifier.padding(top = 30.dp, end = 14.dp, bottom = 14.dp).fillMaxSize(),
            gradient = brush, glow = glow, leaf = 54.dp, padding = PaddingValues(start = 14.dp, top = 44.dp, end = 12.dp, bottom = 14.dp), onClick = onClick
        ) {
            Text(t.judul, color = Color.White, fontSize = 15.sp, fontWeight = FontWeight.ExtraBold, maxLines = 2, overflow = TextOverflow.Ellipsis, lineHeight = 18.sp)
            Spacer(Modifier.height(4.dp))
            Text(t.keterangan, color = Color.White, fontSize = 12.sp, maxLines = 2, overflow = TextOverflow.Ellipsis, lineHeight = 15.sp)
            Spacer(Modifier.weight(1f))
            Text("${t.jumlah}", color = Color.White, fontSize = 20.sp, fontWeight = FontWeight.ExtraBold)
        }
        Box(Modifier.size(76.dp).clip(CircleShape).background(Color.White.copy(alpha = 0.2f)))
        Box(
            Modifier.padding(top = 6.dp, start = 10.dp).size(52.dp).shadow(6.dp, CircleShape).clip(CircleShape).background(Color.White),
            contentAlignment = Alignment.Center
        ) { Icon(ikonTugas(t.judul), null, tint = glow) }
    }
}

private fun ikonTugas(judul: String): ImageVector {
    val j = judul.lowercase()
    return when {
        "stok" in j || "opname" in j -> Icons.Default.Inventory2
        "produksi" in j || "kirim" in j -> Icons.Default.LocalShipping
        "bayar" in j || "piutang" in j || "tagih" in j || "lunas" in j -> Icons.Default.Payments
        "hutang" in j || "faktur" in j || "pembelian" in j -> Icons.Default.Receipt
        "harga" in j || "margin" in j -> Icons.Default.Sell
        "acc" in j || "setuju" in j -> Icons.Default.Verified
        else -> Icons.Default.Bolt
    }
}

@Composable
private fun BarisStok(p: ProductEntity) {
    val habis = p.stockQty <= 0
    val warna = if (habis) GK.brand else GK.amberMid
    Column {
        Row {
            Text(p.namaBarang, fontSize = 13.sp, fontWeight = FontWeight.Bold, color = GK.ink, maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.weight(1f))
            Text(if (habis) "Habis" else "${Formatters.formatNumber(p.stockQty)} / min ${Formatters.formatNumber(p.reorderPoint)}", fontSize = 12.sp, fontWeight = FontWeight.ExtraBold, color = if (habis) GK.brand else GK.amber)
        }
        Spacer(Modifier.height(6.dp))
        Box(Modifier.fillMaxWidth().height(4.dp).clip(RoundedCornerShape(4.dp)).background(warna.copy(alpha = 0.18f))) {
            Box(Modifier.fillMaxHeight().fillMaxWidth((p.stockQty.toFloat() / p.reorderPoint.coerceAtLeast(1)).coerceIn(0f, 1f)).background(warna))
        }
    }
}
