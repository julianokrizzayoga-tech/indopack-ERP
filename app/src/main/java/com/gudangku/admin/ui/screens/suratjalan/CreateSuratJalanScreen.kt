package com.gudangku.admin.ui.screens.suratjalan

import com.gudangku.admin.data.local.entities.alamatTujuan
import android.content.Intent
import androidx.compose.foundation.background
import androidx.compose.foundation.gestures.snapping.rememberSnapFlingBehavior
import androidx.compose.foundation.text.selection.TextSelectionColors
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyListState
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.filled.LocalShipping
import androidx.compose.material.icons.filled.Schedule
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import androidx.core.content.FileProvider
import androidx.lifecycle.viewmodel.compose.viewModel
import androidx.navigation.NavController
import com.gudangku.admin.utils.Formatters
import com.gudangku.admin.utils.PdfService
import kotlinx.coroutines.flow.filter

// ---------------------------------------------------------------------------
// Light theme palette (matches the "Buat Surat Jalan" mockup)
// If you already have these defined centrally in ui.theme, remove this object
// and import your shared palette instead.
// ---------------------------------------------------------------------------
private object SjLight {
    val Bg = Color(0xFFF7F5F0)
    val CardBg = Color(0xFFFFFFFF)
    val FieldBg = Color(0xFFFDFCFA)
    val CardBorder = Color(0xFFE5E1D8)
    val Divider = Color(0xFFF1EFE8)
    val TextPrimary = Color(0xFF2C2C2A)
    val TextSecondary = Color(0xFF5F5E5A)
    val TextPlaceholder = Color(0xFF888780)
    val AccentRedDark = Color(0xFF791F1F)
    val AccentRedLabel = Color(0xFF8B1A1A)
    val AccentRedButton = Color(0xFFC0392B)
    val AccentRedSoft = Color(0xFFFCEBEB)
    val InputBorder = Color(0xFFB4B2A9)
    val Success = Color(0xFF0F6E56)
}

private val SjLightColorScheme = lightColorScheme(
    primary = SjLight.AccentRedButton,
    onPrimary = Color.White,
    background = SjLight.Bg,
    onBackground = SjLight.TextPrimary,
    surface = SjLight.CardBg,
    onSurface = SjLight.TextPrimary,
    onSurfaceVariant = SjLight.TextSecondary,
    outline = SjLight.InputBorder,
    error = SjLight.AccentRedButton
)

