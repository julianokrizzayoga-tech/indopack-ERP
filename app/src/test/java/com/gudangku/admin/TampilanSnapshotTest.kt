package com.gudangku.admin

import android.app.Application
import android.graphics.Bitmap
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.*
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ReceiptLong
import androidx.compose.material.icons.filled.*
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.gudangku.admin.ui.components.*
import com.gudangku.admin.ui.theme.GudangKuAdminTheme
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import java.io.File

/**
 * Bukan tes perilaku: merender layar/komponen ke PNG (app/build/tampilan) supaya tampilan bisa dicek tanpa HP & login.
 */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(application = Application::class, sdk = [34], qualifiers = "w390dp-h844dp-xxhdpi")
class TampilanSnapshotTest {
    @get:Rule
    val rule = createAndroidComposeRule<androidx.activity.ComponentActivity>()

    private fun render(nama: String, isi: @Composable () -> Unit) {
        rule.setContent { GudangKuAdminTheme { isi() } }
        rule.waitForIdle()
        val dir = File("build/tampilan").apply { mkdirs() }
        // captureToImage butuh PixelCopy yang tidak ada di Robolectric: gambar view root langsung ke bitmap
        val view = rule.activity.window.decorView.rootView
        val bmp = Bitmap.createBitmap(view.width, view.height, Bitmap.Config.ARGB_8888)
        view.draw(android.graphics.Canvas(bmp))
        File(dir, "$nama.png").outputStream().use { bmp.compress(Bitmap.CompressFormat.PNG, 100, it) }
    }

    @Test
    @Config(qualifiers = "w390dp-h1700dp-xhdpi")
    fun beranda() = render("beranda") {
        val hari = java.time.LocalDate.now()
        val tugas = listOf(
            com.gudangku.admin.data.local.entities.ProductionTaskEntity(id = "T1", nomorTask = "PRD-1", kodeBarang = "CUP", namaBarang = "PP Inject 14oz", qtyTarget = 5000, deadlineTanggal = hari.toString(), status = "Proses", logoBaru = true),
            com.gudangku.admin.data.local.entities.ProductionTaskEntity(id = "T2", nomorTask = "PRD-2", kodeBarang = "CUP", namaBarang = "PET 12oz", qtyTarget = 2000, deadlineTanggal = hari.toString(), logoBaru = false)
        )
        val repo = com.gudangku.admin.data.repository.IndopackRepository(
            androidx.room.Room.inMemoryDatabaseBuilder(org.robolectric.RuntimeEnvironment.getApplication(), com.gudangku.admin.data.local.AppDatabase::class.java).allowMainThreadQueries().build()
        )
        com.gudangku.admin.ui.screens.dashboard.BerandaIsi(
            com.gudangku.admin.ui.screens.dashboard.BerandaData(
                tanggal = "Rabu, 21 Oktober 2026",
                metrics = com.gudangku.admin.data.repository.DashboardMetrics(
                    totalOmset = 218_321_906.0, omsetLunas = 180_000_000.0, omsetBelumLunas = 38_000_000.0, totalInvoices = 391, totalInvoicesLunas = 352,
                    totalInvoicesBelumLunas = 39, totalItemTerjual = 234850, totalCustomers = 83, topProducts = emptyList(), topCustomers = emptyList(),
                    totalUangMasukInvoice = 184_000_000.0, totalUangKeluar = 150_000_000.0, totalPiutang = 6_242_890.0, totalHutang = 3_535_000.0
                ),
                tindakan = listOf(
                    com.gudangku.admin.data.repository.Tindakan("Pesanan belum dikirim > 7 hari", "Cek surat jalan", 2, "invoices"),
                    com.gudangku.admin.data.repository.Tindakan("Hutang jatuh tempo", "Bayar supplier", 1, "hutang_piutang"),
                    com.gudangku.admin.data.repository.Tindakan("Stok di bawah minimal", "Buat PO", 3, "stock")
                ),
                pendingApprovals = 2,
                jadwal = repo.susunJadwal(tugas, null, hari),
                dikerjakan = tugas.take(1),
                stokMenipis = listOf(
                    com.gudangku.admin.data.local.entities.ProductEntity(kodeBarang = "A", namaBarang = "PP Inject 12oz Oval", stockQty = 900, reorderPoint = 2000),
                    com.gudangku.admin.data.local.entities.ProductEntity(kodeBarang = "B", namaBarang = "PET 12oz Datar", stockQty = 0, reorderPoint = 1000)
                )
            ),
            onNavigate = {}
        )
    }

