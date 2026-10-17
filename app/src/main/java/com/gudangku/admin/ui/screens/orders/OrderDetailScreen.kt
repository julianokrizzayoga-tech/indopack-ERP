package com.gudangku.admin.ui.screens.orders

import com.gudangku.admin.data.local.entities.alamatTujuan
import android.content.Intent
import android.net.Uri
import android.widget.Toast
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.PickVisualMediaRequest
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.verticalScroll
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.text.style.TextOverflow
import coil.compose.AsyncImage
import coil.compose.SubcomposeAsyncImage
import kotlinx.coroutines.launch
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import androidx.core.content.FileProvider
import androidx.lifecycle.viewmodel.compose.viewModel
import androidx.navigation.NavController
import com.gudangku.admin.ui.navigation.Screen
import com.gudangku.admin.ui.screens.invoices.InvoicesViewModel
import com.gudangku.admin.ui.theme.*
import com.gudangku.admin.utils.Formatters
import com.gudangku.admin.utils.PdfService
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.TimeZone

/*
 * =====================================================================
 * OrderDetailScreen — DISAMAKAN ke template light + ApexRed:
 *
 *  - Tema dipaksa TERANG. isDark lama dihitung ngaco dari channel merah
 *    background (background.red < 0.5f), beda logika dari SettingsScreen
 *    / CreateInvoiceScreen yang pakai ThemeManager. Sekarang dihapus,
 *    semua token warna langsung pakai versi light.
 *  - Card "Customer Info" dirapatkan — tidak ada apa pun (termasuk peta)
 *    di antara divider dan baris alamat/telepon.
 *  - PaymentRecordDialog yang tadinya hardcode CardDark/TextPrimary
 *    (makanya nongol gelap terus walau app-nya sudah light) diganti ke
 *    Color.White + textPrimary/textSecondary versi light + ApexRed.
 *  - Dialog "Ubah Tenggat Pengiriman": field ketik manual diganti dengan
 *    field yang membuka kalender (DatePicker) saat ditekan — tidak perlu
 *    ketik ulang tanggal dan tidak ada lagi teks placeholder pudar.
 *    Tombol "Batal" juga diganti dari OutlinedButton transparan (yang
 *    kontrasnya nyaris hilang di atas card putih) menjadi tombol solid
 *    abu-abu muda dengan teks gelap agar selalu terlihat jelas.
 * =====================================================================
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun OrderDetailScreen(
    invoiceId: String,
    navController: NavController,
    viewModel: InvoicesViewModel = viewModel()
) {
    val context = LocalContext.current
    val details by viewModel.currentInvoiceDetails.collectAsState()

    // Tema dipaksa terang — konsisten dengan SettingsScreen & CreateInvoiceScreen
    val bgPage = Color(0xFFF7F5F0)
    val cardBg = Color.White
    val subCardBg = SurfaceContainerLow
    val borderCol = BorderLight
    val textPrimary = Color(0xFF2C2C2A)
    val textSecondary = TextSecondaryLight
    val textTertiary = TextTertiaryLight

    var showPaymentDialog by remember { mutableStateOf(false) }
    var statusDropdownExpanded by remember { mutableStateOf(false) }
    var showEditDeadlineDialog by remember { mutableStateOf(false) }
    var showDeleteInvoiceDialog by remember { mutableStateOf(false) }
    var showCancelOrderDialog by remember { mutableStateOf(false) }
    var showMarkCompletedDialog by remember { mutableStateOf(false) }
    var showConfirmDraftDialog by remember { mutableStateOf(false) }
    var selectedProofUrl by remember { mutableStateOf<String?>(null) }

    LaunchedEffect(invoiceId) {
        viewModel.loadInvoiceDetails(invoiceId)
    }

    val errorMessage by viewModel.errorMessage.collectAsState()
    LaunchedEffect(errorMessage) {
        errorMessage?.let {
            Toast.makeText(context, it, Toast.LENGTH_LONG).show()
            viewModel.clearError()
        }
    }

    Scaffold(
        topBar = {
            Surface(
                color = cardBg,
                shadowElevation = 2.dp,
                modifier = Modifier.fillMaxWidth()
            ) {
                Column(
                    modifier = Modifier
                        .fillMaxWidth()
                        .statusBarsPadding()
                        .padding(horizontal = 16.dp, vertical = 12.dp)
                ) {
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.SpaceBetween,
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            IconButton(onClick = { navController.popBackStack() }) {
                                Icon(Icons.Default.ArrowBack, contentDescription = "Kembali", tint = textPrimary)
                            }
                            Spacer(modifier = Modifier.width(4.dp))
                            Column(modifier = Modifier.weight(1f)) {
                                Text(
                                    text = details?.invoice?.nomorInvoice ?: invoiceId,
                                    fontFamily = FontFamily.Monospace,
                                    fontSize = 15.sp,
                                    fontWeight = FontWeight.Bold,
                                    color = ApexRed,
                                    maxLines = 1,
                                    overflow = TextOverflow.Ellipsis
                                )
                                Text(
                                    text = if (details?.invoice?.tanggal.isNullOrBlank()) "INVOICE PENJUALAN" else "INVOICE • ${details?.invoice?.tanggal}",
                                    fontSize = 10.sp,
                                    color = textSecondary
                                )
                            }
                        }

                        Row(verticalAlignment = Alignment.CenterVertically) {
                            // WhatsApp Share Button
                            IconButton(
                                onClick = {
                                    if (details != null) {
                                        try {
                                            val d = details!!
                                            val inv = d.invoice
                                            val cust = d.customer
                                            val items = d.items

                                            val waMessage = buildString {
                                                appendLine("*INVOICE ORDER INDOPACK LESTARI*")
                                                appendLine("No. Invoice: ${inv.nomorInvoice}")
                                                appendLine("Tanggal: ${inv.tanggal}")
                                                val payStatus = if (d.remainingBalance <= 0) "LUNAS" else if (d.totalPaid > 0) "DP TERBAYAR" else "BELUM BAYAR"
                                                appendLine("Status: ${inv.statusPesanan.uppercase()} | $payStatus")
                                                if (!inv.deadlineTanggal.isNullOrBlank()) {
                                                    appendLine("Tenggat Pengiriman: ${inv.deadlineTanggal}")
                                                }
                                                appendLine("--------------------------------")
                                                appendLine("*RINCIAN ITEM:*")
                                                items.forEachIndexed { i, itm ->
                                                    appendLine("${i + 1}. ${itm.namaBarang} (${itm.kodeBarang})")
                                                    appendLine("   ${Formatters.formatNumber(itm.qty)} ${itm.unit} x ${Formatters.formatRupiah(itm.hargaSatuan)} = ${Formatters.formatRupiah(itm.subtotal)}")
                                                    if (itm.printSablon != "Polos") {
                                                        val warnaTxt = if (!itm.warnaSablon2.isNullOrBlank() && itm.warnaSablon2 != "-") {
                                                            "${itm.warnaSablon} + ${itm.warnaSablon2}"
                                                        } else {
                                                            itm.warnaSablon ?: "-"
                                                        }
                                                        appendLine("   [Sablon: ${itm.printSablon} ($warnaTxt)]")
                                                    }
                                                    if (!itm.warnaTutup.isNullOrBlank() && itm.warnaTutup != "-") {
                                                        val qtyLidStr = if (itm.qtyTutup > 0 && itm.qtyTutup != itm.qty) " - ${Formatters.formatNumber(itm.qtyTutup)} pcs" else ""
                                                        appendLine("   [Tutup: ${itm.warnaTutup}$qtyLidStr]")
                                                    }
                                                }
                                                appendLine("--------------------------------")
                                                appendLine("Subtotal: ${Formatters.formatRupiah(inv.subtotal)}")
                                                if (inv.diskonNominal > 0) {
                                                    appendLine("Diskon: -${Formatters.formatRupiah(inv.diskonNominal)}")
                                                }
                                                appendLine("*Total Tagihan: ${Formatters.formatRupiah(inv.totalAkhir)}*")
                                                appendLine("Total Terbayar: ${Formatters.formatRupiah(d.totalPaid)}")
                                                appendLine("*Sisa Tagihan: ${Formatters.formatRupiah(d.remainingBalance)}*")
                                                appendLine("--------------------------------")
                                                appendLine("Terima kasih telah mempercayakan kebutuhan kemasan Anda kepada IndoPack Lestari.")
                                            }

                                            val rawPhone = cust?.phone?.filter { it.isDigit() } ?: ""
                                            val normalizedPhone = when {
                                                rawPhone.startsWith("0") -> "62" + rawPhone.substring(1)
                                                rawPhone.startsWith("62") -> rawPhone
                                                rawPhone.startsWith("8") -> "62" + rawPhone
                                                else -> rawPhone
                                            }
                                            val encodedText = java.net.URLEncoder.encode(waMessage, "UTF-8")
                                            val url = if (normalizedPhone.isNotBlank()) {
                                                "https://wa.me/$normalizedPhone?text=$encodedText"
                                            } else {
                                                "https://wa.me/?text=$encodedText"
                                            }
                                            val waIntent = Intent(Intent.ACTION_VIEW, android.net.Uri.parse(url))
                                            context.startActivity(waIntent)
                                        } catch (e: Exception) {
                                            android.widget.Toast.makeText(context, "Gagal membuka WhatsApp: ${e.message}", android.widget.Toast.LENGTH_SHORT).show()
                                        }
                                    }
                                }
                            ) {
                                Icon(Icons.Default.Share, contentDescription = "Kirim WhatsApp", tint = StitchTertiary)
                            }

                            // PDF Button
                            IconButton(
                                onClick = {
                                    if (details != null) {
                                        try {
                                            val file = PdfService.generateInvoicePdf(context, details!!)
                                            val uri = FileProvider.getUriForFile(context, "${context.packageName}.provider", file)
                                            val intent = Intent(Intent.ACTION_SEND).apply {
                                                type = "application/pdf"
                                                putExtra(Intent.EXTRA_STREAM, uri)
                                                flags = Intent.FLAG_GRANT_READ_URI_PERMISSION
                                            }
                                            context.startActivity(Intent.createChooser(intent, "Buka / Bagikan PDF Invoice"))
                                        } catch (e: Exception) {
                                            android.widget.Toast.makeText(context, "Gagal membuka PDF: ${e.message}", android.widget.Toast.LENGTH_SHORT).show()
                                        }
                                    }
                                }
                            ) {
                                Icon(Icons.Default.PictureAsPdf, contentDescription = "Cetak PDF", tint = ApexRed)
                            }

                            // Tombol Delete (HANYA untuk status Selesai / Lunas)
                            val isCompleted = details?.invoice?.statusPesanan.equals("Selesai", ignoreCase = true) || (details?.remainingBalance ?: 1.0) <= 0.0
                            if (isCompleted) {
                                IconButton(onClick = { showDeleteInvoiceDialog = true }) {
                                    Icon(Icons.Default.DeleteOutline, contentDescription = "Hapus Invoice Selesai", tint = ApexRed)
                                }
                            }
                        }
                    }
                }
            }
        },
        containerColor = bgPage
    ) { padding ->
        if (details == null) {
            Box(
                modifier = Modifier
                    .fillMaxSize()
                    .padding(padding),
                contentAlignment = Alignment.Center
            ) {
                CircularProgressIndicator(color = ApexRed)
            }
        } else {
            val d = details!!
            val inv = d.invoice
            val cust = d.customer
            val items = d.items

            val progressPercent = if (inv.totalAkhir > 0) ((d.totalPaid / inv.totalAkhir) * 100).toInt().coerceIn(0, 100) else 100
            val isDeadlineUrgent = !inv.statusPesanan.equals("Selesai", ignoreCase = true) &&
                    Formatters.isDeadlineUrgentOrOverdue(inv.deadlineTanggal)

            LazyColumn(
                modifier = Modifier
                    .fillMaxSize()
                    .padding(padding),
                contentPadding = PaddingValues(bottom = 100.dp)
            ) {
                // 1. CUSTOMER INFO CARD — dirapatkan, tanpa map / celah kosong
                item {
                    Column(modifier = Modifier.padding(horizontal = 16.dp, vertical = 12.dp)) {
                        Card(
                            modifier = Modifier.fillMaxWidth(),
                            shape = RoundedCornerShape(14.dp),
                            colors = CardDefaults.cardColors(containerColor = cardBg),
                            border = androidx.compose.foundation.BorderStroke(1.dp, borderCol)
                        ) {
                            Column(modifier = Modifier.padding(14.dp)) {
                                Row(
                                    modifier = Modifier.fillMaxWidth(),
                                    horizontalArrangement = Arrangement.SpaceBetween,
                                    verticalAlignment = Alignment.CenterVertically
                                ) {
                                    Row(verticalAlignment = Alignment.CenterVertically) {
                                        Box(
                                            modifier = Modifier
                                                .size(34.dp)
                                                .clip(RoundedCornerShape(8.dp))
                                                .background(ApexRedContainer),
                                            contentAlignment = Alignment.Center
                                        ) {
                                            Icon(Icons.Default.Factory, contentDescription = null, tint = ApexRed, modifier = Modifier.size(18.dp))
                                        }
                                        Spacer(modifier = Modifier.width(10.dp))
                                        Column {
                                            Text(
                                                text = cust?.namaCustomer ?: "Customer Umum",
                                                fontSize = 14.sp,
                                                fontWeight = FontWeight.Bold,
                                                color = textPrimary
                                            )
                                            Text(
                                                text = cust?.namaBisnis ?: "Pembeli Langsung",
                                                fontSize = 11.sp,
                                                color = textSecondary
                                            )
                                        }
                                    }
                                }

                                Spacer(modifier = Modifier.height(10.dp))
                                HorizontalDivider(color = borderCol)
                                Spacer(modifier = Modifier.height(10.dp))

                                Row(verticalAlignment = Alignment.CenterVertically) {
                                    Icon(Icons.Default.Place, contentDescription = null, tint = textTertiary, modifier = Modifier.size(14.dp))
                                    Spacer(modifier = Modifier.width(4.dp))
                                    Text(
                                        text = "${inv.alamatTujuan(cust) ?: "-"}, ${cust?.lokasi ?: ""}",
                                        fontSize = 11.sp,
                                        color = textSecondary
                                    )
                                }

                                Spacer(modifier = Modifier.height(6.dp))

                                Row(verticalAlignment = Alignment.CenterVertically) {
                                    Icon(Icons.Default.Call, contentDescription = null, tint = textTertiary, modifier = Modifier.size(14.dp))
                                    Spacer(modifier = Modifier.width(4.dp))
                                    Text(
                                        text = cust?.phone ?: "-",
                                        fontSize = 11.sp,
                                        color = textSecondary
                                    )
                                }

                                if (cust != null) {
                                    Spacer(modifier = Modifier.height(12.dp))
                                    OutlinedButton(
                                        onClick = { navController.navigate(Screen.CustomerDetail.createRoute(cust.id)) },
                                        modifier = Modifier.fillMaxWidth().height(36.dp),
                                        shape = RoundedCornerShape(8.dp),
                                        contentPadding = PaddingValues(horizontal = 10.dp, vertical = 0.dp),
                                        colors = ButtonDefaults.outlinedButtonColors(contentColor = ApexRed),
                                        border = androidx.compose.foundation.BorderStroke(1.dp, ApexRed.copy(alpha = 0.4f))
                                    ) {
                                        Icon(Icons.Default.History, contentDescription = null, modifier = Modifier.size(15.dp))
                                        Spacer(modifier = Modifier.width(6.dp))
                                        Text(
                                            "Lihat Riwayat Pesanan Customer",
                                            fontSize = 11.sp,
                                            fontWeight = FontWeight.SemiBold
                                        )
                                    }
                                }
                            }
                        }
                    }
                }

                // 1.2 DRAFT: belum ada efek apa pun sampai dikonfirmasi
                if (inv.statusApproval == "Draft") {
                    item {
                        Card(
                            modifier = Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 4.dp),
                            shape = RoundedCornerShape(14.dp),
                            colors = CardDefaults.cardColors(containerColor = subCardBg),
                            border = androidx.compose.foundation.BorderStroke(1.dp, borderCol)
                        ) {
                            Column(modifier = Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                                Text("Draft pesanan", fontWeight = FontWeight.Bold, color = textPrimary)
                                Text(
                                    "Stok belum dipotong, jadwal produksi dan surat jalan belum dibuat. Konfirmasi kalau pesanan sudah pasti.",
                                    fontSize = 12.sp,
                                    color = textSecondary
                                )
                                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                                    Button(
                                        onClick = {
                                            if (inv.downPayment > 0.0) showConfirmDraftDialog = true
                                            else viewModel.confirmDraft(inv.id, dpDiterima = false, rekening = "BCA") {
                                                Toast.makeText(context, "Pesanan dikonfirmasi.", Toast.LENGTH_SHORT).show()
                                            }
                                        },
                                        colors = ButtonDefaults.buttonColors(containerColor = Color(0xFF059669)),
                                        shape = RoundedCornerShape(8.dp),
                                        contentPadding = PaddingValues(horizontal = 8.dp, vertical = 6.dp),
                                        modifier = Modifier.weight(1f).height(36.dp)
                                    ) {
                                        Icon(Icons.Default.CheckCircle, contentDescription = null, tint = Color.White, modifier = Modifier.size(15.dp))
                                        Spacer(modifier = Modifier.width(4.dp))
                                        Text("Konfirmasi Pesanan", fontSize = 11.sp, fontWeight = FontWeight.Bold, color = Color.White)
                                    }
                                    OutlinedButton(
                                        onClick = {
                                            viewModel.deleteDraft(inv.id) {
                                                Toast.makeText(context, "Draft dihapus.", Toast.LENGTH_SHORT).show()
                                                navController.popBackStack()
                                            }
                                        },
                                        colors = ButtonDefaults.outlinedButtonColors(contentColor = ApexRed),
                                        border = androidx.compose.foundation.BorderStroke(1.dp, ApexRed.copy(alpha = 0.7f)),
                                        shape = RoundedCornerShape(8.dp),
                                        contentPadding = PaddingValues(horizontal = 8.dp, vertical = 6.dp),
                                        modifier = Modifier.weight(1f).height(36.dp)
                                    ) {
                                        Icon(Icons.Default.Delete, contentDescription = null, tint = ApexRed, modifier = Modifier.size(15.dp))
                                        Spacer(modifier = Modifier.width(4.dp))
                                        Text("Hapus Draft", fontSize = 11.sp, fontWeight = FontWeight.Bold, color = ApexRed)
                                    }
                                }
                                // Penawaran harga ke customer sebelum dikonfirmasi (tidak mengubah apa pun)
                                OutlinedButton(
                                    onClick = {
                                        val cal = java.util.Calendar.getInstance().apply {
                                            add(java.util.Calendar.DAY_OF_MONTH, com.gudangku.admin.utils.PenawaranHarga.BERLAKU_HARI)
                                        }
                                        val berlaku = java.text.SimpleDateFormat("dd/MM/yyyy", java.util.Locale.getDefault()).format(cal.time)
                                        val pesan = com.gudangku.admin.utils.PenawaranHarga.buildPesan(d, berlaku)
                                        val nomor = com.gudangku.admin.utils.PenawaranHarga.normalisasiNomor(d.customer?.phone)
                                        try {
                                            context.startActivity(
                                                Intent(Intent.ACTION_VIEW, android.net.Uri.parse("https://wa.me/$nomor?text=" + android.net.Uri.encode(pesan)))
                                            )
                                        } catch (e: Exception) {
                                            Toast.makeText(context, "WhatsApp tidak bisa dibuka", Toast.LENGTH_SHORT).show()
                                        }
                                    },
                                    colors = ButtonDefaults.outlinedButtonColors(contentColor = Color(0xFF059669)),
                                    border = androidx.compose.foundation.BorderStroke(1.dp, Color(0xFF059669)),
                                    shape = RoundedCornerShape(8.dp),
                                    modifier = Modifier.fillMaxWidth().height(40.dp)
                                ) {
                                    Icon(Icons.Default.Share, contentDescription = null, modifier = Modifier.size(15.dp))
                                    Spacer(modifier = Modifier.width(6.dp))
                                    Text("Kirim Penawaran Harga via WA", fontSize = 12.sp, fontWeight = FontWeight.Bold)
                                }
                            }
                        }
                        if (showConfirmDraftDialog) {
                            var dpDiterima by remember { mutableStateOf(true) }
                            val rekeningDraft = com.gudangku.admin.ui.screens.cashflow.rememberRekeningList()
                            val rekeningDraftAwal = com.gudangku.admin.ui.screens.cashflow.rememberRekeningAwal(rekeningDraft)
                            var rekening by remember { mutableStateOf(rekeningDraftAwal) }
                            var buktiDpUri by remember { mutableStateOf<Uri?>(null) }
                            val confirmScope = rememberCoroutineScope()
                            val wajibBuktiDp = dpDiterima && inv.downPayment > 0 && !com.gudangku.admin.ui.screens.cashflow.isRekeningTunai(rekening)
                            AlertDialog(
                                onDismissRequest = { showConfirmDraftDialog = false },
                                title = { Text("Konfirmasi Pesanan #${inv.nomorInvoice}?", fontWeight = FontWeight.Bold, color = textPrimary) },
                                text = {
                                    Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                                        Text("Pesanan ini punya DP ${Formatters.formatRupiah(inv.downPayment)}.", fontSize = 13.sp, color = textSecondary)
                                        Row(verticalAlignment = Alignment.CenterVertically) {
                                            Checkbox(
                                                checked = dpDiterima,
                                                onCheckedChange = { dpDiterima = it },
                                                colors = CheckboxDefaults.colors(checkedColor = ApexRed)
                                            )
                                            Text("DP sudah diterima", fontSize = 13.sp, color = textPrimary)
                                        }
                                        if (dpDiterima) {
                                            Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                                                com.gudangku.admin.ui.screens.cashflow.rememberRekeningList().forEach { rek ->
                                                    val isSel = rekening == rek
                                                    Surface(
                                                        shape = RoundedCornerShape(12.dp),
                                                        color = if (isSel) ApexRed else cardBg,
                                                        border = if (isSel) null else androidx.compose.foundation.BorderStroke(1.dp, borderCol),
                                                        modifier = Modifier.clickable { rekening = rek }
                                                    ) {
                                                        Text(
                                                            rek,
                                                            fontSize = 12.sp,
                                                            fontWeight = if (isSel) FontWeight.Bold else FontWeight.Normal,
                                                            color = if (isSel) Color.White else textPrimary,
                                                            modifier = Modifier.padding(horizontal = 10.dp, vertical = 5.dp)
                                                        )
                                                    }
                                                }
                                            }
                                        } else {
                                            Text("DP dicatat nanti lewat Catat Pembayaran.", fontSize = 12.sp, color = textSecondary)
                                        }
                                        if (wajibBuktiDp) {
                                            com.gudangku.admin.ui.screens.cashflow.BuktiTransferPicker(buktiDpUri) { buktiDpUri = it }
                                            com.gudangku.admin.ui.screens.cashflow.OcrNominalHint(
                                                uri = buktiDpUri,
                                                nominal = inv.downPayment,
                                                onBank = { bank -> rekeningDraft.firstOrNull { bank.contains(it, ignoreCase = true) }?.let { rekening = it } }
                                            )
                                        }
                                    }
                                },
                                confirmButton = {
                                    Button(
                                        onClick = {
                                            val uri = buktiDpUri
                                            if (wajibBuktiDp && uri == null) {
                                                Toast.makeText(context, "DP lewat transfer wajib melampirkan foto bukti transfer.", Toast.LENGTH_SHORT).show()
                                                return@Button
                                            }
                                            confirmScope.launch {
                                                val bukti = if (wajibBuktiDp && uri != null) {
                                                    com.gudangku.admin.ui.screens.cashflow.uploadBuktiTransfer(context, uri) ?: run {
                                                        Toast.makeText(context, "Gagal menyimpan foto bukti transfer", Toast.LENGTH_SHORT).show()
                                                        return@launch
                                                    }
                                                } else null
                                                showConfirmDraftDialog = false
                                                if (dpDiterima) com.gudangku.admin.ui.screens.cashflow.simpanRekeningTerakhir(context, rekening)
                                                viewModel.confirmDraft(inv.id, dpDiterima, rekening, bukti) {
                                                    Toast.makeText(context, "Pesanan dikonfirmasi.", Toast.LENGTH_SHORT).show()
                                                }
                                            }
                                        },
                                        colors = ButtonDefaults.buttonColors(containerColor = ApexRed)
                                    ) { Text("Ya, Konfirmasi", color = Color.White) }
                                },
                                dismissButton = { OutlinedButton(onClick = { showConfirmDraftDialog = false }) { Text("Kembali") } }
                            )
                        }
                    }
                }

                // 1.24 MENUNGGU DP: pesanan sudah terbit, produksi menunggu DP (kecuali customer diizinkan Owner)
                if (inv.statusApproval == "Disetujui" && d.totalPaid <= 0.0 && d.customer?.bolehTanpaDp != true &&
                    !inv.statusPesanan.equals("Batal", ignoreCase = true)
                ) {
                    item {
                        Card(
                            modifier = Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 4.dp),
                            shape = RoundedCornerShape(14.dp),
                            colors = CardDefaults.cardColors(containerColor = Color(0xFFFEF3C7)),
                            border = androidx.compose.foundation.BorderStroke(1.dp, Color(0xFFF59E0B))
                        ) {
                            Column(modifier = Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                                Text("Menunggu DP", fontWeight = FontWeight.Bold, color = Color(0xFF92400E))
                                Text(
                                    "Kirim invoice ke customer. Produksi otomatis masuk antrean setelah DP dicatat lewat Catat Kas Masuk.",
                                    fontSize = 12.sp,
                                    color = Color(0xFF78350F)
                                )
                            }
                        }
                    }
                }

                // 1.25 APPROVAL WARNING CARD (Jika Diskon Tinggi Menunggu Approval Owner)
                if (inv.statusApproval.equals("Menunggu Persetujuan", ignoreCase = true)) {
                    item {
                        Column(modifier = Modifier.padding(horizontal = 16.dp, vertical = 4.dp)) {
                            Card(
                                modifier = Modifier.fillMaxWidth(),
                                shape = RoundedCornerShape(14.dp),
                                colors = CardDefaults.cardColors(containerColor = Color(0xFFFEF3C7)),
                                border = androidx.compose.foundation.BorderStroke(1.dp, Color(0xFFF59E0B))
                            ) {
                                Row(
                                    modifier = Modifier.padding(14.dp),
                                    verticalAlignment = Alignment.CenterVertically
                                ) {
                                    Icon(
                                        Icons.Default.HourglassTop,
                                        contentDescription = null,
                                        tint = Color(0xFFD97706),
                                        modifier = Modifier.size(24.dp)
                                    )
                                    Spacer(modifier = Modifier.width(12.dp))
                                    Column {
                                        Text(
                                            "Menunggu Persetujuan Owner",
                                            fontSize = 13.sp,
                                            fontWeight = FontWeight.Bold,
                                            color = Color(0xFF92400E)
                                        )
                                        Text(
                                            "Invoice memiliki diskon ${inv.diskonPersen.toInt()}% yang melebihi batas toleransi. Pengurangan stok dan pencatatan kas ditangguhkan sampai disetujui di tab Keuangan > Approval.",
                                            fontSize = 11.sp,
                                            color = Color(0xFF78350F),
                                            lineHeight = 16.sp
                                        )
                                    }
                                }
                            }
                        }
                    }
                }

                // 1.5 DEADLINE PENGIRIMAN CARD
                item {
                    val daysUntil = remember(inv.deadlineTanggal) {
                        Formatters.getDaysUntilDeadline(inv.deadlineTanggal)
                    }
                    val isSelesai = inv.statusPesanan.equals("Selesai", ignoreCase = true)
                    val (deadlineTag, deadlineColor, deadlineBg) = when {
                        isSelesai -> Triple("TUNTAS TERKIRIM", Color(0xFF166534), Color(0xFFF0FDF4))
                        inv.deadlineTanggal.isNullOrBlank() -> Triple("BELUM DIATUR", textTertiary, subCardBg)
                        daysUntil == null -> Triple("FORMAT TIDAK VALID", ApexRed, Color(0xFFFEF2F2))
                        daysUntil < 0 -> Triple("TERLEWAT ${-daysUntil} HARI", ApexRed, Color(0xFFFEF2F2))
                        daysUntil == 0 -> Triple("HARI INI (HARUS KIRIM)", ApexRed, Color(0xFFFEF2F2))
                        daysUntil in 1..3 -> Triple("H-$daysUntil MENDESAK", Color(0xFFB45309), Color(0xFFFEF3C7))
                        else -> Triple("H-$daysUntil PENGIRIMAN", Color(0xFF0284C7), Color(0xFFE0F2FE))
                    }

                    Column(modifier = Modifier.padding(horizontal = 16.dp)) {
                        Card(
                            modifier = Modifier.fillMaxWidth(),
                            shape = RoundedCornerShape(14.dp),
                            colors = CardDefaults.cardColors(containerColor = cardBg),
                            border = androidx.compose.foundation.BorderStroke(1.dp, if (isDeadlineUrgent) ApexRed else borderCol)
                        ) {
                            Row(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .clickable { showEditDeadlineDialog = true }
                                    .padding(14.dp),
                                horizontalArrangement = Arrangement.SpaceBetween,
                                verticalAlignment = Alignment.CenterVertically
                            ) {
                                Row(verticalAlignment = Alignment.CenterVertically) {
                                    Box(
                                        modifier = Modifier
                                            .size(34.dp)
                                            .clip(RoundedCornerShape(8.dp))
                                            .background(if (isDeadlineUrgent) Color(0xFFFEF2F2) else subCardBg),
                                        contentAlignment = Alignment.Center
                                    ) {
                                        Icon(
                                            Icons.Default.EventAvailable,
                                            contentDescription = null,
                                            tint = if (isDeadlineUrgent) ApexRed else textSecondary,
                                            modifier = Modifier.size(18.dp)
                                        )
                                    }
                                    Spacer(modifier = Modifier.width(10.dp))
                                    Column {
                                        Text("JADWAL PENGIRIMAN", fontSize = 9.sp, fontWeight = FontWeight.Bold, color = textTertiary)
                                        Text(
                                            text = if (inv.deadlineTanggal.isNullOrEmpty()) "Ketuk untuk atur tanggal" else inv.deadlineTanggal!!,
                                            fontSize = 14.sp,
                                            fontWeight = FontWeight.Bold,
                                            color = if (isDeadlineUrgent) ApexRed else textPrimary
                                        )
                                    }
                                }

                                Row(verticalAlignment = Alignment.CenterVertically) {
                                    Surface(
                                        shape = RoundedCornerShape(6.dp),
                                        color = deadlineBg,
                                        border = androidx.compose.foundation.BorderStroke(1.dp, deadlineColor.copy(alpha = 0.3f))
                                    ) {
                                        Text(
                                            text = deadlineTag,
                                            fontSize = 10.sp,
                                            fontWeight = FontWeight.Bold,
                                            color = deadlineColor,
                                            modifier = Modifier.padding(horizontal = 8.dp, vertical = 3.dp)
                                        )
                                    }
                                    Spacer(modifier = Modifier.width(6.dp))
                                    Icon(Icons.Default.Edit, contentDescription = "Ubah Deadline", tint = textTertiary, modifier = Modifier.size(16.dp))
                                }
                            }
                        }
                    }
                }

                // 2. STATUS & PAYMENT METER CARD
                item {
                    Column(modifier = Modifier.padding(horizontal = 16.dp)) {
                        Card(
                            modifier = Modifier.fillMaxWidth(),
                            shape = RoundedCornerShape(14.dp),
                            colors = CardDefaults.cardColors(containerColor = cardBg),
                            border = androidx.compose.foundation.BorderStroke(1.dp, borderCol)
                        ) {
                            Column(modifier = Modifier.padding(14.dp)) {
                                Row(
                                    modifier = Modifier.fillMaxWidth(),
                                    horizontalArrangement = Arrangement.SpaceBetween,
                                    verticalAlignment = Alignment.CenterVertically
                                ) {
                                    Text("STATUS OPERASIONAL GUDANG", fontSize = 10.sp, fontWeight = FontWeight.Bold, color = textTertiary)

                                    val (statusText, statusBg, statusColor) = when {
                                        d.remainingBalance <= 0 -> Triple("LUNAS", Color(0xFFF0FDF4), Color(0xFF166534))
                                        d.totalPaid > 0 -> Triple("DP TERBAYAR", Color(0xFFFEF3C7), Color(0xFFB45309))
                                        else -> Triple("BELUM BAYAR", Color(0xFFFEF2F2), Color(0xFFB91C1C))
                                    }
                                    Surface(
                                        shape = RoundedCornerShape(6.dp),
                                        color = statusBg,
                                        border = androidx.compose.foundation.BorderStroke(1.dp, statusColor.copy(alpha = 0.3f))
                                    ) {
                                        Text(
                                            text = statusText,
                                            fontSize = 10.sp,
                                            fontWeight = FontWeight.Bold,
                                            color = statusColor,
                                            modifier = Modifier.padding(horizontal = 8.dp, vertical = 3.dp)
                                        )
                                    }
                                }

                                Spacer(modifier = Modifier.height(10.dp))

                                if (inv.statusPesanan.equals("Batal", ignoreCase = true)) {
                                    Surface(
                                        shape = RoundedCornerShape(10.dp),
                                        color = Color(0xFFFEF2F2),
                                        border = androidx.compose.foundation.BorderStroke(1.dp, Color(0xFFFCA5A5)),
                                        modifier = Modifier.fillMaxWidth()
                                    ) {
                                        Row(
                                            modifier = Modifier.padding(12.dp),
                                            verticalAlignment = Alignment.CenterVertically
                                        ) {
                                            Icon(Icons.Default.Cancel, contentDescription = null, tint = ApexRed, modifier = Modifier.size(22.dp))
                                            Spacer(modifier = Modifier.width(10.dp))
                                            Column {
                                                Text("PESANAN DIBATALKAN", fontWeight = FontWeight.Bold, fontSize = 12.sp, color = ApexRed)
                                                Text("Stok barang telah dikembalikan ke gudang dan transaksi kas/DP telah dibatalkan.", fontSize = 11.sp, color = textSecondary)
                                            }
                                        }
                                    }
                                } else {
                                    // Order Workflow Segmented Selector (Stitch Parity: Diproses -> Dikirim -> Selesai)
                                    Row(
                                        modifier = Modifier
                                            .fillMaxWidth()
                                            .clip(RoundedCornerShape(10.dp))
                                            .background(subCardBg)
                                            .padding(3.dp),
                                        horizontalArrangement = Arrangement.spacedBy(4.dp)
                                    ) {
                                        for ((st, icon, activeColor) in listOf(
                                            Triple("Diproses", Icons.Default.PrecisionManufacturing, Color(0xFFF59E0B)),
                                            Triple("Dikirim", Icons.Default.LocalShipping, Color(0xFF0284C7)),
                                            Triple("Selesai", Icons.Default.CheckCircle, Color(0xFF059669))
                                        )) {
                                            val isSel = inv.statusPesanan.equals(st, ignoreCase = true)
                                            Surface(
                                                modifier = Modifier
                                                    .weight(1f)
                                                    .clickable {
                                                        if (inv.statusApproval.equals("Menunggu Persetujuan", ignoreCase = true)) {
                                                            Toast.makeText(context, "Invoice belum disetujui owner! Tidak dapat mengubah status sebelum disetujui.", Toast.LENGTH_LONG).show()
                                                            return@clickable
                                                        }
                                                        if (st.equals("Selesai", ignoreCase = true)) {
                                                            showMarkCompletedDialog = true
                                                        } else {
                                                            viewModel.updateOrderStatus(inv.id, st)
                                                        }
                                                    },
                                                shape = RoundedCornerShape(8.dp),
                                                color = if (isSel) activeColor else Color.Transparent
                                            ) {
                                                Row(
                                                    modifier = Modifier.padding(vertical = 8.dp),
                                                    horizontalArrangement = Arrangement.Center,
                                                    verticalAlignment = Alignment.CenterVertically
                                                ) {
                                                    Icon(icon, contentDescription = null, tint = if (isSel) Color.White else textSecondary, modifier = Modifier.size(15.dp))
                                                    Spacer(modifier = Modifier.width(4.dp))
                                                    Text(
                                                        text = st,
                                                        fontSize = 11.sp,
                                                        fontWeight = if (isSel) FontWeight.Bold else FontWeight.Medium,
                                                        color = if (isSel) Color.White else textSecondary
                                                    )
                                                }
                                            }
                                        }
                                    }

                                    Spacer(modifier = Modifier.height(10.dp))

                                    // Action Buttons: Tandai Selesai & Batalkan Pesanan
                                    Row(
                                        modifier = Modifier.fillMaxWidth(),
                                        horizontalArrangement = Arrangement.spacedBy(8.dp)
                                    ) {
                                        if (!inv.statusPesanan.equals("Selesai", ignoreCase = true)) {
                                            Button(
                                                onClick = { showMarkCompletedDialog = true },
                                                colors = ButtonDefaults.buttonColors(containerColor = Color(0xFF059669)),
                                                shape = RoundedCornerShape(8.dp),
                                                contentPadding = PaddingValues(horizontal = 8.dp, vertical = 6.dp),
                                                modifier = Modifier.weight(1f).height(36.dp)
                                            ) {
                                                Icon(Icons.Default.CheckCircle, contentDescription = null, tint = Color.White, modifier = Modifier.size(15.dp))
                                                Spacer(modifier = Modifier.width(4.dp))
                                                Text("Tandai Selesai", fontSize = 11.sp, fontWeight = FontWeight.Bold, color = Color.White)
                                            }
                                        }

                                        if (!inv.statusPesanan.equals("Batal", ignoreCase = true)) {
                                            OutlinedButton(
                                                onClick = { showCancelOrderDialog = true },
                                                colors = ButtonDefaults.outlinedButtonColors(contentColor = ApexRed),
                                                border = androidx.compose.foundation.BorderStroke(1.dp, ApexRed.copy(alpha = 0.7f)),
                                                shape = RoundedCornerShape(8.dp),
                                                contentPadding = PaddingValues(horizontal = 8.dp, vertical = 6.dp),
                                                modifier = Modifier.weight(1f).height(36.dp)
                                            ) {
                                                Icon(Icons.Default.Cancel, contentDescription = null, tint = ApexRed, modifier = Modifier.size(15.dp))
                                                Spacer(modifier = Modifier.width(4.dp))
                                                Text("Batalkan Pesanan", fontSize = 11.sp, fontWeight = FontWeight.Bold, color = ApexRed)
                                            }
                                        }
                                    }
                                }

                                Spacer(modifier = Modifier.height(16.dp))

                                Row(
                                    modifier = Modifier.fillMaxWidth(),
                                    horizontalArrangement = Arrangement.SpaceBetween,
                                    verticalAlignment = Alignment.CenterVertically
                                ) {
                                    Text("Progress Pembayaran", fontSize = 11.sp, color = textSecondary)
                                    Surface(
                                        shape = RoundedCornerShape(6.dp),
                                        color = if (progressPercent == 100) Color(0xFFF0FDF4) else Color(0xFFFEF3C7)
                                    ) {
                                        Text(
                                            text = "$progressPercent% Terbayar",
                                            fontSize = 11.sp,
                                            fontWeight = FontWeight.Bold,
                                            color = if (progressPercent == 100) Color(0xFF166534) else Color(0xFFB45309),
                                            modifier = Modifier.padding(horizontal = 8.dp, vertical = 3.dp)
                                        )
                                    }
                                }

                                Spacer(modifier = Modifier.height(8.dp))

                                LinearProgressIndicator(
                                    progress = { (progressPercent / 100f).coerceIn(0f, 1f) },
                                    modifier = Modifier
                                        .fillMaxWidth()
                                        .height(8.dp)
                                        .clip(RoundedCornerShape(4.dp)),
                                    color = if (progressPercent == 100) StitchTertiary else ApexRed,
                                    trackColor = subCardBg,
                                )

                                Spacer(modifier = Modifier.height(10.dp))

                                Row(
                                    modifier = Modifier.fillMaxWidth(),
                                    horizontalArrangement = Arrangement.SpaceBetween
                                ) {
                                    Text(
                                        text = "Terbayar: ${Formatters.formatRupiah(d.totalPaid)}",
                                        fontSize = 11.sp,
                                        color = StitchTertiary,
                                        fontWeight = FontWeight.Medium
                                    )
                                    Text(
                                        text = "Total: ${Formatters.formatRupiah(inv.totalAkhir)}",
                                        fontSize = 11.sp,
                                        color = textPrimary,
                                        fontWeight = FontWeight.Bold
                                    )
                                }
                            }
                        }
                    }
                }

                // 3. SURAT JALAN INTEGRATION CARD (1:1 Relation)
                item {
                    Column(modifier = Modifier.padding(horizontal = 16.dp, vertical = 12.dp)) {
                        Card(
                            modifier = Modifier.fillMaxWidth(),
                            shape = RoundedCornerShape(14.dp),
                            colors = CardDefaults.cardColors(containerColor = cardBg),
                            border = androidx.compose.foundation.BorderStroke(1.dp, borderCol)
                        ) {
                            Row(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .padding(14.dp),
                                horizontalArrangement = Arrangement.SpaceBetween,
                                verticalAlignment = Alignment.CenterVertically
                            ) {
                                Row(verticalAlignment = Alignment.CenterVertically) {
                                    Box(
                                        modifier = Modifier
                                            .size(34.dp)
                                            .clip(RoundedCornerShape(8.dp))
                                            .background(if (d.suratJalan != null) StitchTertiaryContainer else subCardBg),
                                        contentAlignment = Alignment.Center
                                    ) {
                                        Icon(
                                            Icons.Default.LocalShipping,
                                            contentDescription = null,
                                            tint = if (d.suratJalan != null) StitchTertiary else textSecondary,
                                            modifier = Modifier.size(18.dp)
                                        )
                                    }
                                    Spacer(modifier = Modifier.width(10.dp))
                                    Column {
                                        Text(
                                            text = if (d.suratJalan != null) d.suratJalan!!.nomorSuratJalan else "Surat Jalan Belum Terbit",
                                            fontSize = 12.sp,
                                            fontWeight = FontWeight.Bold,
                                            color = if (d.suratJalan != null) ApexRed else textSecondary
                                        )
                                        Text(
                                            text = if (d.suratJalan != null) "Telah dikunci ke invoice ini" else "Relasi 1:1 pengiriman pabrik",
                                            fontSize = 10.sp,
                                            color = textTertiary
                                        )
                                    }
                                }

                                if (d.suratJalan != null) {
                                    FilledTonalButton(
                                        onClick = {
                                            try {
                                                val file = PdfService.generateSuratJalanPdf(
                                                    context = context,
                                                    suratJalan = d.suratJalan!!,
                                                    invoice = d.invoice,
                                                    customer = d.customer,
                                                    items = d.items
                                                )
                                                val uri = FileProvider.getUriForFile(context, "${context.packageName}.provider", file)
                                                val intent = Intent(Intent.ACTION_VIEW).apply {
                                                    setDataAndType(uri, "application/pdf")
                                                    flags = Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK
                                                }
                                                context.startActivity(intent)
                                            } catch (e: Exception) {
                                                e.printStackTrace()
                                            }
                                        },
                                        shape = RoundedCornerShape(8.dp),
                                        contentPadding = PaddingValues(horizontal = 10.dp, vertical = 4.dp)
                                    ) {
                                        Text("Buka PDF", fontSize = 11.sp, fontWeight = FontWeight.Bold)
                                    }
                                } else {
                                    Button(
                                        onClick = { navController.navigate(Screen.CreateSuratJalan.createRoute(inv.id)) },
                                        shape = RoundedCornerShape(8.dp),
                                        colors = ButtonDefaults.buttonColors(containerColor = ApexRed),
                                        contentPadding = PaddingValues(horizontal = 10.dp, vertical = 4.dp)
                                    ) {
                                        Text("+ Buat SJ", fontSize = 11.sp, fontWeight = FontWeight.Bold)
                                    }
                                }
                            }
                        }
                    }
                }

                // 4. ORDERED ITEMS SECTION
                item {
                    Column(modifier = Modifier.padding(horizontal = 16.dp)) {
                        Text(
                            text = "Rincian Item Kemasan (${items.size} Produk)",
                            fontSize = 13.sp,
                            fontWeight = FontWeight.Bold,
                            color = textPrimary
                        )
                        Spacer(modifier = Modifier.height(8.dp))
                    }
                }

                items(items, key = { it.id }) { item ->
                    Card(
                        modifier = Modifier
                            .fillMaxWidth()
                            .padding(horizontal = 16.dp, vertical = 4.dp),
                        shape = RoundedCornerShape(12.dp),
                        colors = CardDefaults.cardColors(containerColor = cardBg),
                        border = androidx.compose.foundation.BorderStroke(1.dp, borderCol)
                    ) {
                        Column(modifier = Modifier.padding(12.dp)) {
                            Row(
                                modifier = Modifier.fillMaxWidth(),
                                horizontalArrangement = Arrangement.SpaceBetween,
                                verticalAlignment = Alignment.CenterVertically
                            ) {
                                Text(
                                    text = item.kodeBarang,
                                    fontFamily = FontFamily.Monospace,
                                    fontSize = 11.sp,
                                    fontWeight = FontWeight.Bold,
                                    color = ApexRed
                                )
                                Text(
                                    text = "${Formatters.formatNumber(item.qty)} ${item.unit}",
                                    fontSize = 12.sp,
                                    fontWeight = FontWeight.Bold,
                                    color = textPrimary
                                )
                            }
                            Spacer(modifier = Modifier.height(4.dp))
                            Text(
                                text = item.namaBarang,
                                fontSize = 13.sp,
                                fontWeight = FontWeight.Bold,
                                color = textPrimary
                            )
                            if (item.printSablon != "Polos") {
                                Spacer(modifier = Modifier.height(4.dp))
                                val warnaTxt = if (!item.warnaSablon2.isNullOrBlank() && item.warnaSablon2 != "-") {
                                    "${item.warnaSablon} + ${item.warnaSablon2}"
                                } else {
                                    item.warnaSablon ?: "-"
                                }
                                Row(verticalAlignment = Alignment.CenterVertically) {
                                    Box(modifier = Modifier.size(6.dp).clip(CircleShape).background(ApexRed))
                                    Spacer(modifier = Modifier.width(4.dp))
                                    Text(
                                        text = "Sablon: ${item.printSablon} ($warnaTxt)",
                                        fontSize = 10.sp,
                                        color = ApexRed
                                    )
                                }
                            }
                            if (!item.warnaTutup.isNullOrBlank() && item.warnaTutup != "-") {
                                Spacer(modifier = Modifier.height(2.dp))
                                val lidQtyDisplay = if (item.qtyTutup > 0 && item.qtyTutup != item.qty) " (${Formatters.formatNumber(item.qtyTutup)} pcs)" else ""
                                Text(
                                    text = "Tutup: ${item.warnaTutup}$lidQtyDisplay",
                                    fontSize = 10.sp,
                                    color = textSecondary
                                )
                            }
                            Spacer(modifier = Modifier.height(6.dp))
                            Row(
                                modifier = Modifier.fillMaxWidth(),
                                horizontalArrangement = Arrangement.SpaceBetween
                            ) {
                                Text(
                                    text = "@ ${Formatters.formatRupiah(item.hargaSatuan)}",
                                    fontSize = 11.sp,
                                    color = textSecondary
                                )
                                Text(
                                    text = Formatters.formatRupiah(item.subtotal),
                                    fontSize = 12.sp,
                                    fontWeight = FontWeight.Bold,
                                    color = textPrimary
                                )
                            }
                        }
                    }
                }

                // 4b. DESAIN SABLON ATTACHMENT
                if (!inv.desainPath.isNullOrBlank()) {
                    item {
                        Column(modifier = Modifier.padding(horizontal = 16.dp, vertical = 4.dp)) {
                            Card(
                                modifier = Modifier.fillMaxWidth(),
                                shape = RoundedCornerShape(StitchRadius.card),
                                colors = CardDefaults.cardColors(containerColor = subCardBg),
                                border = androidx.compose.foundation.BorderStroke(1.dp, borderCol)
                            ) {
                                Column(modifier = Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                                    Row(
                                        modifier = Modifier.fillMaxWidth(),
                                        horizontalArrangement = Arrangement.SpaceBetween,
                                        verticalAlignment = Alignment.CenterVertically
                                    ) {
                                        Row(
                                            modifier = Modifier.weight(1f),
                                            verticalAlignment = Alignment.CenterVertically
                                        ) {
                                            Box(
                                                modifier = Modifier
                                                    .size(26.dp)
                                                    .clip(RoundedCornerShape(6.dp))
                                                    .background(ApexRedContainer),
                                                contentAlignment = Alignment.Center
                                            ) {
                                                Icon(Icons.Default.Palette, contentDescription = null, tint = ApexRed, modifier = Modifier.size(15.dp))
                                            }
                                            Spacer(modifier = Modifier.width(8.dp))
                                            Column {
                                                Text(
                                                    text = "Lampiran Desain Sablon",
                                                    fontWeight = FontWeight.Bold,
                                                    fontSize = 12.sp,
                                                    color = textPrimary
                                                )
                                                Text(
                                                    text = "Acuan Visual Cetak",
                                                    fontSize = 10.sp,
                                                    color = textSecondary
                                                )
                                            }
                                        }
                                        Surface(
                                            shape = RoundedCornerShape(StitchRadius.chipLg),
                                            color = StitchTertiaryContainer,
                                            border = androidx.compose.foundation.BorderStroke(1.dp, StitchTertiary.copy(alpha = 0.25f))
                                        ) {
                                            Text(
                                                text = "SPESIFIKASI OPERATOR",
                                                fontSize = 9.sp,
                                                fontWeight = FontWeight.Bold,
                                                color = StitchTertiaryDark,
                                                letterSpacing = 0.5.sp,
                                                modifier = Modifier.padding(horizontal = 8.dp, vertical = 4.dp)
                                            )
                                        }
                                    }

                                    Box(
                                        modifier = Modifier
                                            .fillMaxWidth()
                                            .height(180.dp)
                                            .clip(RoundedCornerShape(10.dp))
                                            .background(cardBg)
                                            .border(1.dp, borderCol, RoundedCornerShape(10.dp))
                                            .clickable { selectedProofUrl = inv.desainPath },
                                        contentAlignment = Alignment.Center
                                    ) {
                                        val resolvedModel = remember(inv.desainPath) { com.gudangku.admin.ui.components.resolveImageModel(inv.desainPath) }
                                        SubcomposeAsyncImage(
                                            model = resolvedModel,
                                            contentDescription = "Desain Sablon",
                                            contentScale = ContentScale.Fit,
                                            modifier = Modifier.fillMaxSize(),
                                            loading = {
                                                Box(modifier = Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                                                    CircularProgressIndicator(modifier = Modifier.size(24.dp), color = ApexRed)
                                                }
                                            },
                                            error = {
                                                Column(
                                                    modifier = Modifier
                                                        .fillMaxSize()
                                                        .padding(10.dp),
                                                    horizontalAlignment = Alignment.CenterHorizontally,
                                                    verticalArrangement = Arrangement.Center
                                                ) {
                                                    Icon(Icons.Default.BrokenImage, contentDescription = null, tint = textSecondary, modifier = Modifier.size(32.dp))
                                                    Spacer(modifier = Modifier.height(4.dp))
                                                    Text("Gambar Tidak Ditemukan", fontSize = 11.sp, fontWeight = FontWeight.Bold, color = textPrimary)
                                                    Text("File terhapus / perlu diunggah ulang", fontSize = 10.sp, color = textSecondary)
                                                }
                                            }
                                        )
                                        Surface(
                                            color = Color.Black.copy(alpha = 0.6f),
                                            shape = RoundedCornerShape(6.dp),
                                            modifier = Modifier
                                                .align(Alignment.BottomEnd)
                                                .padding(6.dp)
                                        ) {
                                            Row(
                                                modifier = Modifier.padding(horizontal = 6.dp, vertical = 3.dp),
                                                verticalAlignment = Alignment.CenterVertically
                                            ) {
                                                Icon(Icons.Default.Fullscreen, contentDescription = null, tint = Color.White, modifier = Modifier.size(12.dp))
                                                Spacer(modifier = Modifier.width(4.dp))
                                                Text("Perbesar", fontSize = 10.sp, color = Color.White, fontWeight = FontWeight.Bold)
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                // 5. CALCULATION LEDGER & SISA TAGIHAN
                item {
                    Column(modifier = Modifier.padding(horizontal = 16.dp, vertical = 12.dp)) {
                        Card(
                            modifier = Modifier.fillMaxWidth(),
                            shape = RoundedCornerShape(14.dp),
                            colors = CardDefaults.cardColors(containerColor = subCardBg),
                            border = androidx.compose.foundation.BorderStroke(1.dp, borderCol)
                        ) {
                            Column(modifier = Modifier.padding(14.dp)) {
                                OrderDetailRow("Subtotal Produk", Formatters.formatRupiah(inv.subtotal), textPrimary)
                                if (inv.diskonPersen > 0) {
                                    OrderDetailRow("Diskon (${inv.diskonPersen.toInt()}%)", "- ${Formatters.formatRupiah(inv.diskonNominal)}", ApexRed)
                                }
                                OrderDetailRow("Pengepakan & Wrapping", "GRATIS", StitchTertiary)
                                Spacer(modifier = Modifier.height(8.dp))
                                HorizontalDivider(color = borderCol)
                                Spacer(modifier = Modifier.height(8.dp))
                                OrderDetailRow("Total Tagihan", Formatters.formatRupiah(inv.totalAkhir), textPrimary, isBold = true)
                                OrderDetailRow("Total Terbayar", "- ${Formatters.formatRupiah(d.totalPaid)}", StitchTertiary)

                                Spacer(modifier = Modifier.height(10.dp))

                                Card(
                                    modifier = Modifier.fillMaxWidth(),
                                    shape = RoundedCornerShape(10.dp),
                                    colors = CardDefaults.cardColors(
                                        containerColor = if (d.remainingBalance > 0) ApexRedContainer.copy(alpha = 0.5f) else StitchTertiaryContainer
                                    )
                                ) {
                                    Row(
                                        modifier = Modifier
                                            .fillMaxWidth()
                                            .padding(12.dp),
                                        horizontalArrangement = Arrangement.SpaceBetween,
                                        verticalAlignment = Alignment.CenterVertically
                                    ) {
                                        Text(
                                            text = if (d.remainingBalance > 0) "Sisa Tagihan Pelunasan" else "Status Pembayaran",
                                            fontSize = 12.sp,
                                            fontWeight = FontWeight.Bold,
                                            color = if (d.remainingBalance > 0) ApexRedDark else StitchTertiary
                                        )
                                        Text(
                                            text = if (d.remainingBalance > 0) Formatters.formatRupiah(d.remainingBalance) else "LUNAS",
                                            fontSize = 14.sp,
                                            fontWeight = FontWeight.Bold,
                                            color = if (d.remainingBalance > 0) ApexRed else StitchTertiary
                                        )
                                    }
                                }
                            }
                        }

                        Spacer(modifier = Modifier.height(14.dp))

                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            horizontalArrangement = Arrangement.spacedBy(8.dp)
                        ) {
                            OutlinedButton(
                                onClick = {
                                    navController.navigate(Screen.CreateInvoice.createRoute(reorderFrom = inv.id))
                                },
                                modifier = Modifier.weight(1f),
                                shape = RoundedCornerShape(12.dp),
                                border = androidx.compose.foundation.BorderStroke(1.dp, ApexRed),
                                colors = ButtonDefaults.outlinedButtonColors(contentColor = ApexRed),
                                contentPadding = PaddingValues(vertical = 12.dp)
                            ) {
                                Icon(Icons.Default.Autorenew, contentDescription = null, modifier = Modifier.size(16.dp))
                                Spacer(modifier = Modifier.width(6.dp))
                                Text("Pesan Ulang", fontWeight = FontWeight.Bold, fontSize = 12.sp)
                            }

                            if (d.remainingBalance > 0) {
                                Button(
                                    onClick = {
                                        if (inv.statusApproval == "Draft") {
                                            Toast.makeText(context, "Pesanan masih Draft. Tekan Konfirmasi Pesanan dulu.", Toast.LENGTH_LONG).show()
                                        } else if (inv.statusApproval.equals("Menunggu Persetujuan", ignoreCase = true)) {
                                            Toast.makeText(context, "Invoice belum disetujui owner! Tunggu persetujuan di tab Keuangan > Approval sebelum mencatat pembayaran/kas masuk.", Toast.LENGTH_LONG).show()
                                        } else if (d.payments.count { it.metode != com.gudangku.admin.data.repository.METODE_KREDIT_RETUR } >= com.gudangku.admin.data.repository.MAKS_PEMBAYARAN_INVOICE) {
                                            Toast.makeText(context, "Pembayaran invoice ini sudah ${d.payments.size}x (maksimal ${com.gudangku.admin.data.repository.MAKS_PEMBAYARAN_INVOICE}).", Toast.LENGTH_LONG).show()
                                        } else {
                                            showPaymentDialog = true
                                        }
                                    },
                                    modifier = Modifier.weight(1.5f),
                                    shape = RoundedCornerShape(12.dp),
                                    colors = ButtonDefaults.buttonColors(containerColor = ApexRed),
                                    contentPadding = PaddingValues(vertical = 12.dp)
                                ) {
                                    Icon(Icons.Default.Payments, contentDescription = null, modifier = Modifier.size(16.dp))
                                    Spacer(modifier = Modifier.width(6.dp))
                                    Text("Catat Kas Masuk", fontWeight = FontWeight.Bold, fontSize = 12.sp)
                                }
                            } else {
                                Surface(
                                    shape = RoundedCornerShape(12.dp),
                                    color = Color(0xFFF0FDF4),
                                    border = androidx.compose.foundation.BorderStroke(1.dp, Color(0xFF86EFAC)),
                                    modifier = Modifier.weight(1.5f).height(44.dp)
                                ) {
                                    Row(
                                        modifier = Modifier.fillMaxSize(),
                                        horizontalArrangement = Arrangement.Center,
                                        verticalAlignment = Alignment.CenterVertically
                                    ) {
                                        Icon(Icons.Default.CheckCircle, contentDescription = null, tint = Color(0xFF166534), modifier = Modifier.size(16.dp))
                                        Spacer(modifier = Modifier.width(6.dp))
                                        Text("LUNAS TUNTAS", fontWeight = FontWeight.Bold, fontSize = 12.sp, color = Color(0xFF166534))
                                    }
                                }
                            }
                        }
                    }
                }

                // 5.7 LABA PESANAN (biaya nyata), hanya untuk Owner
                if (com.gudangku.admin.auth.FirebaseAuthManager.isOwner()) {
                    item {
                        var laba by remember(inv.id) { mutableStateOf<com.gudangku.admin.data.repository.LabaPesanan?>(null) }
                        LaunchedEffect(inv.id, d.totalPaid, inv.statusPesanan) { laba = viewModel.labaPesanan(inv.id) }
                        laba?.let { l ->
                            Card(
                                modifier = Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 4.dp),
                                shape = RoundedCornerShape(14.dp),
                                colors = CardDefaults.cardColors(containerColor = cardBg),
                                border = androidx.compose.foundation.BorderStroke(1.dp, borderCol)
                            ) {
                                Column(modifier = Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                                    Text("LABA PESANAN (BIAYA NYATA)", fontSize = 11.sp, fontWeight = FontWeight.Bold, color = textSecondary)
                                    listOf(
                                        "Harga jual" to l.pendapatan,
                                        "Modal barang (FIFO)" to -l.hppBarang,
                                        "Jasa sablon" to -l.jasaSablon,
                                        "Ongkir kirim" to -l.ongkirKirim,
                                        "Fee marketing" to -l.feeMarketing,
                                        "Kerugian (scrap/reject)" to -l.kerugian
                                    ).filter { it.second != 0.0 || it.first == "Harga jual" }.forEach { (label, nilai) ->
                                        Row {
                                            Text(label, fontSize = 12.sp, color = textSecondary, modifier = Modifier.weight(1f))
                                            Text(Formatters.formatRupiah(nilai), fontSize = 12.sp, color = textPrimary)
                                        }
                                    }
                                    HorizontalDivider(color = borderCol)
                                    Row {
                                        Text("Laba", fontSize = 13.sp, fontWeight = FontWeight.Bold, color = textPrimary, modifier = Modifier.weight(1f))
                                        Text(
                                            Formatters.formatRupiah(l.laba) + String.format(java.util.Locale("id", "ID"), " (%.1f%%)", l.marginPersen),
                                            fontSize = 13.sp,
                                            fontWeight = FontWeight.Bold,
                                            color = if (l.laba < 0) ApexRed else Color(0xFF059669)
                                        )
                                    }
                                }
                            }
                        }
                    }
                }

                // 5.8 KREDIT RETUR CUSTOMER: potong ke tagihan ini (pilihan selain refund tunai)
                if (d.remainingBalance > 0.5 && inv.statusApproval == "Disetujui" && !inv.statusPesanan.equals("Batal", ignoreCase = true)) {
                    item {
                        var kredit by remember(inv.id) { mutableStateOf(0.0) }
                        LaunchedEffect(inv.id, d.totalPaid) { kredit = viewModel.kreditReturCustomer(inv.customerId) }
                        if (kredit > 0.5) {
                            Card(
                                modifier = Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 4.dp),
                                shape = RoundedCornerShape(14.dp),
                                colors = CardDefaults.cardColors(containerColor = Color(0xFFECFDF5)),
                                border = androidx.compose.foundation.BorderStroke(1.dp, Color(0xFFA7F3D0))
                            ) {
                                Row(modifier = Modifier.padding(14.dp), verticalAlignment = Alignment.CenterVertically) {
                                    Column(modifier = Modifier.weight(1f)) {
                                        Text("Customer punya kredit retur", fontSize = 12.sp, color = Color(0xFF065F46))
                                        Text(Formatters.formatRupiah(kredit), fontSize = 15.sp, fontWeight = FontWeight.Bold, color = Color(0xFF065F46))
                                    }
                                    Button(
                                        onClick = {
                                            viewModel.pakaiKreditRetur(inv.id) { dipakai ->
                                                Toast.makeText(context, "Kredit ${Formatters.formatRupiah(dipakai)} dipotong ke tagihan ini", Toast.LENGTH_SHORT).show()
                                            }
                                        },
                                        colors = ButtonDefaults.buttonColors(containerColor = Color(0xFF059669))
                                    ) { Text("Pakai", color = Color.White) }
                                }
                            }
                        }
                    }
                }

                // 5.9 ONGKIR KIRIM PESANAN INI (kas keluar, ikut hitungan laba per pesanan)
                item {
                    var totalOngkir by remember(inv.id) { mutableStateOf(0.0) }
                    var ongkirKey by remember { mutableIntStateOf(0) }
                    var showOngkir by remember { mutableStateOf(false) }
                    LaunchedEffect(inv.id, ongkirKey) { totalOngkir = viewModel.totalOngkirPesanan(inv.id) }
                    Card(
                        modifier = Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 6.dp),
                        shape = RoundedCornerShape(14.dp),
                        colors = CardDefaults.cardColors(containerColor = cardBg),
                        border = androidx.compose.foundation.BorderStroke(1.dp, borderCol)
                    ) {
                        Row(modifier = Modifier.padding(14.dp), verticalAlignment = Alignment.CenterVertically) {
                            Column(modifier = Modifier.weight(1f)) {
                                Text("ONGKIR PENGIRIMAN", fontSize = 11.sp, fontWeight = FontWeight.Bold, color = textSecondary)
                                Text(Formatters.formatRupiah(totalOngkir), fontSize = 15.sp, fontWeight = FontWeight.Bold, color = textPrimary)
                            }
                            OutlinedButton(onClick = { showOngkir = true }, shape = RoundedCornerShape(8.dp)) {
                                Text("Catat Ongkir", fontSize = 12.sp, color = ApexRed)
                            }
                        }
                    }
                    if (showOngkir) {
                        var nominalStr by remember { mutableStateOf("") }
                        val rekeningOngkir = com.gudangku.admin.ui.screens.cashflow.rememberRekeningList()
                        val rekeningOngkirAwal = com.gudangku.admin.ui.screens.cashflow.rememberRekeningAwal(rekeningOngkir)
                        var rekOngkir by remember { mutableStateOf(rekeningOngkirAwal) }
                        AlertDialog(
                            onDismissRequest = { showOngkir = false },
                            title = { Text("Catat Ongkir Kirim", fontWeight = FontWeight.Bold, color = textPrimary) },
                            text = {
                                Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                                    OutlinedTextField(
                                        value = nominalStr,
                                        onValueChange = { nominalStr = Formatters.formatInputRibuan(it) },
                                        keyboardOptions = androidx.compose.foundation.text.KeyboardOptions(keyboardType = androidx.compose.ui.text.input.KeyboardType.Number),
                                        label = { Text("Ongkir (Rp)") },
                                        singleLine = true,
                                        modifier = Modifier.fillMaxWidth()
                                    )
                                    Text("Dibayar dari", fontSize = 12.sp, color = textSecondary)
                                    Row(modifier = Modifier.horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                                        rekeningOngkir.forEach { rek ->
                                            FilterChip(
                                                selected = rekOngkir == rek,
                                                onClick = { rekOngkir = rek },
                                                label = { Text(rek, fontSize = 12.sp) },
                                                colors = FilterChipDefaults.filterChipColors(selectedContainerColor = ApexRed, selectedLabelColor = Color.White)
                                            )
                                        }
                                    }
                                }
                            },
                            confirmButton = {
                                Button(
                                    onClick = {
                                        viewModel.catatOngkir(inv.id, Formatters.parseInputRibuan(nominalStr), rekOngkir) {
                                            showOngkir = false
                                            ongkirKey++
                                            Toast.makeText(context, "Ongkir dicatat di kas keluar", Toast.LENGTH_SHORT).show()
                                        }
                                    },
                                    enabled = Formatters.parseInputRibuan(nominalStr) > 0,
                                    colors = ButtonDefaults.buttonColors(containerColor = ApexRed)
                                ) { Text("Simpan", color = Color.White) }
                            },
                            dismissButton = { OutlinedButton(onClick = { showOngkir = false }) { Text("Batal") } }
                        )
                    }
                }

                // 6. RIWAYAT TRANSAKSI & BUKTI TRANSFER (AKUNTAN & SUPER ADMIN)
                item {
                    val hasProofs = d.payments.any { !it.buktiPath.isNullOrBlank() }
                    Column(modifier = Modifier.padding(horizontal = 16.dp, vertical = 6.dp)) {
                        Card(
                            modifier = Modifier.fillMaxWidth(),
                            shape = RoundedCornerShape(14.dp),
                            colors = CardDefaults.cardColors(containerColor = cardBg),
                            border = androidx.compose.foundation.BorderStroke(1.dp, borderCol)
                        ) {
                            Column(modifier = Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                                Row(
                                    modifier = Modifier.fillMaxWidth(),
                                    horizontalArrangement = Arrangement.SpaceBetween,
                                    verticalAlignment = Alignment.CenterVertically
                                ) {
                                    Row(verticalAlignment = Alignment.CenterVertically) {
                                        Icon(Icons.Default.ReceiptLong, contentDescription = null, tint = ApexRed, modifier = Modifier.size(18.dp))
                                        Spacer(modifier = Modifier.width(6.dp))
                                        Text(
                                            text = "BUKTI TRANSAKSI & PEMBAYARAN",
                                            fontSize = 11.sp,
                                            fontWeight = FontWeight.Bold,
                                            color = textPrimary
                                        )
                                    }
                                    Surface(
                                        shape = RoundedCornerShape(6.dp),
                                        color = if (hasProofs) Color(0xFFF0FDF4) else Color(0xFFF3F4F6)
                                    ) {
                                        Text(
                                            text = if (hasProofs) "Bukti Terlampir" else "Belum Ada Bukti",
                                            fontSize = 9.sp,
                                            fontWeight = FontWeight.Bold,
                                            color = if (hasProofs) Color(0xFF166534) else textSecondary,
                                            modifier = Modifier.padding(horizontal = 6.dp, vertical = 2.dp)
                                        )
                                    }
                                }

                                // List Pembayaran / DP / Angsuran / Pelunasan
                                if (d.payments.isNotEmpty()) {
                                    d.payments.forEachIndexed { idx, p ->
                                        Surface(
                                            shape = RoundedCornerShape(10.dp),
                                            color = subCardBg,
                                            border = androidx.compose.foundation.BorderStroke(1.dp, borderCol),
                                            modifier = Modifier.fillMaxWidth()
                                        ) {
                                            Row(
                                                modifier = Modifier.padding(10.dp),
                                                horizontalArrangement = Arrangement.SpaceBetween,
                                                verticalAlignment = Alignment.CenterVertically
                                            ) {
                                                Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.weight(1f)) {
                                                    if (!p.buktiPath.isNullOrBlank()) {
                                                        AsyncImage(
                                                            model = p.buktiPath,
                                                            contentDescription = "Bukti Pembayaran",
                                                            modifier = Modifier
                                                                .size(46.dp)
                                                                .clip(RoundedCornerShape(6.dp))
                                                                .clickable { selectedProofUrl = p.buktiPath },
                                                            contentScale = ContentScale.Crop
                                                        )
                                                    } else {
                                                        Box(
                                                            modifier = Modifier
                                                                .size(46.dp)
                                                                .clip(RoundedCornerShape(6.dp))
                                                                .background(ApexRed.copy(alpha = 0.1f)),
                                                            contentAlignment = Alignment.Center
                                                        ) {
                                                            Icon(Icons.Default.Receipt, contentDescription = null, tint = ApexRed, modifier = Modifier.size(20.dp))
                                                        }
                                                    }
                                                    Spacer(modifier = Modifier.width(10.dp))
                                                    Column {
                                                        val labelPembayaran = if (p.catatan?.contains("DP", ignoreCase = true) == true || idx == 0 && inv.downPayment > 0) "Uang Muka (DP)" else "Pembayaran #${idx + 1}"
                                                        Text("$labelPembayaran • ${p.metode}", fontSize = 12.sp, fontWeight = FontWeight.Bold, color = textPrimary)
                                                        Text(Formatters.formatRupiah(p.jumlah), fontSize = 11.sp, color = StitchTertiary, fontWeight = FontWeight.SemiBold)
                                                        Text("${p.tanggal}${if (!p.catatan.isNullOrBlank()) " • ${p.catatan}" else ""}", fontSize = 10.sp, color = textSecondary)
                                                    }
                                                }
                                                if (!p.buktiPath.isNullOrBlank()) {
                                                    OutlinedButton(
                                                        onClick = { selectedProofUrl = p.buktiPath },
                                                        shape = RoundedCornerShape(8.dp),
                                                        contentPadding = PaddingValues(horizontal = 10.dp, vertical = 4.dp),
                                                        modifier = Modifier.height(32.dp)
                                                    ) {
                                                        Icon(Icons.Default.Visibility, contentDescription = null, modifier = Modifier.size(13.dp))
                                                        Spacer(modifier = Modifier.width(4.dp))
                                                        Text("Lihat", fontSize = 11.sp)
                                                    }
                                                }
                                            }
                                        }
                                    }
                                } else {
                                    Text(
                                        text = "Belum ada transaksi pembayaran atau bukti transfer yang dicatat untuk invoice ini.",
                                        fontSize = 11.sp,
                                        color = textSecondary,
                                        modifier = Modifier.padding(vertical = 4.dp)
                                    )
                                }
                            }
                        }
                    }
                }
            }

            // PAYMENT RECORD DIALOG
            if (showPaymentDialog) {
                PaymentRecordDialog(
                    remainingAmount = d.remainingBalance,
                    paymentCount = d.payments.count { it.metode != com.gudangku.admin.data.repository.METODE_KREDIT_RETUR },
                    cardBg = cardBg,
                    textPrimary = textPrimary,
                    textSecondary = textSecondary,
                    borderCol = borderCol,
                    onDismiss = { showPaymentDialog = false },
                    onSave = { amount, date, method, note, proofPath ->
                        viewModel.recordPayment(
                            invoiceId = invoiceId,
                            amount = amount,
                            tanggal = date,
                            metode = method,
                            catatan = note,
                            buktiPath = proofPath,
                            onSuccess = {
                                showPaymentDialog = false
                                if (amount >= d.remainingBalance) {
                                    viewModel.updateOrderStatus(invoiceId, "Lunas")
                                    Toast.makeText(context, "Pelunasan berhasil dicatat. Status diubah ke Lunas.", Toast.LENGTH_SHORT).show()
                                } else {
                                    Toast.makeText(context, "Pembayaran berhasil dicatat.", Toast.LENGTH_SHORT).show()
                                }
                            }
                        )
                    }
                )
            }

            // CONFIRMATION DIALOG HAPUS INVOICE SELESAI
            if (showDeleteInvoiceDialog) {
                AlertDialog(
                    onDismissRequest = { showDeleteInvoiceDialog = false },
                    title = { Text("Hapus Invoice Selesai?", fontWeight = FontWeight.Bold, color = textPrimary) },
                    text = { Text("Invoice ${inv.nomorInvoice} telah berstatus selesai. Hapus invoice ini secara permanen dari sistem?", color = textSecondary) },
                    confirmButton = {
                        Button(
                            onClick = {
                                showDeleteInvoiceDialog = false
                                viewModel.deleteCompletedInvoice(inv.id) {
                                    Toast.makeText(context, "Invoice ${inv.nomorInvoice} berhasil dihapus.", Toast.LENGTH_SHORT).show()
                                    navController.popBackStack()
                                }
                            },
                            colors = ButtonDefaults.buttonColors(containerColor = ApexRed)
                        ) {
                            Text("Hapus Permanen", color = Color.White)
                        }
                    },
                    dismissButton = {
                        OutlinedButton(onClick = { showDeleteInvoiceDialog = false }) {
                            Text("Batal")
                        }
                    }
                )
            }

            // CONFIRMATION DIALOG BATALKAN PESANAN
            if (showCancelOrderDialog) {
                val netPaid = d.totalPaid
                // Refund dikirim lewat metode pembayaran terakhir customer (mis. "Transfer Bank BCA")
                val refundMetode = d.payments.lastOrNull { it.jumlah > 0 }?.metode ?: "Transfer Bank"
                // Produksi sudah mulai -> tanya apakah cup sudah disablon (tidak bisa kembali ke stok)
                var produksiDimulai by remember { mutableStateOf(false) }
                LaunchedEffect(inv.id) { produksiDimulai = viewModel.isProduksiDimulai(inv.id) }
                var sudahDisablon by remember { mutableStateOf(false) }
                val qtyCup = items.filterNot { it.itemType.equals("TUTUP", ignoreCase = true) }
                    .groupBy { it.kodeBarang }
                    .mapValues { e -> e.value.sumOf { it.qty } }
                val namaCup = items.associate { it.kodeBarang to it.namaBarang }
                val qtyInput = remember { mutableStateMapOf<String, String>() }
                val qtyDisablon = if (produksiDimulai && sudahDisablon) {
                    qtyCup.mapValues { (kode, qty) -> (qtyInput[kode]?.toIntOrNull() ?: qty).coerceIn(0, qty) }
                } else emptyMap()
                AlertDialog(
                    onDismissRequest = { showCancelOrderDialog = false },
                    icon = { Icon(Icons.Default.WarningAmber, contentDescription = null, tint = ApexRed, modifier = Modifier.size(32.dp)) },
                    title = { Text("Batalkan Pesanan #${inv.nomorInvoice}?", fontWeight = FontWeight.Bold, color = textPrimary) },
                    text = {
                        Column(
                            modifier = Modifier.verticalScroll(rememberScrollState()),
                            verticalArrangement = Arrangement.spacedBy(8.dp)
                        ) {
                            Text(
                                text = "Stok barang yang belum disablon dikembalikan ke gudang dan alokasi defisit produksi MTO dihapus." +
                                    (if (netPaid > 0.5) "\n\nCustomer sudah membayar ${Formatters.formatRupiah(netPaid)}. Refund sebesar itu akan dicatat sebagai kas KELUAR via $refundMetode sebelum pesanan dibatalkan." else "") +
                                    "\n\nTindakan ini tidak dapat diurungkan.",
                                fontSize = 13.sp,
                                color = textSecondary
                            )
                            if (produksiDimulai && qtyCup.isNotEmpty()) {
                                Text("Produksi pesanan ini sudah mulai. Cup sudah disablon?", fontSize = 13.sp, fontWeight = FontWeight.Bold, color = textPrimary)
                                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                                    FilterChip(selected = !sudahDisablon, onClick = { sudahDisablon = false }, label = { Text("Belum") })
                                    FilterChip(selected = sudahDisablon, onClick = { sudahDisablon = true }, label = { Text("Sudah disablon") })
                                }
                                if (sudahDisablon) {
                                    qtyCup.forEach { (kode, qty) ->
                                        OutlinedTextField(
                                            value = qtyInput[kode] ?: qty.toString(),
                                            onValueChange = { v -> qtyInput[kode] = v.filter { it.isDigit() }.take(9) },
                                            label = { Text("${namaCup[kode] ?: kode}: sudah disablon (maks ${Formatters.formatNumber(qty)} pcs)", fontSize = 11.sp) },
                                            singleLine = true,
                                            keyboardOptions = androidx.compose.foundation.text.KeyboardOptions(keyboardType = androidx.compose.ui.text.input.KeyboardType.Number),
                                            modifier = Modifier.fillMaxWidth()
                                        )
                                    }
                                    Text(
                                        "Cup yang sudah disablon tidak kembali ke stok. Modalnya dicatat sebagai kerugian (Scrap) di laporan laba.",
                                        fontSize = 11.sp,
                                        color = ApexRed
                                    )
                                }
                            }
                        }
                    },
                    confirmButton = {
                        Button(
                            onClick = {
                                showCancelOrderDialog = false
                                val onDone = {
                                    Toast.makeText(context, "Pesanan #${inv.nomorInvoice} dibatalkan." + if (qtyDisablon.values.sum() > 0) " ${Formatters.formatNumber(qtyDisablon.values.sum())} pcs disablon dicatat sebagai Scrap." else " Stok dikembalikan ke gudang.", Toast.LENGTH_LONG).show()
                                }
                                if (netPaid > 0.5) {
                                    viewModel.refundAndCancelInvoice(
                                        invoiceId = inv.id,
                                        jumlah = netPaid,
                                        metode = refundMetode,
                                        sumberDana = refundMetode.removePrefix("Transfer Bank").trim().ifBlank { null },
                                        qtyDisablon = qtyDisablon,
                                        onSuccess = onDone
                                    )
                                } else {
                                    viewModel.cancelInvoice(inv.id, qtyDisablon, onDone)
                                }
                            },
                            colors = ButtonDefaults.buttonColors(containerColor = ApexRed)
                        ) {
                            Text(if (netPaid > 0.5) "Refund & Batalkan" else "Ya, Batalkan Pesanan", color = Color.White)
                        }
                    },
                    dismissButton = {
                        OutlinedButton(onClick = { showCancelOrderDialog = false }) {
                            Text("Kembali")
                        }
                    }
                )
            }

            // CONFIRMATION DIALOG TANDAI SELESAI
            if (showMarkCompletedDialog) {
                AlertDialog(
                    onDismissRequest = { showMarkCompletedDialog = false },
                    icon = { Icon(Icons.Default.CheckCircle, contentDescription = null, tint = Color(0xFF059669), modifier = Modifier.size(32.dp)) },
                    title = { Text("Tandai Pesanan Selesai?", fontWeight = FontWeight.Bold, color = textPrimary) },
                    text = {
                        Text(
                            text = if (d.remainingBalance > 0)
                                "Pesanan #${inv.nomorInvoice} akan ditandai selesai/diterima pelanggan. Perhatian: Masih ada sisa tagihan sebesar ${Formatters.formatRupiah(d.remainingBalance)}. Pelunasan dapat dicatat sekarang atau setelahnya."
                            else
                                "Konfirmasi bahwa pesanan #${inv.nomorInvoice} telah sampai dan diterima dengan baik oleh pelanggan?",
                            fontSize = 13.sp,
                            color = textSecondary
                        )
                    },
                    confirmButton = {
                        Button(
                            onClick = {
                                showMarkCompletedDialog = false
                                viewModel.updateOrderStatus(inv.id, "Selesai")
                                Toast.makeText(context, "Pesanan #${inv.nomorInvoice} ditandai Selesai.", Toast.LENGTH_SHORT).show()
                            },
                            colors = ButtonDefaults.buttonColors(containerColor = Color(0xFF059669))
                        ) {
                            Text("Konfirmasi Selesai", color = Color.White)
                        }
                    },
                    dismissButton = {
                        OutlinedButton(onClick = { showMarkCompletedDialog = false }) {
                            Text("Batal")
                        }
                    }
                )
            }

            // FULLSCREEN IMAGE PROOF VIEWER DIALOG
            if (selectedProofUrl != null) {
                com.gudangku.admin.ui.components.FullScreenImageViewer(
                    model = com.gudangku.admin.ui.components.resolveImageModel(selectedProofUrl),
                    title = "Foto Bukti Transaksi",
                    onDismiss = { selectedProofUrl = null }
                )
            }

            // EDIT DEADLINE DIALOG
            // Field ketik manual sudah diganti dengan field yang membuka kalender
            // (DatePicker) saat ditekan, dan tombol "Batal" sekarang solid abu-abu
            // muda dengan teks gelap supaya selalu terlihat jelas di atas card putih.
            if (showEditDeadlineDialog) {
                var newDeadline by remember { mutableStateOf(inv.deadlineTanggal ?: "") }
                var showDatePicker by remember { mutableStateOf(false) }
                val datePickerState = rememberDatePickerState(
                    initialSelectedDateMillis = parseDeadlineToMillis(inv.deadlineTanggal) ?: System.currentTimeMillis()
                )

                Dialog(onDismissRequest = { showEditDeadlineDialog = false }) {
                    Card(
                        modifier = Modifier
                            .fillMaxWidth()
                            .padding(8.dp),
                        shape = RoundedCornerShape(14.dp),
                        colors = CardDefaults.cardColors(containerColor = cardBg)
                    ) {
                        Column(modifier = Modifier.padding(18.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
                            Text("Ubah Tenggat Pengiriman", fontWeight = FontWeight.Bold, fontSize = 15.sp, color = textPrimary)

                            Text(
                                text = "Tanggal pengiriman",
                                fontSize = 11.sp,
                                color = textSecondary
                            )

                            // Field tanggal — tidak bisa diketik, tekan untuk buka kalender
                            Row(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .clip(RoundedCornerShape(10.dp))
                                    .border(1.dp, if (newDeadline.isBlank()) borderCol else ApexRed, RoundedCornerShape(10.dp))
                                    .clickable { showDatePicker = true }
                                    .padding(horizontal = 14.dp, vertical = 12.dp),
                                horizontalArrangement = Arrangement.SpaceBetween,
                                verticalAlignment = Alignment.CenterVertically
                            ) {
                                Text(
                                    text = if (newDeadline.isBlank()) "Pilih tanggal" else newDeadline,
                                    fontSize = 14.sp,
                                    fontWeight = FontWeight.Bold,
                                    color = if (newDeadline.isBlank()) textTertiary else textPrimary
                                )
                                Icon(
                                    Icons.Default.CalendarMonth,
                                    contentDescription = "Pilih tanggal",
                                    tint = ApexRed,
                                    modifier = Modifier.size(20.dp)
                                )
                            }

                            Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                                Button(
                                    onClick = { showEditDeadlineDialog = false },
                                    modifier = Modifier.weight(1f),
                                    shape = RoundedCornerShape(10.dp),
                                    colors = ButtonDefaults.buttonColors(
                                        containerColor = Color(0xFFF1EFE8),
                                        contentColor = textPrimary
                                    )
                                ) {
                                    Text("Batal", fontWeight = FontWeight.Medium)
                                }
                                Button(
                                    onClick = {
                                        if (newDeadline.isNotBlank()) {
                                            viewModel.updateDeadline(inv.id, newDeadline.trim())
                                        }
                                        showEditDeadlineDialog = false
                                    },
                                    modifier = Modifier.weight(1f),
                                    shape = RoundedCornerShape(10.dp),
                                    colors = ButtonDefaults.buttonColors(containerColor = ApexRed)
                                ) {
                                    Text("Simpan", color = Color.White, fontWeight = FontWeight.Medium)
                                }
                            }
                        }
                    }
                }

                if (showDatePicker) {
                    DatePickerDialog(
                        onDismissRequest = { showDatePicker = false },
                        confirmButton = {
                            TextButton(
                                onClick = {
                                    newDeadline = formatMillisToDeadline(datePickerState.selectedDateMillis)
                                    showDatePicker = false
                                }
                            ) {
                                Text("Pilih", color = ApexRed, fontWeight = FontWeight.Bold)
                            }
                        },
                        dismissButton = {
                            TextButton(onClick = { showDatePicker = false }) {
                                Text("Batal", color = textSecondary)
                            }
                        },
                        colors = DatePickerDefaults.colors(containerColor = cardBg)
                    ) {
                        DatePicker(
                            state = datePickerState,
                            colors = DatePickerDefaults.colors(
                                containerColor = cardBg,
                                selectedDayContainerColor = ApexRed,
                                selectedDayContentColor = Color.White,
                                todayDateBorderColor = ApexRed,
                                todayContentColor = ApexRed
                            )
                        )
                    }
                }
            }
        }
    }
}

@Composable
fun OrderDetailRow(label: String, value: String, valueColor: Color, isBold: Boolean = false) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .padding(vertical = 3.dp),
        horizontalArrangement = Arrangement.SpaceBetween,
        verticalAlignment = Alignment.CenterVertically
    ) {
        Text(text = label, fontSize = 11.sp, color = Color(0xFF2C2C2A))
        Text(
            text = value,
            fontSize = 12.sp,
            fontWeight = if (isBold) FontWeight.Bold else FontWeight.Medium,
            color = valueColor
        )
    }
}

// Format tanggal yang dipakai di seluruh layar ini: "dd/MM/yyyy"
private fun deadlineDateFormat(): SimpleDateFormat {
    val sdf = SimpleDateFormat("dd/MM/yyyy", Locale("id", "ID"))
    sdf.timeZone = TimeZone.getTimeZone("UTC")
    return sdf
}

// Ubah string "dd/MM/yyyy" (kalau ada) jadi epoch millis untuk pre-select DatePicker
private fun parseDeadlineToMillis(dateStr: String?): Long? {
    if (dateStr.isNullOrBlank()) return null
    return try {
        deadlineDateFormat().parse(dateStr)?.time
    } catch (e: Exception) {
        null
    }
}

// Ubah epoch millis hasil pilihan DatePicker jadi string "dd/MM/yyyy"
private fun formatMillisToDeadline(millis: Long?): String {
    if (millis == null) return ""
    return deadlineDateFormat().format(Date(millis))
}

/*
 * PaymentRecordDialog — sebelumnya hardcode containerColor = CardDark dan
 * color = TextPrimary (token dark theme), makanya dialog ini selalu gelap
 * walau layar lain sudah light. Sekarang menerima warna dari pemanggil
 * (OrderDetailScreen) supaya konsisten satu template.
 */