private val sjTextFieldTextStyle = TextStyle(color = SjLight.TextPrimary, fontSize = 14.sp)

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun CreateSuratJalanScreen(
    invoiceId: String,
    navController: NavController,
    viewModel: SuratJalanViewModel = viewModel()
) {
    val context = LocalContext.current
    val targetDetails by viewModel.targetInvoiceDetails.collectAsState()
    val nextSjNumber by viewModel.nextSjNumber.collectAsState()
    val isSaving by viewModel.isSaving.collectAsState()

    var jamDatang by remember { mutableStateOf("09:00 WIB") }
    var jamKeluar by remember { mutableStateOf("10:30 WIB") }
    var namaKurir by remember { mutableStateOf("Armada Pengangkut Indopack") }
    var catatan by remember { mutableStateOf("CLOSED") }
    var namaPenerima by remember { mutableStateOf("") }
    var namaKepalaGudang by remember { mutableStateOf("Kepala Gudang Indopack") }

    LaunchedEffect(invoiceId) {
        viewModel.loadInvoiceForSuratJalan(invoiceId)
    }

    // -------------------------------------------------------------------
    // FIX teks "transparan"/hilang sampai diklik — PENYEBAB ASLINYA:
    // `lightFieldColors` sebelumnya dibuat SEBELUM masuk ke
    // `MaterialTheme(colorScheme = SjLightColorScheme)`. OutlinedTextFieldDefaults
    // .colors() itu @Composable dan beberapa sub-warna yang TIDAK kita override
    // manual (mis. selection handle, supporting text) otomatis diambil dari
    // MaterialTheme.colorScheme yang lagi aktif SAAT DIPANGGIL — dan saat itu yang
    // aktif masih tema gelap punya aplikasi (parent), bukan SjLightColorScheme,
    // karena pemanggilannya ada di LUAR block MaterialTheme lokal. Sekarang
    // `lightFieldColors` dipindah ke DALAM MaterialTheme(SjLightColorScheme), jadi
    // semua sub-warna yang tidak eksplisit di-override pun ikut ambil dari skema
    // terang, bukan dari tema gelap aplikasi.
    // -------------------------------------------------------------------
    MaterialTheme(colorScheme = SjLightColorScheme) {
        CompositionLocalProvider(LocalContentColor provides SjLight.TextPrimary) {
            val lightFieldColors = OutlinedTextFieldDefaults.colors(
                focusedContainerColor = SjLight.FieldBg,
                unfocusedContainerColor = SjLight.FieldBg,
                disabledContainerColor = SjLight.FieldBg,
                errorContainerColor = SjLight.FieldBg,
                focusedBorderColor = SjLight.AccentRedButton,
                unfocusedBorderColor = SjLight.InputBorder,
                disabledBorderColor = SjLight.InputBorder,
                focusedTextColor = SjLight.TextPrimary,
                unfocusedTextColor = SjLight.TextPrimary,
                disabledTextColor = SjLight.TextPrimary,
                errorTextColor = SjLight.TextPrimary,
                focusedLabelColor = SjLight.AccentRedButton,
                unfocusedLabelColor = SjLight.TextSecondary,
                disabledLabelColor = SjLight.TextSecondary,
                cursorColor = SjLight.AccentRedButton,
                unfocusedPlaceholderColor = SjLight.TextPlaceholder,
                focusedPlaceholderColor = SjLight.TextPlaceholder,
                disabledPlaceholderColor = SjLight.TextPlaceholder,
                focusedTrailingIconColor = SjLight.AccentRedButton,
                unfocusedTrailingIconColor = SjLight.TextSecondary,
                focusedSupportingTextColor = SjLight.TextSecondary,
                unfocusedSupportingTextColor = SjLight.TextSecondary,
                selectionColors = TextSelectionColors(
                    handleColor = SjLight.AccentRedButton,
                    backgroundColor = SjLight.AccentRedSoft
                )
            )

            Scaffold(
                containerColor = SjLight.Bg,
                topBar = {
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .background(SjLight.Bg)
                            .padding(horizontal = 16.dp, vertical = 14.dp),
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        IconButton(onClick = { navController.popBackStack() }) {
                            Icon(
                                imageVector = Icons.AutoMirrored.Filled.ArrowBack,
                                contentDescription = "Kembali",
                                tint = SjLight.TextPrimary
                            )
                        }
                        Spacer(modifier = Modifier.width(4.dp))
                        Column {
                            Text(
                                text = "Buat surat jalan",
                                style = MaterialTheme.typography.titleMedium.copy(
                                    fontWeight = FontWeight.Medium,
                                    color = SjLight.TextPrimary
                                )
                            )
                            Text(
                                text = nextSjNumber,
                                style = MaterialTheme.typography.bodySmall.copy(
                                    fontFamily = FontFamily.Monospace,
                                    color = SjLight.TextSecondary
                                )
                            )
                        }
                    }
                }
            ) { padding ->
                val d = targetDetails
                if (d == null) {
                    Box(
                        modifier = Modifier
                            .fillMaxSize()
                            .background(SjLight.Bg)
                            .padding(padding),
                        contentAlignment = Alignment.Center
                    ) {
                        CircularProgressIndicator(color = SjLight.AccentRedButton)
                    }
                } else {
                    LazyColumn(
                        modifier = Modifier
                            .fillMaxSize()
                            .background(SjLight.Bg)
                            .padding(padding)
                            .padding(horizontal = 16.dp),
                        verticalArrangement = Arrangement.spacedBy(12.dp),
                        contentPadding = PaddingValues(bottom = 24.dp)
                    ) {
                        item {
                            Card(
                                modifier = Modifier.fillMaxWidth(),
                                shape = RoundedCornerShape(12.dp),
                                colors = CardDefaults.cardColors(containerColor = SjLight.CardBg),
                                border = CardDefaults.outlinedCardBorder().copy(brush = SolidColor(SjLight.CardBorder))
                            ) {
                                Column(modifier = Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                                    Row(
                                        modifier = Modifier.fillMaxWidth(),
                                        horizontalArrangement = Arrangement.SpaceBetween,
                                        verticalAlignment = Alignment.Top
                                    ) {
                                        Column {
                                            Text(
                                                "NO. SURAT JALAN",
                                                style = MaterialTheme.typography.labelSmall.copy(
                                                    color = SjLight.TextSecondary,
                                                    letterSpacing = 0.3.sp,
                                                    fontSize = 9.sp
                                                )
                                            )
                                            Text(
                                                text = nextSjNumber,
                                                style = MaterialTheme.typography.bodyMedium.copy(
                                                    fontWeight = FontWeight.Medium,
                                                    fontFamily = FontFamily.Monospace,
                                                    color = SjLight.AccentRedDark
                                                )
                                            )
                                        }
                                        Column(horizontalAlignment = Alignment.End) {
                                            Text(
                                                "REF INVOICE",
                                                style = MaterialTheme.typography.labelSmall.copy(
                                                    color = SjLight.TextSecondary,
                                                    letterSpacing = 0.3.sp,
                                                    fontSize = 9.sp
                                                )
                                            )
                                            Text(
                                                text = d.invoice.nomorInvoice,
                                                style = MaterialTheme.typography.bodyMedium.copy(
                                                    fontWeight = FontWeight.Medium,
                                                    fontFamily = FontFamily.Monospace,
                                                    color = SjLight.TextPrimary
                                                )
                                            )
                                        }
                                    }

                                    HorizontalDivider(color = SjLight.Divider, thickness = 1.dp)

                                    Text(
                                        text = "TUJUAN PENGIRIMAN",
                                        style = MaterialTheme.typography.labelSmall.copy(
                                            color = SjLight.AccentRedLabel,
                                            fontWeight = FontWeight.Medium,
                                            letterSpacing = 0.4.sp,
                                            fontSize = 9.sp
                                        )
                                    )
                                    Text(
                                        text = "${d.customer?.namaCustomer ?: "Customer"} ${if (!d.customer?.namaBisnis.isNullOrBlank()) "(${d.customer?.namaBisnis})" else ""}".uppercase(),
                                        style = MaterialTheme.typography.titleSmall.copy(
                                            fontWeight = FontWeight.Bold,
                                            color = SjLight.TextPrimary
                                        ),
                                        maxLines = 2,
                                        overflow = TextOverflow.Ellipsis
                                    )
                                    Text(
                                        text = d.invoice.alamatTujuan(d.customer) ?: "-",
                                        style = MaterialTheme.typography.bodySmall.copy(color = SjLight.TextSecondary),
                                        maxLines = 2,
                                        overflow = TextOverflow.Ellipsis
                                    )
                                }
                            }
                        }

                        item {
                            Text(
                                text = "ITEM DOKUMEN (${d.items.size} ITEM)",
                                style = MaterialTheme.typography.labelSmall.copy(
                                    color = SjLight.TextSecondary,
                                    fontWeight = FontWeight.Medium,
                                    letterSpacing = 0.3.sp
                                ),
                                modifier = Modifier.padding(bottom = 2.dp)
                            )
                        }

                        items(d.items) { itm ->
                            Card(
                                modifier = Modifier.fillMaxWidth(),
                                shape = RoundedCornerShape(10.dp),
                                colors = CardDefaults.cardColors(containerColor = SjLight.CardBg),
                                border = CardDefaults.outlinedCardBorder().copy(brush = SolidColor(SjLight.CardBorder))
                            ) {
                                Row(
                                    modifier = Modifier
                                        .fillMaxWidth()
                                        .padding(12.dp),
                                    horizontalArrangement = Arrangement.SpaceBetween,
                                    verticalAlignment = Alignment.CenterVertically
                                ) {
                                    Column(modifier = Modifier.weight(1f)) {
                                        Text(
                                            text = itm.kodeBarang,
                                            style = MaterialTheme.typography.labelMedium.copy(
                                                fontWeight = FontWeight.Medium,
                                                fontFamily = FontFamily.Monospace,
                                                color = SjLight.AccentRedDark,
                                                fontSize = 10.sp
                                            ),
                                            maxLines = 1,
                                            overflow = TextOverflow.Ellipsis
                                        )
                                        Text(
                                            itm.namaBarang,
                                            style = MaterialTheme.typography.bodyMedium.copy(color = SjLight.TextPrimary),
                                            maxLines = 1,
                                            overflow = TextOverflow.Ellipsis
                                        )
                                    }
                                    Spacer(modifier = Modifier.width(8.dp))
                                    Text(
                                        text = "${Formatters.formatNumber(itm.qty)} ${itm.unit}",
                                        style = MaterialTheme.typography.bodyMedium.copy(
                                            fontWeight = FontWeight.Medium,
                                            color = SjLight.Success
                                        ),
                                        maxLines = 1
                                    )
                                }
                            }
                        }

                        item {
                            Card(
                                modifier = Modifier.fillMaxWidth().padding(top = 2.dp),
                                shape = RoundedCornerShape(12.dp),
                                colors = CardDefaults.cardColors(containerColor = SjLight.CardBg),
                                border = CardDefaults.outlinedCardBorder().copy(brush = SolidColor(SjLight.CardBorder))
                            ) {
                                Column(modifier = Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                                    Text(
                                        text = "INFORMASI EKSPEDISI & SERAH TERIMA",
                                        style = MaterialTheme.typography.labelSmall.copy(
                                            color = SjLight.AccentRedLabel,
                                            fontWeight = FontWeight.Medium,
                                            letterSpacing = 0.3.sp,
                                            fontSize = 10.sp
                                        )
                                    )

                                    Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                                        JamPickerField(
                                            label = "Jam datang",
                                            value = jamDatang,
                                            onValueChange = { jamDatang = it },
                                            colors = lightFieldColors,
                                            modifier = Modifier.weight(1f)
                                        )
                                        JamPickerField(
                                            label = "Jam keluar",
                                            value = jamKeluar,
                                            onValueChange = { jamKeluar = it },
                                            colors = lightFieldColors,
                                            modifier = Modifier.weight(1f)
                                        )
                                    }

                                    OutlinedTextField(
                                        value = namaKurir,
                                        onValueChange = { namaKurir = it },
                                        label = { Text("Nama kurir / pengangkut") },
                                        colors = lightFieldColors,
                                        textStyle = sjTextFieldTextStyle,
                                        shape = RoundedCornerShape(8.dp),
                                        singleLine = true,
                                        modifier = Modifier.fillMaxWidth()
                                    )

                                    OutlinedTextField(
                                        value = catatan,
                                        onValueChange = { catatan = it },
                                        label = { Text("Catatan khusus (Default: CLOSED)") },
                                        colors = lightFieldColors,
                                        textStyle = sjTextFieldTextStyle,
                                        shape = RoundedCornerShape(8.dp),
                                        singleLine = true,
                                        modifier = Modifier.fillMaxWidth()
                                    )

                                    Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                                        OutlinedTextField(
                                            value = namaPenerima,
                                            onValueChange = { namaPenerima = it },
                                            label = { Text("Nama penerima") },
                                            placeholder = { Text("PIC Kafe") },
                                            colors = lightFieldColors,
                                            textStyle = sjTextFieldTextStyle,
                                            shape = RoundedCornerShape(8.dp),
                                            singleLine = true,
                                            modifier = Modifier.weight(1f)
                                        )
                                        OutlinedTextField(
                                            value = namaKepalaGudang,
                                            onValueChange = { namaKepalaGudang = it },
                                            label = { Text("Kepala gudang") },
                                            colors = lightFieldColors,
                                            textStyle = sjTextFieldTextStyle,
                                            shape = RoundedCornerShape(8.dp),
                                            singleLine = true,
                                            modifier = Modifier.weight(1f)
                                        )
                                    }
                                }
                            }
                        }

                        item {
                            Button(
                                onClick = {
                                    viewModel.submitSuratJalan(
                                        invoiceId = invoiceId,
                                        jamDatang = jamDatang,
                                        jamKeluar = jamKeluar,
                                        namaKurir = namaKurir,
                                        catatan = catatan,
                                        namaPenerima = namaPenerima.ifBlank { null },
                                        namaKepalaGudang = namaKepalaGudang,
                                        onSuccess = { sj ->
                                            val sjPdf = PdfService.generateSuratJalanPdf(context, sj, d.invoice, d.customer, d.items)
                                            val uri = FileProvider.getUriForFile(context, "${context.packageName}.provider", sjPdf)
                                            val intent = Intent(Intent.ACTION_VIEW).apply {
                                                setDataAndType(uri, "application/pdf")
                                                flags = Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK
                                            }
                                            try { context.startActivity(intent) } catch (e: Exception) { }
                                            navController.popBackStack()
                                        }
                                    )
                                },
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .height(52.dp)
                                    .padding(top = 4.dp),
                                shape = RoundedCornerShape(10.dp),
                                colors = ButtonDefaults.buttonColors(
                                    containerColor = SjLight.AccentRedButton,
                                    contentColor = Color.White
                                ),
                                enabled = !isSaving
                            ) {
                                if (isSaving) {
                                    CircularProgressIndicator(color = Color.White, modifier = Modifier.size(20.dp))
                                } else {
                                    Icon(Icons.Default.LocalShipping, contentDescription = null)
                                    Spacer(modifier = Modifier.width(8.dp))
                                    Text("Simpan & buat PDF surat jalan", fontWeight = FontWeight.Medium, fontSize = 15.sp)
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}

// =============================================================================
// JAM PICKER — field + bottom sheet berisi 3 scroll wheel (jam, menit, zona)
// =============================================================================

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun JamPickerField(
    label: String,
    value: String,
    onValueChange: (String) -> Unit,
    colors: TextFieldColors,
    modifier: Modifier = Modifier
) {
    var showSheet by remember { mutableStateOf(false) }

    OutlinedTextField(
        value = value,
        onValueChange = onValueChange,
        label = { Text(label) },
        colors = colors,
        textStyle = sjTextFieldTextStyle,
        shape = RoundedCornerShape(8.dp),
        singleLine = true,
        trailingIcon = {
            IconButton(onClick = { showSheet = true }) {
                Icon(
                    imageVector = Icons.Default.Schedule,
                    contentDescription = "Pilih $label",
                    tint = SjLight.AccentRedButton
                )
            }
        },
        modifier = modifier
    )

    if (showSheet) {
        val parsed = parseJam(value)
        JamScrollPickerSheet(
            title = label,
            initialHour = parsed.first,
            initialMinute = parsed.second,
            initialZona = parsed.third,
            onDismiss = { showSheet = false },
            onConfirm = { h, m, z ->
                val hh = h.toString().padStart(2, '0')
                val mm = m.toString().padStart(2, '0')
                onValueChange("${hh}:${mm} $z")
                showSheet = false
            }
        )
    }
}

private val ZONA_WAKTU = listOf("WIB", "WITA", "WIT")

private fun parseJam(raw: String): Triple<Int, Int, String> {
    val trimmed = raw.trim()
    val zona = ZONA_WAKTU.firstOrNull { trimmed.endsWith(it) } ?: "WIB"
    val jamBagian = trimmed.removeSuffix(zona).trim()
    val parts = jamBagian.split(":")
    val h = parts.getOrNull(0)?.toIntOrNull()?.coerceIn(0, 23) ?: 9
    val m = parts.getOrNull(1)?.toIntOrNull()?.coerceIn(0, 59) ?: 0
    return Triple(h, m, zona)
}

/**
 * Bottom sheet berisi 3 kolom scroll wheel: jam (00-23), menit (00-59), zona waktu.
 * Dibuat native pakai LazyColumn + snap fling behavior bawaan Compose Foundation
 * (tidak butuh library tambahan), supaya warna & tipografi bisa 100% ngikutin
 * palet SjLight sesuai template — bukan style default android.widget.NumberPicker
 * yang susah di-custom warnanya.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun JamScrollPickerSheet(
    title: String,
    initialHour: Int,
    initialMinute: Int,
    initialZona: String,
    onDismiss: () -> Unit,
    onConfirm: (hour: Int, minute: Int, zona: String) -> Unit
) {
    val jamList = remember { (0..23).map { it.toString().padStart(2, '0') } }
    val menitList = remember { (0..59).map { it.toString().padStart(2, '0') } }

    var selectedJam by remember { mutableIntStateOf(initialHour) }
    var selectedMenit by remember { mutableIntStateOf(initialMinute) }
    var selectedZona by remember { mutableIntStateOf(ZONA_WAKTU.indexOf(initialZona).coerceAtLeast(0)) }

    Dialog(onDismissRequest = onDismiss) {
        Surface(
            color = SjLight.CardBg,
            shape = RoundedCornerShape(16.dp),
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = 8.dp)
        ) {
            Column(modifier = Modifier.padding(16.dp)) {
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.SpaceBetween,
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    TextButton(onClick = onDismiss) {
                        Text("Batal", color = SjLight.TextSecondary, fontSize = 13.sp)
                    }
                    Text(
                        text = title,
                        style = MaterialTheme.typography.titleSmall.copy(
                            color = SjLight.TextPrimary,
                            fontWeight = FontWeight.Medium
                        )
                    )
                    TextButton(onClick = { onConfirm(selectedJam, selectedMenit, ZONA_WAKTU[selectedZona]) }) {
                        Text("Pilih", color = SjLight.AccentRedButton, fontWeight = FontWeight.Medium, fontSize = 13.sp)
                    }
                }

                Spacer(modifier = Modifier.height(12.dp))

                val itemHeight = 34.dp
                val visibleCount = 5

                Box(modifier = Modifier.fillMaxWidth().height(itemHeight * visibleCount)) {
                    // Highlight bar di tengah (nunjukin baris yang lagi kepilih)
                    Box(
                        modifier = Modifier
                            .align(Alignment.Center)
                            .fillMaxWidth()
                            .height(itemHeight)
                            .background(SjLight.AccentRedSoft)
                    )

                    Row(
                        modifier = Modifier.fillMaxSize(),
                        horizontalArrangement = Arrangement.Center
                    ) {
                        WheelColumn(
                            values = jamList,
                            initialIndex = selectedJam,
                            itemHeight = itemHeight,
                            visibleCount = visibleCount,
                            onSelectedIndexChange = { selectedJam = it },
                            modifier = Modifier.weight(1f)
                        )
                        Box(
                            modifier = Modifier
                                .height(itemHeight * visibleCount)
                                .width(20.dp),
                            contentAlignment = Alignment.Center
                        ) {
                            Text(
                                ":",
                                fontSize = 19.sp,
                                fontWeight = FontWeight.Medium,
                                color = SjLight.TextPrimary
                            )
                        }
                        WheelColumn(
                            values = menitList,
                            initialIndex = selectedMenit,
                            itemHeight = itemHeight,
                            visibleCount = visibleCount,
                            onSelectedIndexChange = { selectedMenit = it },
                            modifier = Modifier.weight(1f)
                        )
                        Spacer(modifier = Modifier.width(12.dp))
                        WheelColumn(
                            values = ZONA_WAKTU,
                            initialIndex = selectedZona,
                            itemHeight = itemHeight,
                            visibleCount = visibleCount,
                            onSelectedIndexChange = { selectedZona = it },
                            modifier = Modifier.weight(1.1f)
                        )
                    }
                }
            }
        }
    }
}

/**
 * Satu kolom scroll wheel dengan snap-to-center. Baris yang posisinya persis
 * di tengah viewport dianggap "terpilih" — warnanya ditonjolkan (merah tua,
 * lebih besar), baris lain diredupkan, meniru gaya scroll wheel di mockup
 * (mirip iOS date picker).
 */
@Composable
private fun WheelColumn(
    values: List<String>,
    initialIndex: Int,
    itemHeight: Dp,
    visibleCount: Int,
    onSelectedIndexChange: (Int) -> Unit,
    modifier: Modifier = Modifier
) {
    val listState = remember { LazyListState(firstVisibleItemIndex = initialIndex.coerceIn(values.indices)) }
    val flingBehavior = rememberSnapFlingBehavior(listState)
    val density = LocalDensity.current
    val sidePadding = itemHeight * ((visibleCount - 1) / 2)

    // -------------------------------------------------------------------
    // FIX jam tidak berubah: versi sebelumnya observe `firstVisibleItemIndex`
    // lalu filter `!isScrollInProgress`. Masalahnya, snapshotFlow cuma emit
    // saat NILAI firstVisibleItemIndex berubah. Begitu list snap ke posisi
    // akhir, firstVisibleItemIndex sudah berhenti berubah SEBELUM
    // isScrollInProgress balik ke false — jadi transisi "scroll selesai"
    // itu sendiri tidak pernah memicu emit baru, dan onSelectedIndexChange
    // tidak pernah kepanggil. Sekarang yang di-observe adalah transisi
    // isScrollInProgress (true -> false), dan begitu itu kejadian, baru
    // baca firstVisibleItemIndex TERKINI.
    // -------------------------------------------------------------------
    LaunchedEffect(listState) {
        snapshotFlow { listState.isScrollInProgress }
            .filter { isScrolling -> !isScrolling }
            .collect {
                onSelectedIndexChange(listState.firstVisibleItemIndex.coerceIn(values.indices))
            }
    }

    LazyColumn(
        state = listState,
        flingBehavior = flingBehavior,
        modifier = modifier.height(itemHeight * visibleCount),
        contentPadding = PaddingValues(vertical = sidePadding)
    ) {
        itemsIndexed(values) { index, value ->
            val isSelected by remember {
                derivedStateOf {
                    val layoutInfo = listState.layoutInfo
                    val viewportCenter = (layoutInfo.viewportStartOffset + layoutInfo.viewportEndOffset) / 2
                    val info = layoutInfo.visibleItemsInfo.firstOrNull { it.index == index }
                    if (info == null) {
                        false
                    } else {
                        val itemCenter = info.offset + info.size / 2
                        val halfItemPx = with(density) { (itemHeight / 2).toPx() }
                        kotlin.math.abs(itemCenter - viewportCenter) < halfItemPx
                    }
                }
            }

            Text(
                text = value,
                textAlign = TextAlign.Center,
                fontSize = if (isSelected) 19.sp else 14.sp,
                fontWeight = if (isSelected) FontWeight.Medium else FontWeight.Normal,
                color = if (isSelected) SjLight.AccentRedDark else SjLight.TextSecondary,
                modifier = Modifier
                    .fillMaxWidth()
                    .height(itemHeight)
                    .wrapContentHeight(Alignment.CenterVertically)
            )
        }
    }
}