    @Test
    fun kartuInvoice() = render("invoice") {
        fun inv(id: String, total: Double, status: String, approval: String = "Disetujui", deadline: String? = null) =
            com.gudangku.admin.data.local.entities.InvoiceEntity(
                id = id, nomorInvoice = "IN/IPL/10/26/00$id", tanggal = "2026-10-20", customerId = "C", subtotal = total, totalAkhir = total,
                statusPesanan = status, statusApproval = approval, deadlineTanggal = deadline
            )
        Column(Modifier.fillMaxSize().background(GK.ground).padding(16.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
            com.gudangku.admin.ui.screens.invoices.KartuInvoice(inv("12", 5_550_000.0, "Diproses", deadline = java.time.LocalDate.now().plusDays(2).toString()), "Kumintang Coffee", "Kumintang", false, false, 2_775_000.0, {}, null, {}, null)
            com.gudangku.admin.ui.screens.invoices.KartuInvoice(inv("11", 2_400_000.0, "Selesai"), "Kedai Teh Senja", null, true, false, 0.0, {}, {}, null, {})
            com.gudangku.admin.ui.screens.invoices.KartuInvoice(inv("10", 960_000.0, "Draft", approval = "Draft"), "Amaka Coffee", null, false, false, 960_000.0, {}, null, {}, null)
        }
    }

    @Test
    fun kitKomponen() = render("kit") {
        Column(Modifier.fillMaxSize().background(GK.ground)) {
            Column(Modifier.weight(1f).padding(16.dp), verticalArrangement = Arrangement.spacedBy(14.dp)) {
                Text("Komponen GudangKu v2", fontSize = 24.sp, fontWeight = FontWeight.ExtraBold)
                Panel(leaf = 48.dp) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Monogram("PJ")
                        Spacer(Modifier.width(12.dp))
                        Column(Modifier.weight(1f)) {
                            Text("CV Plastik Jaya", fontWeight = FontWeight.Bold, fontSize = 16.sp)
                            CodeTag("PO/IPL/2610/004", strong = true)
                        }
                        Pill("Di jalan", PillTone.Sky)
                    }
                    Spacer(Modifier.height(14.dp))
                    StageTrack(listOf("Dibuat", "Dikirim", "Diterima", "Faktur"), done = 2)
                    Spacer(Modifier.height(8.dp))
                    KV("Total", "Rp 2.950.000", strong = true)
                }
                Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                    Panel(Modifier.weight(1f), gradient = GK.redGradient, leaf = 40.dp) {
                        Text("Penjualan", color = Color.White)
                        Text("Rp 32,7 jt", color = Color.White, fontSize = 22.sp, fontWeight = FontWeight.ExtraBold)
                    }
                    Panel(Modifier.weight(1f)) { ArcRing(0.65f, size = 80.dp) { Text("6,5 j", fontWeight = FontWeight.ExtraBold) } }
                }
                ChipToggle(listOf(0 to "Semua", 1 to "Draft", 2 to "Dikirim"), 0, {})
                Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) { Pill("Lunas"); Pill("Telat", PillTone.Brand); Pill("Menunggu", PillTone.Amber) }
                Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                    Box(Modifier.weight(1f)) { Counter("Datang (dus)", 20, {}) }
                    Box(Modifier.weight(1f)) { Counter("Reject (dus)", 1, {}, danger = true) }
                }
                Row(horizontalArrangement = Arrangement.spacedBy(16.dp)) {
                    AccentStat("Piutang", "Rp 5,2 jt", note = "3 customer")
                    MiniMeter("6 / 10 jam", 0.6f, "Kapasitas hari ini", GK.success)
                }
            }
            NotchedNav(
                items = listOf(
                    GkNavItem("a", "Beranda", Icons.Default.Dashboard), GkNavItem("b", "Stok", Icons.Default.Inventory2),
                    GkNavItem("c", "Produksi", Icons.Default.PrecisionManufacturing), GkNavItem("d", "Invoices", Icons.AutoMirrored.Filled.ReceiptLong),
                    GkNavItem("e", "Cashflow", Icons.Default.Payments)
                ),
                current = "a", onTap = {}, onAdd = {}
            )
        }
    }
}