@Composable
fun PaymentRecordDialog(
    remainingAmount: Double,
    cardBg: Color,
    textPrimary: Color,
    textSecondary: Color,
    borderCol: Color,
    onDismiss: () -> Unit,
    paymentCount: Int = 0,
    onSave: (Double, String, String, String?, String?) -> Unit
) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var amountStr by remember { mutableStateOf(Formatters.formatInputRibuan(remainingAmount.toLong().toString())) }
    var tanggalStr by remember { mutableStateOf(Formatters.getCurrentDateStr()) }
    val calendar = remember { java.util.Calendar.getInstance() }
    val datePickerDialog = remember {
        android.app.DatePickerDialog(
            context,
            { _, year, month, dayOfMonth ->
                val cal = java.util.Calendar.getInstance().apply { set(year, month, dayOfMonth) }
                val sdf = java.text.SimpleDateFormat("yyyy-MM-dd", java.util.Locale.getDefault())
                tanggalStr = sdf.format(cal.time)
            },
            calendar.get(java.util.Calendar.YEAR),
            calendar.get(java.util.Calendar.MONTH),
            calendar.get(java.util.Calendar.DAY_OF_MONTH)
        )
    }
    val rekeningList = com.gudangku.admin.ui.screens.cashflow.rememberRekeningList()
    val rekeningAwal = com.gudangku.admin.ui.screens.cashflow.rememberRekeningAwal(rekeningList)
    var rekening by remember { mutableStateOf(rekeningAwal) }
    val metodeStr = if (com.gudangku.admin.ui.screens.cashflow.isRekeningTunai(rekening)) "Kas Tunai" else "Transfer Bank $rekening"
    val slotKe = paymentCount + 1
    val slotTerakhir = slotKe >= com.gudangku.admin.data.repository.MAKS_PEMBAYARAN_INVOICE
    var catatanStr by remember { mutableStateOf(if (remainingAmount <= 0) "Pelunasan" else "Pelunasan") }
    var proofUri by remember { mutableStateOf<Uri?>(null) }

    val photoLauncher = rememberLauncherForActivityResult(
        contract = ActivityResultContracts.PickVisualMedia()
    ) { uri: Uri? ->
        proofUri = uri
    }

    val fieldColors = OutlinedTextFieldDefaults.colors(
        focusedBorderColor = ApexRed,
        unfocusedBorderColor = borderCol,
        focusedTextColor = textPrimary,
        unfocusedTextColor = textPrimary,
        focusedLabelColor = ApexRed,
        unfocusedLabelColor = textSecondary
    )

    val currentAmt = Formatters.parseInputRibuan(amountStr)

    // Baca bukti transfer (OCR offline): nominal & bank, dipakai sebagai saran, admin tetap yang memutuskan
    var ocrNominal by remember { mutableStateOf<Double?>(null) }
    LaunchedEffect(proofUri) {
        ocrNominal = null
        val uri = proofUri ?: return@LaunchedEffect
        val hasil = com.gudangku.admin.utils.OcrReceiptHelper.parseReceiptImage(context, uri)
        ocrNominal = hasil.nominal
        hasil.bankName?.let { bank -> rekeningList.firstOrNull { bank.contains(it, ignoreCase = true) }?.let { rekening = it } }
    }
    // Transfer wajib bukti, tunai tidak
    val isPelunasan = metodeStr.startsWith("Transfer")

    Dialog(onDismissRequest = onDismiss) {
        Card(
            modifier = Modifier
                .fillMaxWidth()
                .padding(8.dp),
            shape = RoundedCornerShape(14.dp),
            colors = CardDefaults.cardColors(containerColor = cardBg)
        ) {
            Column(modifier = Modifier.padding(18.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                Text(
                    "Catat Pembayaran Masuk",
                    style = MaterialTheme.typography.titleMedium.copy(fontWeight = FontWeight.Bold, color = textPrimary)
                )
                Text(
                    text = "Pembayaran ke-$slotKe dari ${com.gudangku.admin.data.repository.MAKS_PEMBAYARAN_INVOICE}" +
                        if (slotTerakhir) " · wajib melunasi sisa" else "",
                    fontSize = 12.sp,
                    color = if (slotTerakhir) ApexRed else textSecondary
                )

                OutlinedTextField(
                    value = amountStr,
                    onValueChange = { amountStr = Formatters.formatInputRibuan(it) },
                    keyboardOptions = androidx.compose.foundation.text.KeyboardOptions(keyboardType = androidx.compose.ui.text.input.KeyboardType.Number),
                    label = { Text("Jumlah Uang Masuk (Rp)") },
                    modifier = Modifier.fillMaxWidth(),
                    colors = fieldColors
                )

                if (remainingAmount > 0) {
                    TextButton(
                        onClick = {
                            amountStr = Formatters.formatInputRibuan(remainingAmount.toLong().toString())
                            catatanStr = "Pelunasan"
                        },
                        contentPadding = PaddingValues(0.dp)
                    ) {
                        Text("Isi Sisa Tagihan Penuh (${Formatters.formatRupiah(remainingAmount)})", color = StitchTertiary, fontSize = 12.sp)
                    }
                }

                Box(modifier = Modifier.fillMaxWidth()) {
                    OutlinedTextField(
                        value = tanggalStr,
                        onValueChange = {},
                        readOnly = true,
                        label = { Text("Tanggal Bayar") },
                        leadingIcon = { Icon(Icons.Default.CalendarToday, contentDescription = null, tint = ApexRed, modifier = Modifier.size(16.dp)) },
                        trailingIcon = {
                            IconButton(onClick = { datePickerDialog.show() }) {
                                Icon(Icons.Default.DateRange, contentDescription = "Pilih Tanggal", tint = ApexRed)
                            }
                        },
                        modifier = Modifier.fillMaxWidth(),
                        colors = fieldColors
                    )
                    Box(
                        modifier = Modifier
                            .matchParentSize()
                            .clickable { datePickerDialog.show() }
                    )
                }

                Text("Masuk ke", fontSize = 12.sp, fontWeight = FontWeight.Medium, color = textSecondary)
                Row(
                    modifier = Modifier.horizontalScroll(rememberScrollState()),
                    horizontalArrangement = Arrangement.spacedBy(6.dp)
                ) {
                    rekeningList.forEach { rek ->
                        val isSel = rekening == rek
                        Surface(
                            shape = RoundedCornerShape(12.dp),
                            color = if (isSel) ApexRed else cardBg,
                            border = if (isSel) null else androidx.compose.foundation.BorderStroke(1.dp, borderCol),
                            modifier = Modifier.clickable { rekening = rek }
                        ) {
                            Text(
                                rek,
                                fontSize = 12.sp,
                                fontWeight = if (isSel) FontWeight.Bold else FontWeight.Normal,
                                color = if (isSel) Color.White else textPrimary,
                                modifier = Modifier.padding(horizontal = 10.dp, vertical = 6.dp)
                            )
                        }
                    }
                }

                OutlinedTextField(
                    value = catatanStr,
                    onValueChange = { catatanStr = it },
                    label = { Text("Keterangan (DP / Pelunasan / Cicilan)") },
                    modifier = Modifier.fillMaxWidth(),
                    colors = fieldColors
                )

                // UPLOAD BUKTI TRANSAKSI (WAJIB JIKA STATUS JADI LUNAS / PELUNASAN)
                Surface(
                    shape = RoundedCornerShape(12.dp),
                    color = if (proofUri != null) Color(0xFFECFDF5) else if (isPelunasan) Color(0xFFFFFBEB) else SurfaceContainerLow,
                    border = androidx.compose.foundation.BorderStroke(1.dp, if (proofUri != null) Color(0xFF10B981) else if (isPelunasan) Color(0xFFF59E0B) else borderCol),
                    modifier = Modifier.fillMaxWidth()
                ) {
                    Column(modifier = Modifier.padding(12.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            horizontalArrangement = Arrangement.SpaceBetween,
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Row(
                                modifier = Modifier.weight(1f),
                                verticalAlignment = Alignment.CenterVertically
                            ) {
                                Icon(
                                    imageVector = if (proofUri != null) Icons.Default.CheckCircle else Icons.Default.Receipt,
                                    contentDescription = null,
                                    tint = if (proofUri != null) Color(0xFF047857) else if (isPelunasan) Color(0xFFB45309) else textSecondary,
                                    modifier = Modifier.size(20.dp)
                                )
                                Spacer(modifier = Modifier.width(8.dp))
                                Column {
                                    Text(
                                        text = if (proofUri != null) "Bukti Terlampir" else if (isPelunasan) "Bukti Transfer (Wajib)" else "Lampiran Bukti (Opsional)",
                                        fontSize = 11.sp,
                                        fontWeight = FontWeight.Bold,
                                        color = if (proofUri != null) Color(0xFF047857) else if (isPelunasan) Color(0xFFB45309) else textPrimary
                                    )
                                    Text(
                                        text = if (proofUri != null) "Foto tersimpan di memori internal" else "Foto struk transfer / nota",
                                        fontSize = 10.sp,
                                        color = textSecondary
                                    )
                                }
                            }

                            Spacer(modifier = Modifier.width(8.dp))

                            OutlinedButton(
                                onClick = {
                                    photoLauncher.launch(PickVisualMediaRequest(ActivityResultContracts.PickVisualMedia.ImageOnly))
                                },
                                shape = RoundedCornerShape(8.dp),
                                contentPadding = PaddingValues(horizontal = 12.dp, vertical = 6.dp),
                                modifier = Modifier.height(36.dp)
                            ) {
                                Icon(Icons.Default.PhotoCamera, contentDescription = null, modifier = Modifier.size(14.dp))
                                Spacer(modifier = Modifier.width(4.dp))
                                Text(
                                    text = if (proofUri != null) "Ganti" else "Pilih Foto",
                                    fontSize = 11.sp,
                                    fontWeight = FontWeight.SemiBold
                                )
                            }
                        }

                        if (proofUri != null) {
                            Surface(
                                shape = RoundedCornerShape(8.dp),
                                color = cardBg,
                                border = androidx.compose.foundation.BorderStroke(1.dp, borderCol),
                                modifier = Modifier.fillMaxWidth()
                            ) {
                                Row(
                                    modifier = Modifier
                                        .fillMaxWidth()
                                        .padding(horizontal = 10.dp, vertical = 8.dp),
                                    horizontalArrangement = Arrangement.SpaceBetween,
                                    verticalAlignment = Alignment.CenterVertically
                                ) {
                                    Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.weight(1f)) {
                                        AsyncImage(
                                            model = proofUri,
                                            contentDescription = "Bukti",
                                            modifier = Modifier
                                                .size(36.dp)
                                                .clip(RoundedCornerShape(6.dp))
                                                .border(1.dp, borderCol, RoundedCornerShape(6.dp)),
                                            contentScale = ContentScale.Crop
                                        )
                                        Spacer(modifier = Modifier.width(8.dp))
                                        Text(
                                            text = proofUri?.lastPathSegment ?: "bukti_transaksi.jpg",
                                            fontSize = 11.sp,
                                            maxLines = 1,
                                            overflow = TextOverflow.Ellipsis,
                                            color = textPrimary
                                        )
                                    }
                                    IconButton(
                                        onClick = { proofUri = null },
                                        modifier = Modifier.size(28.dp)
                                    ) {
                                        Icon(Icons.Default.Close, contentDescription = "Hapus", tint = ApexRed, modifier = Modifier.size(16.dp))
                                    }
                                }
                            }
                        }
                    }
                }

                ocrNominal?.let { terbaca ->
                    val cocok = kotlin.math.abs(terbaca - currentAmt) < 1.0
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Text(
                            text = if (cocok) "✓ Nominal di bukti cocok: ${Formatters.formatRupiah(terbaca)}"
                            else "Terbaca di bukti: ${Formatters.formatRupiah(terbaca)} (beda dengan jumlah)",
                            fontSize = 11.sp,
                            color = if (cocok) Color(0xFF059669) else Color(0xFFB45309),
                            modifier = Modifier.weight(1f)
                        )
                        if (!cocok) {
                            TextButton(onClick = { amountStr = Formatters.formatInputRibuan(terbaca.toLong().toString()) }) {
                                Text("Pakai", fontSize = 11.sp, color = ApexRed)
                            }
                        }
                    }
                }

                Spacer(modifier = Modifier.height(6.dp))

                Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    OutlinedButton(
                        onClick = onDismiss,
                        modifier = Modifier.weight(1f),
                        border = androidx.compose.foundation.BorderStroke(1.dp, borderCol),
                        colors = ButtonDefaults.outlinedButtonColors(contentColor = textPrimary)
                    ) {
                        Text("Batal")
                    }
                    Button(
                        onClick = {
                            val amt = Formatters.parseInputRibuan(amountStr)
                            if (amt <= 0) {
                                Toast.makeText(context, "Jumlah uang harus lebih besar dari 0!", Toast.LENGTH_SHORT).show()
                                return@Button
                            }
                            if (isPelunasan && proofUri == null) {
                                Toast.makeText(context, "Pembayaran transfer wajib melampirkan foto bukti transfer!", Toast.LENGTH_SHORT).show()
                                return@Button
                            }
                            if (slotTerakhir && amt < remainingAmount - 0.5) {
                                Toast.makeText(context, "Pembayaran ke-$slotKe harus melunasi sisa ${Formatters.formatRupiah(remainingAmount)}", Toast.LENGTH_SHORT).show()
                                return@Button
                            }
                            scope.launch {
                                val persistentProofPath = if (proofUri != null) {
                                    val saved = com.gudangku.admin.utils.StorageHelper.saveAndUploadImage(context, proofUri!!, "payments", "proof")
                                    if (saved == null) {
                                        Toast.makeText(context, "Gagal menyimpan foto bukti transaksi!", Toast.LENGTH_SHORT).show()
                                        return@launch
                                    }
                                    saved
                                } else null
                                com.gudangku.admin.ui.screens.cashflow.simpanRekeningTerakhir(context, rekening)
                                onSave(amt, tanggalStr, metodeStr, catatanStr.ifBlank { null }, persistentProofPath)
                            }
                        },
                        modifier = Modifier.weight(1f),
                        colors = ButtonDefaults.buttonColors(containerColor = ApexRed)
                    ) {
                        Text("Simpan Kas", color = Color.White)
                    }
                }
            }
        }
    }
}