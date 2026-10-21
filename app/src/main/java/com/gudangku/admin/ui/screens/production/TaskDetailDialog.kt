package com.gudangku.admin.ui.screens.production

import android.widget.Toast
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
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
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import androidx.compose.ui.layout.ContentScale
import coil.compose.AsyncImage
import com.gudangku.admin.data.local.entities.ProductionTaskEntity
import com.gudangku.admin.ui.theme.*
import com.gudangku.admin.utils.Formatters

val ProductionTaskEntity.invoiceNomor: String?
    get() {
        if (catatan?.contains("INV") == true) {
            val match = Regex("""INV[^\s,]+""").find(catatan)
            if (match != null) return match.value
        }
        return null
    }

val ProductionTaskEntity.customerNama: String?
    get() = null

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun TaskDetailDialog(
    task: ProductionTaskEntity,
    onDismiss: () -> Unit,
    onStatusChange: (newStatus: String, catatan: String?) -> Unit,
    onDelete: () -> Unit,
    onNavigateToInvoice: ((invoiceNo: String) -> Unit)? = null,
    onRequestCompleteWithPhoto: ((ProductionTaskEntity) -> Unit)? = null,
    onPreviewPhoto: ((String) -> Unit)? = null,
    alasanKendalaList: List<String> = emptyList(),
    sisaSablon: Int = 0,
    onToggleLogo: ((Boolean) -> Unit)? = null,
    onPakaiSisa: ((Int) -> Unit)? = null
) {
    val context = LocalContext.current
    val isDark = MaterialTheme.colorScheme.background.red < 0.5f

    val cardBg = if (isDark) CardDark else Color.White
    val subCardBg = if (isDark) CardDarkElevated else SurfaceContainerLow
    val borderCol = if (isDark) BorderDark else BorderLight
    val textPrimary = MaterialTheme.colorScheme.onBackground
    val textSecondary = if (isDark) TextSecondary else TextSecondaryLight

    var showStatusModal by remember { mutableStateOf(false) }

    Dialog(
        onDismissRequest = onDismiss,
        properties = DialogProperties(usePlatformDefaultWidth = false)
    ) {
        Surface(
            modifier = Modifier.fillMaxSize(),
            color = MaterialTheme.colorScheme.background
        ) {
            Scaffold(
                topBar = {
                    Surface(
                        color = cardBg,
                        shadowElevation = 2.dp
                    ) {
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .padding(horizontal = 16.dp, vertical = 12.dp),
                            horizontalArrangement = Arrangement.SpaceBetween,
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.weight(1f)) {
                                IconButton(onClick = onDismiss) {
                                    Icon(Icons.Default.ArrowBack, contentDescription = "Kembali", tint = textPrimary)
                                }
                                Spacer(modifier = Modifier.width(4.dp))
                                Column {
                                    Text(
                                        text = "Detail Task Produksi",
                                        fontWeight = FontWeight.Bold,
                                        fontSize = 16.sp,
                                        color = textPrimary,
                                        maxLines = 1,
                                        overflow = TextOverflow.Ellipsis
                                    )
                                    Text(
                                        text = "IndoPack Lestari",
                                        fontSize = 11.sp,
                                        color = textSecondary
                                    )
                                }
                            }

                            Row(verticalAlignment = Alignment.CenterVertically) {
                                IconButton(
                                    onClick = {
                                        onDelete()
                                        onDismiss()
                                    }
                                ) {
                                    Icon(Icons.Default.DeleteOutline, contentDescription = "Hapus", tint = ApexRed)
                                }
                                Surface(
                                    shape = CircleShape,
                                    color = ApexRed,
                                    modifier = Modifier.size(32.dp)
                                ) {
                                    Box(contentAlignment = Alignment.Center) {
                                        Icon(Icons.Default.Person, contentDescription = null, tint = Color.White, modifier = Modifier.size(18.dp))
                                    }
                                }
                            }
                        }
                    }
                },
                bottomBar = {
                    Surface(
                        color = cardBg,
                        shadowElevation = 8.dp
                    ) {
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .padding(16.dp),
                            horizontalArrangement = Arrangement.spacedBy(10.dp),
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            OutlinedButton(
                                onClick = { showStatusModal = true },
                                shape = RoundedCornerShape(12.dp),
                                modifier = Modifier.weight(1f).height(48.dp)
                            ) {
                                Text("Ubah Status", fontWeight = FontWeight.Bold, fontSize = 13.sp, color = textPrimary)
                            }

                            Button(
                                onClick = {
                                    if (onRequestCompleteWithPhoto != null) {
                                        onRequestCompleteWithPhoto(task)
                                        onDismiss()
                                    } else {
                                        onStatusChange("Selesai", null)
                                        Toast.makeText(context, "Task berhasil ditandai selesai!", Toast.LENGTH_SHORT).show()
                                        onDismiss()
                                    }
                                },
                                colors = ButtonDefaults.buttonColors(containerColor = StitchTertiaryDark, contentColor = Color.White),
                                shape = RoundedCornerShape(12.dp),
                                modifier = Modifier.weight(1.5f).height(48.dp)
                            ) {
                                Icon(Icons.Default.CheckCircle, contentDescription = null, modifier = Modifier.size(18.dp))
                                Spacer(modifier = Modifier.width(6.dp))
                                Text("Tandai Selesai", fontWeight = FontWeight.Bold, fontSize = 13.sp)
                            }
                        }
                    }
                }
            ) { innerPadding ->
                Column(
                    modifier = Modifier
                        .fillMaxSize()
                        .padding(innerPadding)
                        .verticalScroll(rememberScrollState())
                        .padding(16.dp),
                    verticalArrangement = Arrangement.spacedBy(14.dp)
                ) {
                    // Top Auxiliary Action Strip
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.SpaceBetween,
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Box(modifier = Modifier.size(8.dp).background(ApexRed, CircleShape))
                            Spacer(modifier = Modifier.width(6.dp))
                            Text(
                                text = "LINE PRODUKSI #01",
                                fontSize = 10.sp,
                                fontWeight = FontWeight.Bold,
                                color = textSecondary,
                                letterSpacing = 0.5.sp
                            )
                        }

                        Surface(
                            shape = RoundedCornerShape(10.dp),
                            color = subCardBg
                        ) {
                            Text(
                                text = "ID: ${task.id.takeLast(8)}",
                                fontSize = 9.sp,
                                fontFamily = FontFamily.Monospace,
                                color = textSecondary,
                                modifier = Modifier.padding(horizontal = 6.dp, vertical = 3.dp)
                            )
                        }
                    }

                    // 1. Main Status & Urgency Card (Stitch Parity)
                    Card(
                        colors = CardDefaults.cardColors(containerColor = cardBg),
                        shape = RoundedCornerShape(16.dp),
                        border = CardDefaults.outlinedCardBorder().copy(brush = androidx.compose.ui.graphics.SolidColor(borderCol)),
                        modifier = Modifier.fillMaxWidth()
                    ) {
                        Column(modifier = Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                            // Badges Row
                            Row(
                                modifier = Modifier.fillMaxWidth(),
                                horizontalArrangement = Arrangement.SpaceBetween,
                                verticalAlignment = Alignment.CenterVertically
                            ) {
                                Row(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically) {
                                    if (task.urgency.equals("Urgent", ignoreCase = true)) {
                                        Surface(shape = RoundedCornerShape(12.dp), color = ApexRedContainer) {
                                            Row(modifier = Modifier.padding(horizontal = 8.dp, vertical = 3.dp), verticalAlignment = Alignment.CenterVertically) {
                                                Icon(Icons.Default.Whatshot, contentDescription = null, tint = ApexRedDark, modifier = Modifier.size(13.dp))
                                                Spacer(modifier = Modifier.width(3.dp))
                                                Text("URGENT", fontSize = 10.sp, fontWeight = FontWeight.Bold, color = ApexRedDark)
                                            }
                                        }
                                    } else {
                                        Surface(shape = RoundedCornerShape(12.dp), color = subCardBg) {
                                            Text(task.urgency, fontSize = 10.sp, fontWeight = FontWeight.Bold, color = textPrimary, modifier = Modifier.padding(horizontal = 8.dp, vertical = 3.dp))
                                        }
                                    }
                                }

                                val statusBg = when (task.status.lowercase()) {
                                    "selesai" -> StitchTertiaryContainer
                                    "proses" -> ApexRedContainer
                                    else -> subCardBg
                                }
                                val statusText = when (task.status.lowercase()) {
                                    "selesai" -> StitchTertiaryDark
                                    "proses" -> ApexRedDark
                                    else -> textPrimary
                                }
                                Surface(shape = RoundedCornerShape(12.dp), color = statusBg) {
                                    Text(task.status, fontSize = 10.sp, fontWeight = FontWeight.Bold, color = statusText, modifier = Modifier.padding(horizontal = 8.dp, vertical = 3.dp))
                                }
                            }

                            // Task Title & Subtitle
                            Text(
                                text = task.namaBarang,
                                fontSize = 17.sp,
                                fontWeight = FontWeight.Bold,
                                color = textPrimary,
                                lineHeight = 22.sp
                            )
                            Text(
                                text = "Spesifikasi: ${task.kodeBarang} • Qty Target: ${Formatters.formatNumber(task.qtyTarget)} PCS",
                                fontSize = 11.sp,
                                color = textSecondary
                            )

                            // Target Deadline Metric Pill
                            Surface(
                                shape = RoundedCornerShape(10.dp),
                                color = subCardBg
                            ) {
                                Row(
                                    modifier = Modifier
                                        .fillMaxWidth()
                                        .padding(10.dp),
                                    horizontalArrangement = Arrangement.SpaceBetween,
                                    verticalAlignment = Alignment.CenterVertically
                                ) {
                                    Row(verticalAlignment = Alignment.CenterVertically) {
                                        Surface(shape = RoundedCornerShape(8.dp), color = ApexRedContainer, modifier = Modifier.size(32.dp)) {
                                            Box(contentAlignment = Alignment.Center) {
                                                Icon(Icons.Default.Alarm, contentDescription = null, tint = ApexRedDark, modifier = Modifier.size(18.dp))
                                            }
                                        }
                                        Spacer(modifier = Modifier.width(8.dp))
                                        Column {
                                            Text("Batas Target Deadline", fontSize = 9.sp, color = textSecondary)
                                            Text("${task.deadlineTanggal}, ${task.deadlineJam} WIB", fontSize = 12.sp, fontWeight = FontWeight.Bold, color = textPrimary)
                                        }
                                    }

                                    Surface(shape = RoundedCornerShape(8.dp), color = ApexRedContainer) {
                                        Text(
                                            text = "Prioritas Tinggi",
                                            fontSize = 9.sp,
                                            fontWeight = FontWeight.Bold,
                                            color = ApexRedDark,
                                            modifier = Modifier.padding(horizontal = 6.dp, vertical = 3.dp)
                                        )
                                    }
                                }
                            }
                        }
                    }

                    // 2. Section Khusus Asal Task: Make-to-Order (Stitch Parity)
                    // 2. Pesanan / Faktur Terkait
                    if (task.invoiceNomor != null) {
                        Card(
                            colors = CardDefaults.cardColors(containerColor = cardBg),
                            shape = RoundedCornerShape(16.dp),
                            border = CardDefaults.outlinedCardBorder().copy(brush = androidx.compose.ui.graphics.SolidColor(borderCol)),
                            modifier = Modifier.fillMaxWidth()
                        ) {
                            Column(modifier = Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                                Row(
                                    modifier = Modifier.fillMaxWidth(),
                                    horizontalArrangement = Arrangement.SpaceBetween,
                                    verticalAlignment = Alignment.CenterVertically
                                ) {
                                    Row(verticalAlignment = Alignment.CenterVertically) {
                                        Surface(shape = RoundedCornerShape(6.dp), color = ApexRed, modifier = Modifier.size(24.dp)) {
                                            Box(contentAlignment = Alignment.Center) {
                                                Icon(Icons.Default.Link, contentDescription = null, tint = Color.White, modifier = Modifier.size(14.dp))
                                            }
                                        }
                                        Spacer(modifier = Modifier.width(6.dp))
                                        Text("Pesanan Terkait", fontWeight = FontWeight.Bold, fontSize = 13.sp, color = textPrimary)
                                    }

                                    val invNomor = task.invoiceNomor?.trim()
                                    if (!invNomor.isNullOrBlank()) {
                                        TextButton(
                                            onClick = { onNavigateToInvoice?.invoke(invNomor) },
                                            contentPadding = PaddingValues(0.dp)
                                        ) {
                                            Text("Buka Faktur", fontSize = 11.sp, color = ApexRed, fontWeight = FontWeight.Bold)
                                            Icon(Icons.Default.ChevronRight, contentDescription = null, tint = ApexRed, modifier = Modifier.size(16.dp))
                                        }
                                    }
                                }

                                Surface(shape = RoundedCornerShape(10.dp), color = subCardBg) {
                                    Row(
                                        modifier = Modifier
                                            .fillMaxWidth()
                                            .padding(10.dp),
                                        horizontalArrangement = Arrangement.SpaceBetween,
                                        verticalAlignment = Alignment.CenterVertically
                                    ) {
                                        Column {
                                            Text("NOMOR INVOICE", fontSize = 9.sp, fontWeight = FontWeight.Bold, color = textSecondary)
                                            Text(task.invoiceNomor ?: "-", fontSize = 12.sp, fontFamily = FontFamily.Monospace, fontWeight = FontWeight.Bold, color = textPrimary)
                                        }
                                        Surface(shape = RoundedCornerShape(6.dp), color = subCardBg) {
                                            Text("Faktur Aktif", fontSize = 9.sp, color = textSecondary, modifier = Modifier.padding(horizontal = 6.dp, vertical = 2.dp))
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // 2b. Screening (jam persiapan) & sisa sablon customer
                    if (onToggleLogo != null && task.status.equals("Menunggu", ignoreCase = true)) {
                        Card(
                            colors = CardDefaults.cardColors(containerColor = cardBg),
                            shape = RoundedCornerShape(16.dp),
                            border = CardDefaults.outlinedCardBorder().copy(brush = androidx.compose.ui.graphics.SolidColor(borderCol)),
                            modifier = Modifier.fillMaxWidth()
                        ) {
                            Column(modifier = Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                                Text("Screening", fontWeight = FontWeight.Bold, fontSize = 13.sp, color = textPrimary)
                                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                                    FilterChip(selected = task.logoBaru, onClick = { onToggleLogo(true) }, label = { Text("Logo baru", fontSize = 12.sp) })
                                    FilterChip(selected = !task.logoBaru, onClick = { onToggleLogo(false) }, label = { Text("Screen sudah ada", fontSize = 12.sp) })
                                }
                                if (sisaSablon > 0 && onPakaiSisa != null) {
                                    val pakai = minOf(sisaSablon, task.qtyTarget)
                                    Text("Customer ini punya sisa sablon ${Formatters.formatNumber(sisaSablon)} pcs barang ini. Pastikan desainnya sama.", fontSize = 12.sp, color = textSecondary)
                                    OutlinedButton(onClick = { onPakaiSisa(pakai) }, shape = RoundedCornerShape(10.dp)) {
                                        Text("Pakai ${Formatters.formatNumber(pakai)} pcs sisa sablon", fontSize = 12.sp, color = ApexRed)
                                    }
                                }
                            }
                        }
                    }

                    // 3. Work Instruction Card
                    Card(
                        colors = CardDefaults.cardColors(containerColor = cardBg),
                        shape = RoundedCornerShape(16.dp),
                        border = CardDefaults.outlinedCardBorder().copy(brush = androidx.compose.ui.graphics.SolidColor(borderCol)),
                        modifier = Modifier.fillMaxWidth()
                    ) {
                        Column(modifier = Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                            Row(verticalAlignment = Alignment.CenterVertically) {
                                Icon(Icons.Default.Assignment, contentDescription = null, tint = ApexRed, modifier = Modifier.size(18.dp))
                                Spacer(modifier = Modifier.width(6.dp))
                                Text("Instruksi Kerja & Catatan Khusus", fontWeight = FontWeight.Bold, fontSize = 13.sp, color = textPrimary)
                            }

                            Surface(shape = RoundedCornerShape(10.dp), color = subCardBg) {
                                Row(modifier = Modifier.padding(12.dp), verticalAlignment = Alignment.CenterVertically) {
                                    Box(
                                        modifier = Modifier
                                            .width(4.dp)
                                            .height(36.dp)
                                            .clip(RoundedCornerShape(2.dp))
                                            .background(ApexRed)
                                    )
                                    Spacer(modifier = Modifier.width(10.dp))
                                    Text(
                                        text = if (!task.catatan.isNullOrBlank()) task.catatan else "Tidak ada instruksi khusus.",
                                        fontSize = 12.sp,
                                        fontWeight = FontWeight.Medium,
                                        color = textPrimary,
                                        lineHeight = 16.sp
                                    )
                                }
                            }
                        }
                    }

                    // 4. Progress Information Card
                    Card(
                        colors = CardDefaults.cardColors(containerColor = cardBg),
                        shape = RoundedCornerShape(16.dp),
                        border = CardDefaults.outlinedCardBorder().copy(brush = androidx.compose.ui.graphics.SolidColor(borderCol)),
                        modifier = Modifier.fillMaxWidth()
                    ) {
                        Column(modifier = Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                            Row(verticalAlignment = Alignment.CenterVertically) {
                                Icon(Icons.Default.HistoryToggleOff, contentDescription = null, tint = ApexRed, modifier = Modifier.size(18.dp))
                                Spacer(modifier = Modifier.width(6.dp))
                                Text("Status & Informasi Progres", fontWeight = FontWeight.Bold, fontSize = 13.sp, color = textPrimary)
                            }

                            Surface(shape = RoundedCornerShape(10.dp), color = subCardBg) {
                                Column(modifier = Modifier.fillMaxWidth().padding(12.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                                    Row(
                                        modifier = Modifier.fillMaxWidth(),
                                        horizontalArrangement = Arrangement.SpaceBetween,
                                        verticalAlignment = Alignment.CenterVertically
                                    ) {
                                        Text("Status Saat Ini", fontSize = 11.sp, color = textSecondary)
                                        Surface(shape = RoundedCornerShape(6.dp), color = ApexRedContainer) {
                                            Text(task.status, fontSize = 10.sp, fontWeight = FontWeight.Bold, color = ApexRedDark, modifier = Modifier.padding(horizontal = 8.dp, vertical = 3.dp))
                                        }
                                    }

                                    HorizontalDivider(color = borderCol)

                                    Row(
                                        modifier = Modifier.fillMaxWidth(),
                                        horizontalArrangement = Arrangement.SpaceBetween
                                    ) {
                                        Text("Dibuat Pada", fontSize = 11.sp, color = textSecondary)
                                        Text(
                                            java.text.SimpleDateFormat("dd MMM yyyy", java.util.Locale("id", "ID")).format(java.util.Date(task.createdAt)),
                                            fontSize = 11.sp,
                                            fontWeight = FontWeight.SemiBold,
                                            color = textPrimary
                                        )
                                    }

                                    Row(
                                        modifier = Modifier.fillMaxWidth(),
                                        horizontalArrangement = Arrangement.SpaceBetween
                                    ) {
                                        Text("Target Selesai", fontSize = 11.sp, color = textSecondary)
                                        Text(
                                            "${Formatters.formatDateShortIndo(task.deadlineTanggal)} ${task.deadlineJam}",
                                            fontSize = 11.sp,
                                            fontWeight = FontWeight.SemiBold,
                                            color = textPrimary
                                        )
                                    }

                                    Row(
                                        modifier = Modifier.fillMaxWidth(),
                                        horizontalArrangement = Arrangement.SpaceBetween
                                    ) {
                                        Text("Operator / Mandor", fontSize = 11.sp, color = textSecondary)
                                        Text(if (!task.operator.isNullOrBlank()) task.operator else "Belum Ditentukan", fontSize = 11.sp, fontWeight = FontWeight.SemiBold, color = textPrimary)
                                    }

                                    if (task.status == "Terkendala" && !task.alasanKendala.isNullOrBlank()) {
                                        HorizontalDivider(color = borderCol)
                                        Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
                                            Text("Alasan Terkendala:", fontSize = 10.sp, fontWeight = FontWeight.Bold, color = ApexRed)
                                            Text(task.alasanKendala, fontSize = 11.sp, color = textPrimary)
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // 4b. Desain Sablon / Acuan Cetak Operator jika ada
                    if (!task.desainPath.isNullOrBlank()) {
                        Card(
                            colors = CardDefaults.cardColors(containerColor = cardBg),
                            shape = RoundedCornerShape(StitchRadius.card),
                            border = CardDefaults.outlinedCardBorder().copy(brush = androidx.compose.ui.graphics.SolidColor(borderCol)),
                            modifier = Modifier.fillMaxWidth()
                        ) {
                            Column(modifier = Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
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
                                                .size(28.dp)
                                                .clip(RoundedCornerShape(6.dp))
                                                .background(ApexRedContainer),
                                            contentAlignment = Alignment.Center
                                        ) {
                                            Icon(Icons.Default.Palette, contentDescription = null, tint = ApexRed, modifier = Modifier.size(16.dp))
                                        }
                                        Spacer(modifier = Modifier.width(8.dp))
                                        Column {
                                            Text("Desain Sablon", fontWeight = FontWeight.Bold, fontSize = 13.sp, color = textPrimary)
                                            Text("Acuan Visual Cetak", fontSize = 10.sp, color = textSecondary)
                                        }
                                    }
                                    Surface(
                                        shape = RoundedCornerShape(StitchRadius.chipLg),
                                        color = ApexRedContainer.copy(alpha = 0.5f),
                                        border = androidx.compose.foundation.BorderStroke(1.dp, ApexRed.copy(alpha = 0.3f))
                                    ) {
                                        Text(
                                            text = "SPESIFIKASI OPERATOR",
                                            fontSize = 9.sp,
                                            fontWeight = FontWeight.Bold,
                                            color = ApexRed,
                                            letterSpacing = 0.5.sp,
                                            modifier = Modifier.padding(horizontal = 8.dp, vertical = 4.dp)
                                        )
                                    }
                                }

                                Box(
                                    modifier = Modifier
                                        .fillMaxWidth()
                                        .height(200.dp)
                                        .clip(RoundedCornerShape(10.dp))
                                        .background(subCardBg)
                                        .border(1.dp, borderCol, RoundedCornerShape(10.dp))
                                        .clickable { onPreviewPhoto?.invoke(task.desainPath!!) }
                                ) {
                                    AsyncImage(
                                        model = task.desainPath,
                                        contentDescription = "Desain Sablon Operator",
                                        modifier = Modifier.fillMaxSize(),
                                        contentScale = ContentScale.Fit
                                    )
                                    Surface(
                                        color = Color.Black.copy(alpha = 0.65f),
                                        shape = RoundedCornerShape(6.dp),
                                        modifier = Modifier
                                            .align(Alignment.BottomEnd)
                                            .padding(8.dp)
                                    ) {
                                        Row(
                                            modifier = Modifier.padding(horizontal = 8.dp, vertical = 4.dp),
                                            verticalAlignment = Alignment.CenterVertically
                                        ) {
                                            Icon(Icons.Default.Fullscreen, contentDescription = null, tint = Color.White, modifier = Modifier.size(14.dp))
                                            Spacer(modifier = Modifier.width(4.dp))
                                            Text("Perbesar Desain", fontSize = 10.sp, fontWeight = FontWeight.Bold, color = Color.White)
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // 5. Bukti Foto Hasil Produksi jika ada
                    if (!task.buktiFotoSelesai.isNullOrBlank()) {
                        Card(
                            colors = CardDefaults.cardColors(containerColor = cardBg),
                            shape = RoundedCornerShape(StitchRadius.card),
                            border = CardDefaults.outlinedCardBorder().copy(brush = androidx.compose.ui.graphics.SolidColor(borderCol)),
                            modifier = Modifier.fillMaxWidth()
                        ) {
                            Column(modifier = Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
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
                                                .size(28.dp)
                                                .clip(RoundedCornerShape(6.dp))
                                                .background(Color(0xFFDCFCE7)),
                                            contentAlignment = Alignment.Center
                                        ) {
                                            Icon(Icons.Default.PhotoCamera, contentDescription = null, tint = Color(0xFF15803D), modifier = Modifier.size(16.dp))
                                        }
                                        Spacer(modifier = Modifier.width(8.dp))
                                        Column {
                                            Text("Bukti Hasil Produksi", fontWeight = FontWeight.Bold, fontSize = 13.sp, color = textPrimary)
                                            Text("Verifikasi Foto Fisik", fontSize = 10.sp, color = textSecondary)
                                        }
                                    }
                                    Surface(
                                        shape = RoundedCornerShape(StitchRadius.chipLg),
                                        color = Color(0xFFDCFCE7),
                                        border = androidx.compose.foundation.BorderStroke(1.dp, Color(0xFF86EFAC))
                                    ) {
                                        Text(
                                            text = "TERVERIFIKASI",
                                            fontSize = 9.sp,
                                            fontWeight = FontWeight.Bold,
                                            color = Color(0xFF166534),
                                            letterSpacing = 0.5.sp,
                                            modifier = Modifier.padding(horizontal = 8.dp, vertical = 4.dp)
                                        )
                                    }
                                }

                                Box(
                                    modifier = Modifier
                                        .fillMaxWidth()
                                        .height(200.dp)
                                        .clip(RoundedCornerShape(12.dp))
                                        .border(1.dp, borderCol, RoundedCornerShape(12.dp))
                                        .clickable { onPreviewPhoto?.invoke(task.buktiFotoSelesai!!) }
                                ) {
                                    AsyncImage(
                                        model = task.buktiFotoSelesai,
                                        contentDescription = "Bukti Hasil Produksi",
                                        modifier = Modifier.fillMaxSize(),
                                        contentScale = ContentScale.Crop
                                    )
                                    Surface(
                                        color = Color.Black.copy(alpha = 0.65f),
                                        shape = RoundedCornerShape(6.dp),
                                        modifier = Modifier
                                            .align(Alignment.BottomEnd)
                                            .padding(8.dp)
                                    ) {
                                        Row(
                                            modifier = Modifier.padding(horizontal = 8.dp, vertical = 4.dp),
                                            verticalAlignment = Alignment.CenterVertically
                                        ) {
                                            Icon(Icons.Default.Fullscreen, contentDescription = null, tint = Color.White, modifier = Modifier.size(14.dp))
                                            Spacer(modifier = Modifier.width(4.dp))
                                            Text("Perbesar Foto", fontSize = 10.sp, fontWeight = FontWeight.Bold, color = Color.White)
                                        }
                                    }
                                }
                            }
                        }
                    }

                    Spacer(modifier = Modifier.height(16.dp))
                }
            }
        }
    }

    // Ubah Status Sheet Dialog (Proper Stitch Industrial Edition)
    if (showStatusModal) {
        var selectedStatus by remember { mutableStateOf(task.status) }
        var alasanKendalaInput by remember { mutableStateOf(task.alasanKendala ?: "") }

        Dialog(
            onDismissRequest = { showStatusModal = false },
            properties = DialogProperties(usePlatformDefaultWidth = false)
        ) {
            Surface(
                shape = RoundedCornerShape(20.dp),
                color = cardBg,
                modifier = Modifier
                    .fillMaxWidth(0.94f)
                    .wrapContentHeight()
                    .padding(vertical = 20.dp),
                shadowElevation = 12.dp
            ) {
                Column(
                    modifier = Modifier.padding(20.dp),
                    verticalArrangement = Arrangement.spacedBy(14.dp)
                ) {
                    // Header Modal
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.SpaceBetween,
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Surface(
                                shape = RoundedCornerShape(10.dp),
                                color = ApexRedContainer,
                                modifier = Modifier.size(36.dp)
                            ) {
                                Box(contentAlignment = Alignment.Center) {
                                    Icon(Icons.Default.Tune, contentDescription = null, tint = ApexRedDark, modifier = Modifier.size(20.dp))
                                }
                            }
                            Spacer(modifier = Modifier.width(10.dp))
                            Column {
                                Text("Update Status Produksi", fontWeight = FontWeight.Bold, fontSize = 16.sp, color = textPrimary)
                                Text("Tahapan alur kerja mesin & verifikasi QC", fontSize = 11.sp, color = textSecondary)
                            }
                        }

                        IconButton(onClick = { showStatusModal = false }, modifier = Modifier.size(32.dp)) {
                            Icon(Icons.Default.Close, contentDescription = "Tutup", tint = textSecondary)
                        }
                    }

                    HorizontalDivider(color = borderCol, thickness = 0.8.dp)

                    // Options List
                    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                        data class StatusOption(
                            val key: String,
                            val title: String,
                            val desc: String,
                            val icon: androidx.compose.ui.graphics.vector.ImageVector,
                            val accentColor: Color,
                            val containerColor: Color
                        )

                        val statusOptions = listOf(
                            StatusOption("Menunggu", "Menunggu Antrean", "Dalam daftar antrean mesin, belum jalan", Icons.Default.HourglassTop, Color(0xFF64748B), Color(0xFFF1F5F9)),
                            StatusOption("Proses", "Sedang Dikerjakan", "Pencetakan sablon / rotary sedang aktif", Icons.Default.PrecisionManufacturing, ApexRed, Color(0xFFFFF1F0)),
                            StatusOption("Quality Check", "Quality Control (QC)", "Pemeriksaan visual defect, ketebalan & gramasi", Icons.Default.Verified, Color(0xFF0284C7), Color(0xFFE0F2FE)),
                            StatusOption("Terkendala", "Terkendala / Pending", "Ada kendala teknis (mesin macet, bahan habis)", Icons.Default.Warning, Color(0xFFD97706), Color(0xFFFEF3C7)),
                            StatusOption("Selesai", "Selesai Diproduksi", "Produksi tuntas 100%, stok siap ke gudang", Icons.Default.CheckCircle, StitchTertiaryDark, Color(0xFFDCFCE7))
                        )

                        statusOptions.forEach { opt ->
                            val isSelected = selectedStatus.equals(opt.key, ignoreCase = true)
                            Surface(
                                shape = RoundedCornerShape(12.dp),
                                color = if (isSelected) opt.containerColor else subCardBg,
                                border = androidx.compose.foundation.BorderStroke(
                                    width = if (isSelected) 1.5.dp else 1.dp,
                                    color = if (isSelected) opt.accentColor else borderCol
                                ),
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .clickable { selectedStatus = opt.key }
                            ) {
                                Row(
                                    modifier = Modifier.padding(12.dp),
                                    verticalAlignment = Alignment.CenterVertically
                                ) {
                                    Surface(
                                        shape = RoundedCornerShape(8.dp),
                                        color = if (isSelected) opt.accentColor else Color.Transparent,
                                        modifier = Modifier.size(32.dp)
                                    ) {
                                        Box(contentAlignment = Alignment.Center) {
                                            Icon(
                                                imageVector = opt.icon,
                                                contentDescription = null,
                                                tint = if (isSelected) Color.White else opt.accentColor,
                                                modifier = Modifier.size(18.dp)
                                            )
                                        }
                                    }

                                    Spacer(modifier = Modifier.width(10.dp))

                                    Column(modifier = Modifier.weight(1f)) {
                                        Text(
                                            text = opt.title,
                                            fontWeight = if (isSelected) FontWeight.Bold else FontWeight.SemiBold,
                                            fontSize = 13.sp,
                                            color = textPrimary
                                        )
                                        Text(
                                            text = opt.desc,
                                            fontSize = 10.sp,
                                            color = textSecondary,
                                            lineHeight = 13.sp
                                        )
                                    }

                                    if (isSelected) {
                                        Icon(
                                            imageVector = Icons.Default.CheckCircle,
                                            contentDescription = null,
                                            tint = opt.accentColor,
                                            modifier = Modifier.size(20.dp)
                                        )
                                    }
                                }
                            }
                        }
                    }

                    // Field Catatan Kendala jika status Terkendala dipilih
                    if (selectedStatus.equals("Terkendala", ignoreCase = true)) {
                        Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                            Text("Alasan Kendala Lapangan:", fontSize = 11.sp, fontWeight = FontWeight.Bold, color = Color(0xFFB45309))
                            PilihAlasan("Penyebab", alasanKendalaList, alasanKendalaInput) { alasanKendalaInput = it }
                        }
                    }

                    // Action Buttons
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.spacedBy(10.dp)
                    ) {
                        OutlinedButton(
                            onClick = { showStatusModal = false },
                            shape = RoundedCornerShape(10.dp),
                            modifier = Modifier.weight(1f).height(44.dp)
                        ) {
                            Text("Batal", fontSize = 12.sp, color = textPrimary)
                        }

                        Button(
                            onClick = {
                                if (selectedStatus.equals("Selesai", ignoreCase = true) && onRequestCompleteWithPhoto != null) {
                                    showStatusModal = false
                                    onRequestCompleteWithPhoto(task)
                                    onDismiss()
                                } else {
                                    val alasan = if (selectedStatus.equals("Terkendala", ignoreCase = true)) alasanKendalaInput.trim() else null
                                    onStatusChange(selectedStatus, alasan)
                                    Toast.makeText(context, "Status berhasil diperbarui: $selectedStatus", Toast.LENGTH_SHORT).show()
                                    showStatusModal = false
                                }
                            },
                            colors = ButtonDefaults.buttonColors(containerColor = ApexRed),
                            shape = RoundedCornerShape(10.dp),
                            modifier = Modifier.weight(1.5f).height(44.dp)
                        ) {
                            Icon(Icons.Default.Check, contentDescription = null, modifier = Modifier.size(16.dp))
                            Spacer(modifier = Modifier.width(6.dp))
                            Text("Terapkan Status", fontWeight = FontWeight.Bold, fontSize = 12.sp)
                        }
                    }
                }
            }
        }
    }
}
