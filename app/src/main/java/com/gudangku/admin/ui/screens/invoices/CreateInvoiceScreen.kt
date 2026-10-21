package com.gudangku.admin.ui.screens.invoices

import com.gudangku.admin.data.local.entities.semuaAlamat
import android.app.DatePickerDialog
import android.content.Context
import android.content.SharedPreferences
import android.net.Uri
import android.widget.Toast

import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.PickVisualMediaRequest
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.ui.layout.ContentScale
import coil.compose.AsyncImage
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.itemsIndexed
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
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog

import androidx.lifecycle.viewmodel.compose.viewModel

import androidx.navigation.NavController

import com.gudangku.admin.data.local.entities.CustomerEntity
import com.gudangku.admin.data.local.entities.InvoiceEntity

import com.gudangku.admin.ui.navigation.Screen

import com.gudangku.admin.ui.theme.*

import com.gudangku.admin.utils.Formatters
import com.gudangku.admin.utils.StorageHelper

import kotlinx.coroutines.launch

import java.util.Calendar


/* =========================================================
   TEXT FIELD STYLE
   ========================================================= */

@Composable
fun stitchTextFieldColors(
    textPrimary: Color,
    containerColor: Color = Color.Transparent,
    labelColor: Color = textPrimary,
    placeholderColor: Color = textPrimary
): TextFieldColors {

    return OutlinedTextFieldDefaults.colors(

        focusedContainerColor = containerColor,

        unfocusedContainerColor = containerColor,

        disabledContainerColor = containerColor,

        focusedTextColor = textPrimary,

        unfocusedTextColor = textPrimary,

        disabledTextColor = textPrimary,

        cursorColor = textPrimary,

        focusedLabelColor = labelColor,

        unfocusedLabelColor =
            labelColor.copy(alpha = 0.7f),

        disabledLabelColor =
            labelColor.copy(alpha = 0.7f),

        focusedPlaceholderColor =
            placeholderColor.copy(alpha = 0.6f),

        unfocusedPlaceholderColor =
            placeholderColor.copy(alpha = 0.6f),

        disabledPlaceholderColor =
            placeholderColor.copy(alpha = 0.6f)
    )
}


@Composable
fun stitchTextFieldStyle(
    textPrimary: Color
): TextStyle {

    return LocalTextStyle.current.copy(
        color = textPrimary
    )
}


@Composable
fun stitchLabel(
    text: String,
    c: Color
): @Composable () -> Unit = {

    Text(
        text = text,
        color = c.copy(alpha = 0.7f),
        fontSize = 12.sp
    )
}


@Composable
fun stitchPlaceholder(
    text: String,
    c: Color
): @Composable () -> Unit = {

    Text(
        text = text,
        color = c.copy(alpha = 0.5f),
        fontSize = 12.sp
    )
}


/* =========================================================
   CREATE INVOICE SCREEN
   ========================================================= */

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun CreateInvoiceScreen(
    navController: NavController,
    reorderFromInvoiceId: String? = null,
    preselectedCustomerId: String? = null,
    viewModel: InvoicesViewModel = viewModel()
) {

    val context = LocalContext.current

    val coroutineScope =
        rememberCoroutineScope()

    // Odoo: stok yang sudah dipesan pesanan lain (belum dikirim) tidak boleh dijual lagi -> tampilkan stok tersedia
    val stokDipesan by produceState(initialValue = emptyMap<String, Int>()) {
        value = (context.applicationContext as com.gudangku.admin.GudangKuApp).repository.stokDipesan()
    }
    fun labelStok(kode: String, fisik: Int): String {
        val dipesan = stokDipesan[kode] ?: 0
        return if (dipesan > 0) "Tersedia ${Formatters.formatNumber(fisik - dipesan)} (dipesan ${Formatters.formatNumber(dipesan)})"
        else "Stok ${Formatters.formatNumber(fisik)}"
    }


    /* =====================================================
       THEME
       ===================================================== */

    val themeMode by
    ThemeManager.themeMode.collectAsState()

    val isSystemDark =
        isSystemInDarkTheme()

    val isDark =
        when (themeMode) {

            AppThemeMode.LIGHT ->
                false

            AppThemeMode.DARK ->
                true

            AppThemeMode.SYSTEM ->
                isSystemDark
        }


    val bgPage =
        MaterialTheme.colorScheme.background

    val cardBg =
        if (isDark) {
            CardDark
        } else {
            Color.White
        }

    val subCardBg =
        if (isDark) {
            CardDarkElevated
        } else {
            SurfaceContainerLow
        }

    val borderCol =
        if (isDark) {
            BorderDark
        } else {
            BorderLight
        }

    val textPrimary =
        MaterialTheme.colorScheme.onBackground

    val textSecondary =
        if (isDark) {
            TextSecondary
        } else {
            TextSecondaryLight
        }

    val textTertiary =
        if (isDark) {
            TextTertiary
        } else {
            TextTertiaryLight
        }


    /* =====================================================
       VIEW MODEL STATE
       ===================================================== */

    val nextInvNumber by
    viewModel.nextInvoiceNumber.collectAsState()

    val customers by
    viewModel.customers.collectAsState()

    val products by
    viewModel.products.collectAsState()

    val selectedCustomer by
    viewModel.selectedCustomer.collectAsState()

    val draftItems by
    viewModel.draftItems.collectAsState()


    val customerInvoices by
    viewModel.customerInvoices.collectAsState()

    val errorMessage by
    viewModel.errorMessage.collectAsState()

    val isSaving by
    viewModel.isSaving.collectAsState()

    val deadlineTanggal by
    viewModel.deadlineTanggal.collectAsState()
    val cekJadwal by viewModel.cekJadwal.collectAsState()
    val barangCustomer by viewModel.barangCustomer.collectAsState()

    val subtotal by
    viewModel.subtotal.collectAsState()

    val diskonNominal by
    viewModel.diskonNominal.collectAsState()

    val grandTotal by
    viewModel.grandTotal.collectAsState()

    val sisaTagihan by
    viewModel.sisaTagihan.collectAsState()

    val diskonPersen by
    viewModel.diskonPersen.collectAsState()

    val desainPath by
    viewModel.desainPath.collectAsState()

    val paymentTerms by
    viewModel.paymentTerms.collectAsState()

    val isCustomerCreditLocked by
    viewModel.isCustomerCreditLocked.collectAsState()

    val overdueInvoices by
    viewModel.overdueInvoices.collectAsState()

    val marginPerItem by
    viewModel.marginPerItem.collectAsState()

    val marginInvoice by
    viewModel.marginInvoice.collectAsState()

    val catatanTerpilih by
    viewModel.catatanTerpilih.collectAsState()

    val catatanKhusus by
    viewModel.catatanKhusus.collectAsState()

    val alamatKirim by
    viewModel.alamatKirim.collectAsState()

    val marketing by
    viewModel.marketing.collectAsState()

    val marketingList by
    viewModel.marketingList.collectAsState()

    var showAlamatBaru by
    remember {
        mutableStateOf(false)
    }

    val semuaCatatan =
        remember { com.gudangku.admin.utils.InvoiceTemplateSettings.load(context).noteList }


    /* =====================================================
       LOCAL UI STATE
       ===================================================== */

    var customerDropdownExpanded by
    remember {
        mutableStateOf(false)
    }

    var showNewCustomerDialog by
    remember {
        mutableStateOf(false)
    }

    var showReorderDialog by
    remember {
        mutableStateOf(false)
    }

    var productCategoryTab by
    remember {
        mutableIntStateOf(0)
    }

    var productSearchQuery by
    remember {
        mutableStateOf("")
    }

    // null = sheet tertutup, "" = tambah barang, id item body = pilih tutup untuk body itu
    var pickerForBodyId by
    remember {
        mutableStateOf<String?>(null)
    }

    var diskonInputStr by
    remember {
        mutableStateOf("0")
    }

    LaunchedEffect(diskonPersen) {
        if (diskonPersen > 0.0) {
            diskonInputStr = if (diskonPersen % 1.0 == 0.0) diskonPersen.toInt().toString() else diskonPersen.toString()
        }
    }

    var dpInputStr by
    remember {
        mutableStateOf("0")
    }

    // DP bisa diisi otomatis oleh VM (50% untuk DP + COD) -> tampilkan di kolom input
    val downPayment by viewModel.downPayment.collectAsState()
    LaunchedEffect(downPayment) {
        if (Formatters.parseInputRibuan(dpInputStr) != downPayment) {
            dpInputStr = Formatters.formatInputRibuan(downPayment.toLong().toString()).ifEmpty { "0" }
        }
    }

    var buktiDpUriStr by remember { mutableStateOf<String?>(null) }
    var catatDpKeCashflow by remember { mutableStateOf(false) }
    val rekeningDpList = com.gudangku.admin.ui.screens.cashflow.rememberRekeningList()
    val rekeningDpAwal = com.gudangku.admin.ui.screens.cashflow.rememberRekeningAwal(rekeningDpList)
    var rekeningPenerimaDp by remember { mutableStateOf(rekeningDpAwal) }
    var isUploadingBuktiDp by remember { mutableStateOf(false) }

    val buktiDpPickerLauncher =
        rememberLauncherForActivityResult(
            contract = ActivityResultContracts.PickVisualMedia()
        ) { uri: Uri? ->
            if (uri != null) {
                coroutineScope.launch {
                    isUploadingBuktiDp = true
                    val savedPath = StorageHelper.saveAndUploadImage(context, uri, "bukti_pembayaran", "dp")
                    isUploadingBuktiDp = false
                    if (savedPath != null) {
                        buktiDpUriStr = savedPath
                        catatDpKeCashflow = true // Otomatis aktifkan pencatatan jika bukti dilampirkan
                        Toast.makeText(context, "Bukti transfer DP berhasil dilampirkan", Toast.LENGTH_SHORT).show()
                    } else {
                        Toast.makeText(context, "Gagal memproses gambar bukti DP", Toast.LENGTH_SHORT).show()
                    }
                }
            }
        }

    val photoPickerLauncher =
        rememberLauncherForActivityResult(
            contract = ActivityResultContracts.PickVisualMedia()
        ) { uri: Uri? ->
            if (uri != null) {
                coroutineScope.launch {
                    val savedPath = StorageHelper.saveAndUploadImage(context, uri, "desain_sablon", "desain")
                    if (savedPath != null) {
                        viewModel.setDesainPath(savedPath)
                    } else {
                        Toast.makeText(context, "Gagal memproses gambar desain", Toast.LENGTH_SHORT).show()
                    }
                }
            }
        }


    /* =====================================================
       SETTINGS CETAKAN & WARNA
       =====================================================

       SettingsOptions membaca data dari
       SharedPreferences.

       Tidak memakai Room sehingga tidak perlu
       migration database.
       ===================================================== */

    var settingsVersion by
    remember {
        mutableIntStateOf(0)
    }

    // index item yang sedang menambah warna sablon baru (null = dialog tertutup)
    var addColorForIndex by
    remember {
        mutableStateOf<Int?>(null)
    }


    /*
     * Listener ini membuat CreateInvoiceScreen otomatis
     * membaca ulang setting ketika SettingsScreen mengubah
     * pilihan cetakan atau warna.
     */
    DisposableEffect(context) {

        val prefs =
            context.applicationContext
                .getSharedPreferences(
                    "gudangku_settings_options",
                    Context.MODE_PRIVATE
                )

        val listener =
            SharedPreferences
                .OnSharedPreferenceChangeListener {
                        _,
                        key ->

                    if (
                        key == "print_options" ||
                        key == "color_options"
                    ) {

                        settingsVersion++
                    }
                }

        prefs.registerOnSharedPreferenceChangeListener(
            listener
        )

        onDispose {

            prefs.unregisterOnSharedPreferenceChangeListener(
                listener
            )
        }
    }


    /*
     * Daftar cetakan.
     */
    val printOptions =
        remember(settingsVersion) {

            StitchDesignTokens
                .getPrintOptions(context)
        }


    /*
     * Daftar warna.
     */
    val colorOptions =
        remember(settingsVersion) {

            StitchDesignTokens
                .getColorOptions(context)
        }


    /*
     * Hanya pilihan aktif yang dipakai
     * untuk invoice baru.
     */
    val activePrintOptions =
        printOptions.filter {
            it.isActive
        }

    val activeColorOptions =
        colorOptions.filter {
            it.isActive
        }

    /* =====================================================
       FUNGSI CETAKAN PER ITEM
       ===================================================== */

    fun getPrintOptionsForItem(
        currentValue: String
    ): List<String> {

        val activeNames =
            activePrintOptions.map {
                it.nama
            }


        /*
         * Jika pilihan dari invoice lama sekarang
         * sudah dinonaktifkan, tetap tampilkan.
         *
         * Contoh:
         *
         * Invoice lama:
         * Sablon Gold Foil
         *
         * Setting sekarang:
         * Sablon Gold Foil OFF
         *
         * Maka di order ulang tetap terlihat:
         * Sablon Gold Foil*
         *
         * supaya histori tidak rusak.
         */
        if (
            currentValue.isNotBlank() &&
            currentValue != "-" &&
            !activeNames.contains(currentValue)
        ) {

            return listOf(currentValue) +
                    activeNames
        }

        return activeNames
    }


    /* =====================================================
       FUNGSI WARNA PER ITEM
       ===================================================== */

    fun getColorOptionsForItem(
        currentValue: String
    ): List<String> {

        val activeNames =
            activeColorOptions.map {
                it.nama
            }


        /*
         * Warna dari invoice lama tetap
         * ditampilkan walaupun sekarang OFF.
         */
        if (
            currentValue.isNotBlank() &&
            currentValue != "-" &&
            !activeNames.contains(currentValue)
        ) {

            return listOf(currentValue) +
                    activeNames
        }

        return activeNames
    }


    /* =====================================================
       INIT FORM
       ===================================================== */

    val effectiveReorderId = reorderFromInvoiceId?.takeIf { it.isNotBlank() && it != "{reorderFrom}" }
    val effectiveCustomerId = preselectedCustomerId?.takeIf { it.isNotBlank() && it != "{customerId}" }

    LaunchedEffect(effectiveReorderId, effectiveCustomerId) {
        if (!effectiveReorderId.isNullOrBlank()) {
            viewModel.loadReorderData(effectiveReorderId)
        } else if (!effectiveCustomerId.isNullOrBlank()) {
            viewModel.initCreateForm()
            viewModel.loadCustomerById(effectiveCustomerId)
        } else {
            viewModel.initCreateForm()
        }
    }


    /* =====================================================
       FILTER KATALOG
       ===================================================== */

    val filteredCatalog =
        products.filter { product ->

            val categoryMatch =

                if (
                    productCategoryTab == 0
                ) {

                    product.kategori.equals(
                        "BODY",
                        ignoreCase = true
                    )

                } else {

                    product.kategori.equals(
                        "TUTUP",
                        ignoreCase = true
                    )
                }


            // semua kata harus ketemu di salah satu atribut: "inject bening 12" dst.
            val haystack =
                "${product.kodeBarang} ${product.namaBarang} ${product.merk} ${product.material} ${product.ukuran} ${product.warna}"

            val searchMatch =
                productSearchQuery
                    .trim()
                    .split(Regex("\\s+"))
                    .filter { it.isNotEmpty() }
                    .all { haystack.contains(it, ignoreCase = true) }



            categoryMatch &&
                    searchMatch
        }.sortedBy { p -> barangCustomer.indexOf(p.kodeBarang).let { if (it < 0) Int.MAX_VALUE else it } }


    /* =====================================================
       DATE PICKER
       ===================================================== */

    val calendar =
        remember {
            Calendar.getInstance()
        }


    val datePickerDialog =
        remember {

            DatePickerDialog(

                context,

                { _, year, month, day ->

                    val formatted =

                        String.format(
                            "%02d/%02d/%04d",
                            day,
                            month + 1,
                            year
                        )

                    viewModel.setDeadlineTanggal(
                        formatted
                    )
                },

                calendar.get(
                    Calendar.YEAR
                ),

                calendar.get(
                    Calendar.MONTH
                ),

                calendar.get(
                    Calendar.DAY_OF_MONTH
                )

            ).apply {

                datePicker.minDate =
                    System.currentTimeMillis() - 1000
            }
        }


    /* =====================================================
       SCAFFOLD
       ===================================================== */

    Scaffold(

        topBar = {

            Surface(

                color = cardBg,

                shadowElevation = 2.dp,

                modifier =
                    Modifier.fillMaxWidth()
            ) {

                Column(

                    modifier =
                        Modifier
                            .fillMaxWidth()
                            .statusBarsPadding()
                            .padding(
                                horizontal = 16.dp,
                                vertical = 12.dp
                            )
                ) {

                    Row(

                        modifier =
                            Modifier.fillMaxWidth(),

                        horizontalArrangement =
                            Arrangement.SpaceBetween,

                        verticalAlignment =
                            Alignment.CenterVertically
                    ) {

                        Row(

                            verticalAlignment =
                                Alignment.CenterVertically
                        ) {

                            IconButton(

                                onClick = {
                                    navController
                                        .popBackStack()
                                }
                            ) {

                                Icon(
                                    Icons.Default.ArrowBack,
                                    contentDescription =
                                        "Kembali",
                                    tint =
                                        textPrimary
                                )
                            }


                            Spacer(
                                modifier =
                                    Modifier.width(4.dp)
                            )


                            Column {

                                Text(

                                    text =
                                        "Formulir Invoice & Pesanan",

                                    fontSize = 15.sp,

                                    fontWeight =
                                        FontWeight.Bold,

                                    color =
                                        textPrimary
                                )

                                Text(

                                    text =
                                        "POS & Faktur Penjualan Pabrik",

                                    fontSize = 11.sp,

                                    color =
                                        textSecondary
                                )
                            }
                        }



                    }
                }
            }
        },

        containerColor =
            bgPage

    ) { padding ->


        LazyColumn(

            modifier =
                Modifier
                    .fillMaxSize()
                    .padding(padding),

            contentPadding =
                PaddingValues(
                    horizontal = 16.dp,
                    vertical = 12.dp
                ),

            verticalArrangement =
                Arrangement.spacedBy(14.dp)
        ) {

            if (!effectiveReorderId.isNullOrBlank()) {
                item {
                    Card(
                        modifier = Modifier.fillMaxWidth(),
                        shape = RoundedCornerShape(12.dp),
                        colors = CardDefaults.cardColors(containerColor = StitchTertiaryContainer),
                        border = BorderStroke(1.dp, StitchTertiary.copy(alpha = 0.5f))
                    ) {
                        Row(
                            modifier = Modifier.padding(12.dp),
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Icon(
                                Icons.Default.Repeat,
                                contentDescription = null,
                                tint = StitchTertiaryDark,
                                modifier = Modifier.size(22.dp)
                            )
                            Spacer(modifier = Modifier.width(10.dp))
                            Column {
                                Text(
                                    text = "Mode Pesan Ulang Aktif",
                                    fontWeight = FontWeight.Bold,
                                    fontSize = 12.sp,
                                    color = StitchTertiaryDark
                                )
                                Text(
                                    text = "Data item, spek sablon, dan desain otomatis disalin dari pesanan sebelumnya. Anda dapat mengubah jumlah (qty) atau menambah barang baru.",
                                    fontSize = 10.sp,
                                    color = textSecondary
                                )
                            }
                        }
                    }
                }
            }

            /* =================================================
               1. NOMOR & TANGGAL INVOICE
               ================================================= */

            item {

                Card(

                    modifier =
                        Modifier.fillMaxWidth(),

                    shape =
                        RoundedCornerShape(14.dp),

                    colors =
                        CardDefaults.cardColors(
                            containerColor =
                                cardBg
                        ),

                    border =
                        BorderStroke(
                            1.dp,
                            borderCol
                        )
                ) {

                    Column(
                        modifier =
                            Modifier.padding(14.dp)
                    ) {

                        Row(

                            modifier =
                                Modifier.fillMaxWidth(),

                            horizontalArrangement =
                                Arrangement.SpaceBetween,

                            verticalAlignment =
                                Alignment.CenterVertically
                        ) {

                            Row(
                                verticalAlignment =
                                    Alignment.CenterVertically
                            ) {

                                Icon(

                                    Icons.Default.Description,

                                    contentDescription =
                                        null,

                                    tint =
                                        ApexRed,

                                    modifier =
                                        Modifier.size(16.dp)
                                )

                                Spacer(
                                    modifier =
                                        Modifier.width(6.dp)
                                )

                                Text(

                                    text =
                                        "NOMOR & TANGGAL INVOICE",

                                    fontSize = 10.sp,

                                    fontWeight =
                                        FontWeight.Bold,

                                    color =
                                        textTertiary
                                )
                            }


                            Surface(

                                shape =
                                    RoundedCornerShape(4.dp),

                                color =
                                    subCardBg
                            ) {

                                Text(

                                    text =
                                        "Proforma Invoice",

                                    fontSize = 9.sp,

                                    fontWeight =
                                        FontWeight.Bold,

                                    color =
                                        ApexRed,

                                    modifier =
                                        Modifier.padding(
                                            horizontal = 6.dp,
                                            vertical = 2.dp
                                        )
                                )
                            }
                        }


                        Spacer(
                            modifier =
                                Modifier.height(10.dp)
                        )


                        Row(

                            modifier =
                                Modifier
                                    .fillMaxWidth()
                                    .clip(
                                        RoundedCornerShape(8.dp)
                                    )
                                    .background(
                                        subCardBg
                                    )
                                    .padding(10.dp),

                            horizontalArrangement =
                                Arrangement.SpaceBetween,

                            verticalAlignment =
                                Alignment.CenterVertically
                        ) {

                            Column {

                                Text(

                                    text =
                                        "NOMOR INVOICE OTOMATIS",

                                    fontSize = 9.sp,

                                    fontWeight =
                                        FontWeight.Bold,

                                    color =
                                        textTertiary
                                )

                                Text(

                                    text =
                                        nextInvNumber.ifEmpty {
                                            "INV/IPL/08/26/..."
                                        },

                                    fontFamily =
                                        FontFamily.Monospace,

                                    fontSize = 13.sp,

                                    fontWeight =
                                        FontWeight.Bold,

                                    color =
                                        ApexRed
                                )
                            }


                            Text(

                                text =
                                    Formatters
                                        .getCurrentDateStr(),

                                fontSize = 11.sp,

                                fontWeight =
                                    FontWeight.Medium,

                                color =
                                    textSecondary
                            )
                        }
                    }
                }
            }


            /* =================================================
               2. CUSTOMER
               ================================================= */

            item {

                Card(

                    modifier =
                        Modifier.fillMaxWidth(),

                    shape =
                        RoundedCornerShape(14.dp),

                    colors =
                        CardDefaults.cardColors(
                            containerColor =
                                cardBg
                        ),

                    border =
                        BorderStroke(
                            1.dp,
                            borderCol
                        )
                ) {

                    Column(
                        modifier =
                            Modifier.padding(14.dp)
                    ) {

                        Row(

                            modifier =
                                Modifier.fillMaxWidth(),

                            horizontalArrangement =
                                Arrangement.SpaceBetween,

                            verticalAlignment =
                                Alignment.CenterVertically
                        ) {

                            Row(
                                verticalAlignment =
                                    Alignment.CenterVertically
                            ) {

                                Icon(

                                    Icons.Default.Storefront,

                                    contentDescription =
                                        null,

                                    tint =
                                        ApexRed,

                                    modifier =
                                        Modifier.size(16.dp)
                                )

                                Spacer(
                                    modifier =
                                        Modifier.width(6.dp)
                                )

                                Text(

                                    text =
                                        "DATA CUSTOMER & LOGISTIK",

                                    fontSize = 10.sp,

                                    fontWeight =
                                        FontWeight.Bold,

                                    color =
                                        textTertiary
                                )
                            }


                            Surface(
                                shape = RoundedCornerShape(8.dp),
                                color = ApexRedContainer.copy(alpha = 0.5f),
                                modifier = Modifier.clickable { showNewCustomerDialog = true }
                            ) {
                                Row(
                                    modifier = Modifier.padding(horizontal = 9.dp, vertical = 5.dp),
                                    verticalAlignment = Alignment.CenterVertically
                                ) {
                                    Icon(Icons.Default.Add, contentDescription = null, tint = ApexRed, modifier = Modifier.size(13.dp))
                                    Spacer(modifier = Modifier.width(3.dp))
                                    Text(
                                        text = "Customer Baru",
                                        color = ApexRed,
                                        fontSize = 11.sp,
                                        fontWeight = FontWeight.Bold
                                    )
                                }
                            }
                        }


                        Spacer(
                            modifier =
                                Modifier.height(6.dp)
                        )


                        ExposedDropdownMenuBox(

                            expanded =
                                customerDropdownExpanded,

                            onExpandedChange = {

                                customerDropdownExpanded =
                                    !customerDropdownExpanded
                            }
                        ) {

                            OutlinedTextField(

                                value =

                                    selectedCustomer?.let {

                                        "${it.namaCustomer} (${it.namaBisnis ?: "-"})"

                                    } ?: "Pilih Mitra Customer...",

                                onValueChange = {},

                                readOnly = true,

                                trailingIcon = {

                                    ExposedDropdownMenuDefaults
                                        .TrailingIcon(
                                            expanded =
                                                customerDropdownExpanded
                                        )
                                },

                                modifier =
                                    Modifier
                                        .menuAnchor()
                                        .fillMaxWidth(),

                                shape =
                                    RoundedCornerShape(10.dp),

                                textStyle =
                                    stitchTextFieldStyle(
                                        textPrimary
                                    ),

                                colors =
                                    stitchTextFieldColors(
                                        textPrimary,
                                        subCardBg
                                    )
                            )


                            ExposedDropdownMenu(

                                expanded =
                                    customerDropdownExpanded,

                                onDismissRequest = {

                                    customerDropdownExpanded =
                                        false
                                },

                                modifier =
                                    Modifier.background(
                                        cardBg
                                    )
                            ) {

                                customers.forEach { cust ->

                                    DropdownMenuItem(

                                        text = {

                                            Column {

                                                Text(

                                                    text =
                                                        cust.namaCustomer,

                                                    fontWeight =
                                                        FontWeight.Bold,

                                                    color =
                                                        textPrimary
                                                )

                                                Text(

                                                    text =
                                                        "${cust.namaBisnis ?: "-"} • ${cust.alamat}",

                                                    fontSize = 11.sp,

                                                    color =
                                                        textSecondary
                                                )
                                            }
                                        },

                                        onClick = {

                                            viewModel
                                                .selectCustomer(
                                                    cust
                                                )

                                            customerDropdownExpanded =
                                                false
                                        }
                                    )
                                }
                            }
                        }


                        if (
                            selectedCustomer != null
                        ) {
                            if (customerInvoices.isNotEmpty()) {
                                Spacer(modifier = Modifier.height(8.dp))
                                Surface(
                                    shape = RoundedCornerShape(8.dp),
                                    color = StitchTertiaryContainer,
                                    border = BorderStroke(1.dp, StitchTertiary.copy(alpha = 0.4f)),
                                    modifier = Modifier
                                        .fillMaxWidth()
                                        .clickable { showReorderDialog = true }
                                ) {
                                    Row(
                                        modifier = Modifier.padding(horizontal = 10.dp, vertical = 7.dp),
                                        horizontalArrangement = Arrangement.SpaceBetween,
                                        verticalAlignment = Alignment.CenterVertically
                                    ) {
                                        Row(verticalAlignment = Alignment.CenterVertically) {
                                            Icon(Icons.Default.History, contentDescription = null, tint = StitchTertiaryDark, modifier = Modifier.size(15.dp))
                                            Spacer(modifier = Modifier.width(6.dp))
                                            Text(
                                                text = "${customerInvoices.size} Riwayat Order Sebelumnya Tersedia",
                                                fontSize = 11.sp,
                                                fontWeight = FontWeight.Medium,
                                                color = StitchTertiaryDark
                                            )
                                        }
                                        Text(
                                            text = "Order Ulang ➔",
                                            fontSize = 11.sp,
                                            fontWeight = FontWeight.Bold,
                                            color = StitchTertiaryDark
                                        )
                                    }
                                }
                            }

                            Spacer(
                                modifier =
                                    Modifier.height(10.dp)
                            )

                            Row(

                                modifier =
                                    Modifier
                                        .fillMaxWidth()
                                        .clip(
                                            RoundedCornerShape(
                                                8.dp
                                            )
                                        )
                                        .background(
                                            subCardBg
                                        )
                                        .padding(8.dp),

                                verticalAlignment =
                                    Alignment.CenterVertically
                            ) {

                                Icon(

                                    Icons.Default.Place,

                                    contentDescription =
                                        null,

                                    tint =
                                        textSecondary,

                                    modifier =
                                        Modifier.size(16.dp)
                                )

                                Spacer(
                                    modifier =
                                        Modifier.width(6.dp)
                                )

                                Text(

                                    text =
                                        "${alamatKirim ?: selectedCustomer!!.alamat}, ${selectedCustomer!!.lokasi ?: ""}",

                                    fontSize = 11.sp,

                                    color =
                                        textSecondary
                                )
                            }

                            // Alamat kirim: utama / tambahan / baru (tersimpan ke customer)
                            val daftarAlamat = selectedCustomer!!.semuaAlamat()
                            Spacer(modifier = Modifier.height(8.dp))
                            Text("Alamat kirim", fontSize = 11.sp, fontWeight = FontWeight.Bold, color = textTertiary)
                            Row(
                                modifier = Modifier.horizontalScroll(rememberScrollState()),
                                horizontalArrangement = Arrangement.spacedBy(6.dp)
                            ) {
                                daftarAlamat.forEachIndexed { i, alamat ->
                                    val dipilih = (alamatKirim ?: selectedCustomer!!.alamat.trim()) == alamat
                                    FilterChip(
                                        selected = dipilih,
                                        onClick = { viewModel.setAlamatKirim(if (i == 0) null else alamat) },
                                        label = { Text(alamat.take(28) + if (alamat.length > 28) "…" else "", fontSize = 11.sp) },
                                        colors = FilterChipDefaults.filterChipColors(selectedContainerColor = ApexRed, selectedLabelColor = Color.White)
                                    )
                                }
                                AssistChip(
                                    onClick = { showAlamatBaru = true },
                                    label = { Text("+ Alamat baru", fontSize = 11.sp, color = ApexRed) }
                                )
                            }

                            // Marketing penerima fee (kontak bertanda Marketing di Pengaturan > Supplier)
                            if (marketingList.isNotEmpty()) {
                                Spacer(modifier = Modifier.height(8.dp))
                                Text("Marketing (fee)", fontSize = 11.sp, fontWeight = FontWeight.Bold, color = textTertiary)
                                Row(
                                    modifier = Modifier.horizontalScroll(rememberScrollState()),
                                    horizontalArrangement = Arrangement.spacedBy(6.dp)
                                ) {
                                    (listOf<String?>(null) + marketingList).forEach { nama ->
                                        FilterChip(
                                            selected = marketing == nama,
                                            onClick = { viewModel.setMarketing(nama) },
                                            label = { Text(nama ?: "Tanpa marketing", fontSize = 11.sp) },
                                            colors = FilterChipDefaults.filterChipColors(selectedContainerColor = ApexRed, selectedLabelColor = Color.White)
                                        )
                                    }
                                }
                            }
                        }
                    }

                    if (isCustomerCreditLocked && overdueInvoices.isNotEmpty()) {
                        Spacer(modifier = Modifier.height(10.dp))
                        Surface(
                            shape = RoundedCornerShape(10.dp),
                            color = ApexRedContainer,
                            border = BorderStroke(1.dp, ApexRed),
                            modifier = Modifier.fillMaxWidth()
                        ) {
                            Row(
                                modifier = Modifier.padding(12.dp),
                                verticalAlignment = Alignment.CenterVertically
                            ) {
                                Icon(
                                    Icons.Default.Warning,
                                    contentDescription = null,
                                    tint = ApexRed,
                                    modifier = Modifier.size(22.dp)
                                )
                                Spacer(modifier = Modifier.width(10.dp))
                                Column {
                                    Text(
                                        text = "PERINGATAN PIUTANG OVERDUE (CREDIT ALERT)",
                                        fontWeight = FontWeight.Bold,
                                        fontSize = 11.5.sp,
                                        color = ApexRedDark
                                    )
                                    Text(
                                        text = "Customer memiliki ${overdueInvoices.size} invoice yang telah jatuh tempo belum lunas! Mohon verifikasi pelunasan sebelum memproses order.",
                                        fontSize = 10.5.sp,
                                        color = textPrimary
                                    )
                                }
                            }
                        }
                    }
                }
            }


            /* =================================================
               3. DEADLINE
               ================================================= */

            item {

                Card(

                    modifier =
                        Modifier.fillMaxWidth(),

                    shape =
                        RoundedCornerShape(14.dp),

                    colors =
                        CardDefaults.cardColors(
                            containerColor =
                                cardBg
                        ),

                    border =
                        BorderStroke(
                            1.dp,
                            borderCol
                        )
                ) {

                    Column(
                        modifier =
                            Modifier.padding(14.dp)
                    ) {

                        Row(
                            verticalAlignment =
                                Alignment.CenterVertically
                        ) {

                            Icon(

                                Icons.Default.EventAvailable,

                                contentDescription =
                                    null,

                                tint =
                                    ApexRed,

                                modifier =
                                    Modifier.size(16.dp)
                            )

                            Spacer(
                                modifier =
                                    Modifier.width(6.dp)
                            )

                            Text(

                                text =
                                    "TENGGAT WAKTU PENGIRIMAN",

                                fontSize = 10.sp,

                                fontWeight =
                                    FontWeight.Bold,

                                color =
                                    textTertiary
                            )
                        }


                        Spacer(
                            modifier =
                                Modifier.height(10.dp)
                        )


                        Row(

                            modifier =
                                Modifier
                                    .fillMaxWidth()
                                    .clip(
                                        RoundedCornerShape(8.dp)
                                    )
                                    .background(
                                        subCardBg
                                    )
                                    .clickable {
                                        datePickerDialog.show()
                                    }
                                    .padding(12.dp),

                            horizontalArrangement =
                                Arrangement.SpaceBetween,

                            verticalAlignment =
                                Alignment.CenterVertically
                        ) {

                            Column {

                                Text(

                                    text =
                                        "DEADLINE PESANAN HARUS DIKIRIM",

                                    fontSize = 9.sp,

                                    fontWeight =
                                        FontWeight.Bold,

                                    color =
                                        textTertiary
                                )

                                Text(

                                    text =
                                        deadlineTanggal.ifEmpty {
                                            "Pilih tanggal..."
                                        },

                                    fontSize = 14.sp,

                                    fontWeight =
                                        FontWeight.Bold,

                                    color =
                                        if (
                                            deadlineTanggal.isEmpty()
                                        ) {
                                            textSecondary
                                        } else {
                                            ApexRed
                                        }
                                )
                            }


                            Icon(

                                Icons.Default.CalendarMonth,

                                contentDescription =
                                    "Pilih Tanggal",

                                tint =
                                    ApexRed
                            )
                        }


                        if (
                            deadlineTanggal.isNotEmpty()
                        ) {

                            Spacer(
                                modifier =
                                    Modifier.height(6.dp)
                            )

                            val cek = cekJadwal
                            Text(
                                text = when {
                                    cek == null -> "Pastikan barang siap kirim sebelum tanggal ini agar sesuai permintaan customer."
                                    cek.selesai == null -> "Produksi tidak muat dalam setahun ke depan. Cek kapasitas di Jadwal Produksi."
                                    cek.telat -> "Tidak muat sebelum deadline: kurang ${com.gudangku.admin.ui.screens.production.jamTeks(cek.jamKurang)} jam. " +
                                        "Paling cepat selesai ${com.gudangku.admin.ui.screens.production.tanggalTeks(cek.selesai)}. Atur lembur atau tawarkan tanggal lain."
                                    else -> "Bisa. Produksi ± ${com.gudangku.admin.ui.screens.production.jamTeks(cek.jamPesanan)} jam, selesai paling cepat ${com.gudangku.admin.ui.screens.production.tanggalTeks(cek.selesai)}."
                                } + if (cek != null && cek.terdampak.isNotEmpty()) " ${cek.terdampak.size} order lain jadi lewat deadline." else "",
                                fontSize = 11.sp,
                                fontWeight = if (cek != null) FontWeight.SemiBold else FontWeight.Normal,
                                color = when {
                                    cek == null -> textSecondary
                                    cek.telat || cek.terdampak.isNotEmpty() -> ApexRed
                                    else -> Color(0xFF059669)
                                }
                            )
                        }
                    }
                }
            }


            /* =================================================
               5. HEADER ITEM PESANAN
               ================================================= */

            item {

                Row(

                    modifier =
                        Modifier.fillMaxWidth(),

                    horizontalArrangement =
                        Arrangement.SpaceBetween,

                    verticalAlignment =
                        Alignment.CenterVertically
                ) {

                    Text(

                        text =
                            "ITEM PESANAN & SPESIFIKASI SABLON (${draftItems.size})",

                        fontSize = 11.sp,

                        fontWeight =
                            FontWeight.Bold,

                        color =
                            textTertiary
                    )


                    Surface(

                        shape =
                            RoundedCornerShape(20.dp),

                        color =
                            StitchTertiaryContainer
                    ) {

                        Text(

                            text =
                                "${activePrintOptions.size} Cetakan Aktif",

                            fontSize = 9.sp,

                            fontWeight =
                                FontWeight.Bold,

                            color =
                                StitchTertiary,

                            modifier =
                                Modifier.padding(
                                    horizontal = 8.dp,
                                    vertical = 4.dp
                                )
                        )
                    }
                }
            }


            /* =================================================
               ITEM KOSONG
               ================================================= */

            if (
                draftItems.isEmpty()
            ) {

                item {

                    Box(

                        modifier =
                            Modifier
                                .fillMaxWidth()
                                .clip(
                                    RoundedCornerShape(10.dp)
                                )
                                .background(
                                    subCardBg
                                )
                                .padding(20.dp),

                        contentAlignment =
                            Alignment.Center
                    ) {

                        Text(

                            text =
                                "Belum ada item dipilih. Ketuk \"Tambah Barang\" di bawah atau gunakan 'Order Ulang'.",

                            fontSize = 11.sp,

                            color =
                                textSecondary
                        )
                    }
                }

            } else {


                /* =================================================
                   ITEM
                   ================================================= */

                // tutup yang dipasang ke body tampil di dalam kartu body-nya, bukan kartu sendiri
                val pairedLidCodes = draftItems
                    .filterNot { it.itemType.equals("TUTUP", true) }
                    .mapNotNull { it.pairedKode }
                    .toSet()
                val visibleItems = draftItems.withIndex().filterNot {
                    it.value.itemType.equals("TUTUP", true) && it.value.kodeBarang in pairedLidCodes
                }

                items(
                    items = visibleItems,
                    key = { it.value.id }
                ) { (index, item) ->

                    val prod = products.find { it.kodeBarang == item.kodeBarang }
                    val isLidItem = item.itemType.equals("TUTUP", true)
                    val lid = item.pairedKode?.let { kode ->
                        draftItems.withIndex().firstOrNull {
                            it.value.kodeBarang == kode && it.value.itemType.equals("TUTUP", true)
                        }
                    }
                    val lidProd = lid?.let { l -> products.find { it.kodeBarang == l.value.kodeBarang } }

                    Card(
                        modifier = Modifier.fillMaxWidth(),
                        shape = RoundedCornerShape(14.dp),
                        colors = CardDefaults.cardColors(containerColor = cardBg),
                        border = BorderStroke(1.dp, borderCol)
                    ) {
                        Column(
                            modifier = Modifier.padding(12.dp),
                            verticalArrangement = Arrangement.spacedBy(10.dp)
                        ) {

                            /* =================================
                               HEADER ITEM: SKU, NAMA, ATRIBUT
                               ================================= */

                            Row(
                                modifier = Modifier.fillMaxWidth(),
                                verticalAlignment = Alignment.Top
                            ) {
                                Column(
                                    modifier = Modifier.weight(1f),
                                    verticalArrangement = Arrangement.spacedBy(6.dp)
                                ) {
                                    InvoiceItemChip(item.kodeBarang, subCardBg, textPrimary, mono = true)
                                    Text(
                                        text = item.namaBarang.uppercase(),
                                        fontSize = 15.sp,
                                        fontWeight = FontWeight.ExtraBold,
                                        color = textPrimary
                                    )
                                    if (prod != null) {
                                        Row(
                                            modifier = Modifier.horizontalScroll(rememberScrollState()),
                                            horizontalArrangement = Arrangement.spacedBy(4.dp)
                                        ) {
                                            listOf("Bahan" to prod.material, "Warna" to prod.warna, "Size" to prod.ukuran)
                                                .filter { it.second.isNotBlank() && it.second != "-" }
                                                .forEach { (k, v) -> InvoiceItemChip("$k: ${v.uppercase()}", subCardBg, textSecondary) }
                                        }
                                    }
                                }
                                IconButton(onClick = { viewModel.removeItem(index) }) {
                                    Icon(Icons.Default.DeleteOutline, contentDescription = "Hapus barang", tint = ApexRed)
                                }
                            }


                            /* =================================
                               CETAKAN
                               ================================= */

                            Row(

                                verticalAlignment =
                                    Alignment.CenterVertically
                            ) {

                                Text(

                                    text =
                                        "Cetak:",

                                    fontSize = 10.sp,

                                    fontWeight =
                                        FontWeight.Bold,

                                    color =
                                        textSecondary,

                                    modifier =
                                        Modifier.width(42.dp)
                                )


                                val itemPrintOptions =
                                    getPrintOptionsForItem(
                                        item.printSablon
                                    )


                                if (
                                    itemPrintOptions.isEmpty()
                                ) {

                                    Text(

                                        text =
                                            "Belum ada opsi cetakan aktif. Atur melalui Pengaturan.",

                                        fontSize = 9.sp,

                                        color =
                                            ApexRed,

                                        modifier =
                                            Modifier.weight(1f)
                                    )

                                } else {

                                    Row(

                                        modifier =
                                            Modifier.fillMaxWidth(),

                                        horizontalArrangement =
                                            Arrangement.spacedBy(
                                                4.dp
                                            )
                                    ) {

                                        itemPrintOptions
                                            .forEach { option ->

                                                val isSelected =
                                                    item.printSablon ==
                                                            option

                                                val isInactiveHistory =
                                                    activePrintOptions
                                                        .none {
                                                            it.nama ==
                                                                    option
                                                        }


                                                Box(

                                                    modifier =
                                                        Modifier
                                                            .weight(1f)
                                                            .clip(
                                                                RoundedCornerShape(
                                                                    6.dp
                                                                )
                                                            )
                                                            .background(

                                                                if (
                                                                    isSelected
                                                                ) {
                                                                    ApexRed
                                                                } else {
                                                                    subCardBg
                                                                }
                                                            )
                                                            .clickable {

                                                                /*
                                                                 * Jika memilih Polos,
                                                                 * warna otomatis "-"
                                                                 */
                                                                val selectedColor =

                                                                    if (
                                                                        option ==
                                                                        "Polos"
                                                                    ) {

                                                                        "-"

                                                                    } else {

                                                                        /*
                                                                         * Kalau warna item
                                                                         * sekarang masih aktif,
                                                                         * pertahankan.
                                                                         *
                                                                         * Kalau sudah OFF,
                                                                         * gunakan warna aktif
                                                                         * pertama.
                                                                         */
                                                                        val currentColorStillActive =

                                                                            activeColorOptions
                                                                                .any {
                                                                                    it.nama ==
                                                                                            item.warnaSablon
                                                                                }


                                                                        if (
                                                                            currentColorStillActive
                                                                        ) {

                                                                            item.warnaSablon

                                                                        } else {

                                                                            activeColorOptions
                                                                                .firstOrNull()
                                                                                ?.nama
                                                                                ?: "-"
                                                                        }
                                                                    }


                                                                viewModel
                                                                    .updateItemSablon(

                                                                        index,

                                                                        option,

                                                                        selectedColor
                                                                    )
                                                            }
                                                            .padding(
                                                                vertical = 5.dp
                                                            ),

                                                    contentAlignment =
                                                        Alignment.Center
                                                ) {

                                                    Text(

                                                        text =

                                                            if (
                                                                isInactiveHistory
                                                            ) {
                                                                "$option*"
                                                            } else {
                                                                option
                                                            },

                                                        fontSize = 8.sp,

                                                        fontWeight =

                                                            if (
                                                                isSelected
                                                            ) {
                                                                FontWeight.Bold
                                                            } else {
                                                                FontWeight.Medium
                                                            },

                                                        color =

                                                            if (
                                                                isSelected
                                                            ) {
                                                                Color.White
                                                            } else {
                                                                textSecondary
                                                            },

                                                        maxLines = 1,

                                                        overflow =
                                                            TextOverflow.Ellipsis
                                                    )
                                                }
                                            }
                                    }
                                }
                            }


                            /*
                             * Informasi jika cetakan tersebut
                             * sekarang sudah dinonaktifkan.
                             */
                            if (

                                item.printSablon.isNotBlank() &&

                                item.printSablon != "Polos" &&

                                activePrintOptions.none {
                                    it.nama ==
                                            item.printSablon
                                }

                            ) {

                                Text(

                                    text =
                                        "* Pilihan ini berasal dari riwayat invoice dan sekarang dinonaktifkan.",

                                    fontSize = 9.sp,

                                    color =
                                        textSecondary
                                )
                            }


                            /* =================================
                               WARNA SABLON & TUTUP
                               ================================= */

                            if (
                                item.printSablon != "Polos"
                            ) {
                                // Pilihan Warna Sablon (1 Warna Tinta)
                                Row(
                                    modifier = Modifier.fillMaxWidth(),
                                    verticalAlignment = Alignment.CenterVertically
                                ) {
                                    Text(
                                        text = "Warna Sablon:",
                                        fontSize = 10.sp,
                                        fontWeight = FontWeight.Bold,
                                        color = textSecondary,
                                        modifier = Modifier.width(72.dp)
                                    )

                                    val itemColorOptions = getColorOptionsForItem(item.warnaSablon)

                                    if (itemColorOptions.isEmpty()) {
                                        Text(
                                            text = "Belum ada warna aktif · + Tambah warna",
                                            fontSize = 11.sp,
                                            color = ApexRed,
                                            modifier = Modifier
                                                .weight(1f)
                                                .clickable { addColorForIndex = index }
                                                .padding(vertical = 6.dp)
                                        )
                                    } else {
                                        Row(
                                            modifier = Modifier.fillMaxWidth(),
                                            horizontalArrangement = Arrangement.spacedBy(4.dp)
                                        ) {
                                            itemColorOptions.forEach { colorName ->
                                                val isSelected = item.warnaSablon == colorName
                                                val colorData = colorOptions.firstOrNull { it.nama == colorName }
                                                val isInactiveHistory = colorData != null && !colorData.isActive

                                                Box(
                                                    modifier = Modifier
                                                        .weight(1f)
                                                        .clip(RoundedCornerShape(6.dp))
                                                        .background(if (isSelected) StitchTertiary else subCardBg)
                                                        .clickable {
                                                            viewModel.updateItemSablon(
                                                                index,
                                                                item.printSablon,
                                                                colorName,
                                                                "-"
                                                            )
                                                        }
                                                        .padding(vertical = 5.dp),
                                                    contentAlignment = Alignment.Center
                                                ) {
                                                    Text(
                                                        text = if (isInactiveHistory) "$colorName*" else colorName,
                                                        fontSize = 8.sp,
                                                        fontWeight = if (isSelected) FontWeight.Bold else FontWeight.Medium,
                                                        color = if (isSelected) Color.White else textSecondary,
                                                        maxLines = 1,
                                                        overflow = TextOverflow.Ellipsis
                                                    )
                                                }
                                            }
                                            Box(
                                                modifier = Modifier
                                                    .clip(RoundedCornerShape(6.dp))
                                                    .border(1.dp, ApexRed.copy(alpha = 0.6f), RoundedCornerShape(6.dp))
                                                    .clickable { addColorForIndex = index }
                                                    .padding(horizontal = 8.dp, vertical = 5.dp),
                                                contentAlignment = Alignment.Center
                                            ) {
                                                Text("+ Warna", fontSize = 8.sp, fontWeight = FontWeight.Bold, color = ApexRed)
                                            }
                                        }
                                    }
                                }

                                // Preview Warna Sablon
                                val selectedColorData1 = colorOptions.firstOrNull { it.nama == item.warnaSablon }
                                if (selectedColorData1 != null) {
                                    Row(verticalAlignment = Alignment.CenterVertically) {
                                        Box(
                                            modifier = Modifier
                                                .size(10.dp)
                                                .clip(CircleShape)
                                                .background(parseHexColor(selectedColorData1.hexColor))
                                                .border(1.dp, borderCol, CircleShape)
                                        )
                                        Spacer(modifier = Modifier.width(5.dp))
                                        Text(
                                            text = "${selectedColorData1.nama} (${selectedColorData1.hexColor})",
                                            fontSize = 8.sp,
                                            fontFamily = FontFamily.Monospace,
                                            color = textSecondary
                                        )
                                    }
                                }
                            }

                            // Ukuran logo vs area cetak cup
                            if (item.itemType != "TUTUP") {
                                OutlinedTextField(
                                    value = item.ukuranLogo,
                                    onValueChange = { viewModel.updateItemUkuranLogo(index, it) },
                                    label = { Text("Ukuran logo (cm, lebar x tinggi)", fontSize = 11.sp) },
                                    placeholder = { Text(prod?.areaCetak?.let { "Maks $it" } ?: "Contoh 6x4") },
                                    singleLine = true,
                                    modifier = Modifier.fillMaxWidth()
                                )
                                com.gudangku.admin.data.repository.cekAreaCetak(item.ukuranLogo, prod?.areaCetak)?.let { peringatan ->
                                    Text(peringatan, fontSize = 11.sp, color = ApexRed, fontWeight = FontWeight.SemiBold)
                                }
                            }

                            HorizontalDivider(color = borderCol, thickness = 0.5.dp)

                            // invoice lama (order ulang) masih memakai "warna tutup"; tampilkan agar bisa dilepas
                            if (item.warnaTutup.isNotBlank() && item.warnaTutup != "-") {
                                Row(verticalAlignment = Alignment.CenterVertically) {
                                    Text(
                                        text = "Tutup lama: ${item.warnaTutup} · ${Formatters.formatNumber(item.qtyTutup)} pcs",
                                        fontSize = 11.sp,
                                        color = textSecondary,
                                        modifier = Modifier.weight(1f)
                                    )
                                    TextButton(onClick = { viewModel.updateItemWarnaTutup(index, "-") }) {
                                        Text("Lepas", fontSize = 11.sp, color = ApexRed)
                                    }
                                }
                            }

                            /* =================================
                               BODY | TUTUP (qty & harga masing-masing)
                               ================================= */

                            val uomRatio = prod?.uomDusToPcs ?: 1000
                            val hasUomConversion = uomRatio > 1
                            val isDusMode = hasUomConversion && item.selectedUom == "DUS"

                            Row(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .height(IntrinsicSize.Min),
                                horizontalArrangement = Arrangement.spacedBy(8.dp)
                            ) {
                                InvoiceItemPartBox(
                                    label = if (isLidItem) "TUTUP" else "BODY",
                                    title = if (isLidItem) item.namaBarang else "Cup body",
                                    subtitle = labelStok(item.kodeBarang, prod?.stockQty ?: 0),
                                    qty = item.qty,
                                    step = if (isDusMode) uomRatio else 500,
                                    harga = item.hargaSatuan,
                                    onQtyChange = { viewModel.updateItemQty(index, it) },
                                    onHargaChange = { viewModel.updateItemHarga(index, it) },
                                    borderCol = borderCol,
                                    textPrimary = textPrimary,
                                    textSecondary = textSecondary,
                                    modifier = Modifier.weight(1f).fillMaxHeight()
                                )
                                if (!isLidItem) {
                                    if (lid != null) {
                                        InvoiceItemPartBox(
                                            label = "TUTUP",
                                            title = lid.value.namaBarang,
                                            subtitle = (listOfNotNull(lidProd?.material, lidProd?.warna).filter { it.isNotBlank() && it != "-" } +
                                                labelStok(lid.value.kodeBarang, lidProd?.stockQty ?: 0).lowercase()).joinToString(" · "),
                                            qty = lid.value.qty,
                                            step = 500,
                                            harga = lid.value.hargaSatuan,
                                            onQtyChange = { viewModel.updateItemQty(lid.index, it) },
                                            onHargaChange = { viewModel.updateItemHarga(lid.index, it) },
                                            borderCol = borderCol,
                                            textPrimary = textPrimary,
                                            textSecondary = textSecondary,
                                            modifier = Modifier.weight(1f).fillMaxHeight(),
                                            actions = {
                                                IconButton(
                                                    onClick = {
                                                        productCategoryTab = 1
                                                        pickerForBodyId = item.id
                                                    },
                                                    modifier = Modifier.size(32.dp)
                                                ) {
                                                    Icon(Icons.Default.SwapHoriz, contentDescription = "Ganti tutup", tint = ApexRed, modifier = Modifier.size(18.dp))
                                                }
                                                IconButton(
                                                    onClick = { viewModel.detachLid(item.id) },
                                                    modifier = Modifier.size(32.dp)
                                                ) {
                                                    Icon(Icons.Default.Close, contentDescription = "Lepas tutup", tint = textSecondary, modifier = Modifier.size(18.dp))
                                                }
                                            }
                                        )
                                    } else {
                                        OutlinedButton(
                                            onClick = {
                                                productCategoryTab = 1
                                                pickerForBodyId = item.id
                                            },
                                            modifier = Modifier.weight(1f).fillMaxHeight(),
                                            shape = RoundedCornerShape(10.dp),
                                            border = BorderStroke(1.dp, ApexRed.copy(alpha = 0.5f)),
                                            colors = ButtonDefaults.outlinedButtonColors(contentColor = ApexRed)
                                        ) {
                                            Text("+ Pakai tutup", fontSize = 12.sp, fontWeight = FontWeight.Bold)
                                        }
                                    }
                                }
                            }

                            prod?.takeIf { it.moq > 0 && item.qty < it.moq }?.let { p ->
                                Text(
                                    text = "Di bawah MOQ ${Formatters.formatNumber(p.moq)} pcs · pesanan perlu ACC Owner",
                                    fontSize = 11.sp,
                                    fontWeight = FontWeight.Bold,
                                    color = Color(0xFF92400E),
                                    modifier = Modifier
                                        .clip(RoundedCornerShape(6.dp))
                                        .background(Color(0xFFFEF3C7))
                                        .padding(horizontal = 8.dp, vertical = 4.dp)
                                )
                            }

                            if (hasUomConversion) {
                                Row(verticalAlignment = Alignment.CenterVertically) {
                                    Surface(
                                        shape = RoundedCornerShape(6.dp),
                                        color = if (isDusMode) ApexRedContainer else subCardBg,
                                        modifier = Modifier.clickable {
                                            if (isDusMode) {
                                                viewModel.updateItemUom(index, "PCS")
                                            } else {
                                                viewModel.updateItemUom(index, "DUS")
                                                if (item.qty < uomRatio) viewModel.updateItemQty(index, uomRatio)
                                            }
                                        }
                                    ) {
                                        Text(
                                            text = if (isDusMode) "Satuan: Dus" else "Satuan: Pcs",
                                            fontSize = 11.sp,
                                            fontWeight = FontWeight.Bold,
                                            color = if (isDusMode) ApexRedDark else textSecondary,
                                            modifier = Modifier.padding(horizontal = 8.dp, vertical = 6.dp)
                                        )
                                    }
                                    if (isDusMode) {
                                        Spacer(modifier = Modifier.width(8.dp))
                                        Text(
                                            text = "${item.qty / uomRatio} Dus (1 Dus = ${Formatters.formatNumber(uomRatio)} Pcs)",
                                            fontSize = 11.sp,
                                            color = ApexRed
                                        )
                                    }
                                }
                            }

                            /* =================================
                               TOTAL PER PCS & SUBTOTAL
                               ================================= */

                            Row(verticalAlignment = Alignment.CenterVertically) {
                                Text("Margin", fontSize = 12.sp, color = textSecondary, modifier = Modifier.weight(1f))
                                InvoiceMarginBadge(marginPerItem[item.id])
                            }

                            val lidHarga = lid?.value?.hargaSatuan ?: 0.0
                            Row(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .clip(RoundedCornerShape(10.dp))
                                    .background(StitchTertiaryContainer)
                                    .padding(horizontal = 12.dp, vertical = 10.dp),
                                horizontalArrangement = Arrangement.SpaceBetween,
                                verticalAlignment = Alignment.CenterVertically
                            ) {
                                Column(modifier = Modifier.weight(1f)) {
                                    Text(
                                        text = if (lid != null) "Body ${Formatters.formatRupiah(item.hargaSatuan)} + Tutup ${Formatters.formatRupiah(lidHarga)}"
                                        else "Harga ${Formatters.formatRupiah(item.hargaSatuan)} / pcs",
                                        fontSize = 12.sp,
                                        color = StitchTertiaryDark
                                    )
                                    Text(
                                        text = "Subtotal ${Formatters.formatRupiah(item.subtotal + (lid?.value?.subtotal ?: 0.0))}",
                                        fontSize = 11.sp,
                                        color = StitchTertiaryDark
                                    )
                                }
                                Column(horizontalAlignment = Alignment.End) {
                                    Text("Total / pcs", fontSize = 10.sp, color = StitchTertiaryDark)
                                    Text(
                                        text = Formatters.formatRupiah(item.hargaSatuan + lidHarga),
                                        fontSize = 16.sp,
                                        fontWeight = FontWeight.Bold,
                                        color = StitchTertiaryDark
                                    )
                                }
                            }
                        }
                    }
                }
            }


            item {
                OutlinedButton(
                    onClick = {
                        productCategoryTab = 0
                        pickerForBodyId = ""
                    },
                    modifier = Modifier
                        .fillMaxWidth()
                        .height(48.dp),
                    shape = RoundedCornerShape(12.dp),
                    border = BorderStroke(1.dp, ApexRed.copy(alpha = 0.6f)),
                    colors = ButtonDefaults.outlinedButtonColors(contentColor = ApexRed)
                ) {
                    Icon(Icons.Default.Add, contentDescription = null, modifier = Modifier.size(18.dp))
                    Spacer(modifier = Modifier.width(8.dp))
                    Text("Tambah Barang (pilih dari stok)", fontWeight = FontWeight.SemiBold, fontSize = 13.sp)
                }
            }


            /* =================================================
               6. LAMPIRAN DESAIN SABLON (SPESIFIKASI OPERATOR)
               ================================================= */

            item {
                Card(
                    modifier = Modifier.fillMaxWidth(),
                    shape = RoundedCornerShape(StitchRadius.card),
                    colors = CardDefaults.cardColors(containerColor = cardBg),
                    border = BorderStroke(1.dp, borderCol)
                ) {
                    Column(
                        modifier = Modifier.padding(14.dp),
                        verticalArrangement = Arrangement.spacedBy(10.dp)
                    ) {
                        Row(
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.SpaceBetween,
                            modifier = Modifier.fillMaxWidth()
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
                                    Icon(
                                        Icons.Default.Palette,
                                        contentDescription = null,
                                        tint = ApexRed,
                                        modifier = Modifier.size(16.dp)
                                    )
                                }
                                Spacer(modifier = Modifier.width(8.dp))
                                Column {
                                    Text(
                                        text = "LAMPIRAN DESAIN SABLON",
                                        fontSize = 11.sp,
                                        fontWeight = FontWeight.Bold,
                                        color = textPrimary
                                    )
                                    Text(
                                        text = "Spesifikasi Visual Cetak",
                                        fontSize = 10.sp,
                                        color = textSecondary
                                    )
                                }
                            }
                            if (!desainPath.isNullOrBlank()) {
                                Surface(
                                    shape = RoundedCornerShape(StitchRadius.chipLg),
                                    color = StitchTertiaryContainer,
                                    border = BorderStroke(1.dp, StitchTertiary.copy(alpha = 0.25f))
                                ) {
                                    Text(
                                        text = "TERLAMPIR",
                                        fontSize = 9.sp,
                                        fontWeight = FontWeight.Bold,
                                        color = StitchTertiaryDark,
                                        letterSpacing = 0.5.sp,
                                        modifier = Modifier.padding(horizontal = 8.dp, vertical = 4.dp)
                                    )
                                }
                            }
                        }

                        Text(
                            text = "Unggah file mockup desain sablon agar operator jadwal produksi mengetahui visual acuan cetak dengan tepat (spesifikasi, bentuk & warna).",
                            fontSize = 11.sp,
                            color = textSecondary
                        )

                        // Galeri desain customer: pesan ulang cukup pilih desain lama
                        val desainLama by produceState(initialValue = emptyList<com.gudangku.admin.data.local.entities.InvoiceEntity>(), selectedCustomer?.id) {
                            value = selectedCustomer?.id?.let { viewModel.desainLamaCustomer(it) } ?: emptyList()
                        }
                        if (desainLama.isNotEmpty()) {
                            Text("Desain lama customer ini (ketuk untuk pakai)", fontSize = 11.sp, fontWeight = FontWeight.SemiBold, color = textSecondary)
                            com.gudangku.admin.ui.components.GaleriDesain(desainLama, dipilih = desainPath) { viewModel.setDesainPath(it) }
                        }

                        if (!desainPath.isNullOrBlank()) {
                            Box(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .height(180.dp)
                                    .clip(RoundedCornerShape(10.dp))
                                    .background(subCardBg)
                                    .border(1.dp, borderCol, RoundedCornerShape(10.dp)),
                                contentAlignment = Alignment.Center
                            ) {
                                AsyncImage(
                                    model = com.gudangku.admin.ui.components.modelGambar(desainPath!!),
                                    contentDescription = "Desain Sablon",
                                    contentScale = ContentScale.Fit,
                                    modifier = Modifier.fillMaxSize()
                                )
                            }

                            Row(
                                modifier = Modifier.fillMaxWidth(),
                                horizontalArrangement = Arrangement.spacedBy(8.dp)
                            ) {
                                OutlinedButton(
                                    onClick = {
                                        photoPickerLauncher.launch(
                                            PickVisualMediaRequest(ActivityResultContracts.PickVisualMedia.ImageOnly)
                                        )
                                    },
                                    modifier = Modifier.weight(1f).height(40.dp),
                                    shape = RoundedCornerShape(8.dp),
                                    border = BorderStroke(1.dp, borderCol),
                                    colors = ButtonDefaults.outlinedButtonColors(contentColor = textPrimary)
                                ) {
                                    Icon(Icons.Default.Edit, contentDescription = null, modifier = Modifier.size(14.dp))
                                    Spacer(modifier = Modifier.width(6.dp))
                                    Text("Ganti Desain", fontSize = 11.sp)
                                }

                                OutlinedButton(
                                    onClick = { viewModel.setDesainPath(null) },
                                    modifier = Modifier.weight(1f).height(40.dp),
                                    shape = RoundedCornerShape(8.dp),
                                    border = BorderStroke(1.dp, ApexRed.copy(alpha = 0.5f)),
                                    colors = ButtonDefaults.outlinedButtonColors(contentColor = ApexRed)
                                ) {
                                    Icon(Icons.Default.DeleteOutline, contentDescription = null, modifier = Modifier.size(14.dp))
                                    Spacer(modifier = Modifier.width(6.dp))
                                    Text("Hapus", fontSize = 11.sp)
                                }
                            }
                        } else {
                            OutlinedButton(
                                onClick = {
                                    photoPickerLauncher.launch(
                                        PickVisualMediaRequest(ActivityResultContracts.PickVisualMedia.ImageOnly)
                                    )
                                },
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .height(46.dp),
                                shape = RoundedCornerShape(10.dp),
                                border = BorderStroke(1.dp, ApexRed.copy(alpha = 0.6f)),
                                colors = ButtonDefaults.outlinedButtonColors(contentColor = ApexRed)
                            ) {
                                Icon(
                                    Icons.Default.AddPhotoAlternate,
                                    contentDescription = null,
                                    modifier = Modifier.size(18.dp)
                                )
                                Spacer(modifier = Modifier.width(8.dp))
                                Text(
                                    text = "Pilih Gambar Desain Sablon",
                                    fontWeight = FontWeight.SemiBold,
                                    fontSize = 12.sp
                                )
                            }
                        }
                    }
                }
            }


            /* =================================================
               CATATAN DI INVOICE (centang per invoice)
               ================================================= */

            item {
                Card(
                    modifier = Modifier.fillMaxWidth(),
                    shape = RoundedCornerShape(14.dp),
                    colors = CardDefaults.cardColors(containerColor = cardBg),
                    border = BorderStroke(1.dp, borderCol)
                ) {
                    Column(
                        modifier = Modifier.padding(14.dp),
                        verticalArrangement = Arrangement.spacedBy(4.dp)
                    ) {
                        Text("CATATAN DI INVOICE", fontSize = 11.sp, fontWeight = FontWeight.Bold, color = textTertiary)
                        semuaCatatan.forEach { note ->
                            val checked = note in catatanTerpilih
                            Row(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .clickable { viewModel.toggleCatatan(note) },
                                verticalAlignment = Alignment.CenterVertically
                            ) {
                                Checkbox(
                                    checked = checked,
                                    onCheckedChange = { viewModel.toggleCatatan(note) },
                                    colors = CheckboxDefaults.colors(checkedColor = ApexRed)
                                )
                                Text(note, fontSize = 13.sp, color = textPrimary, modifier = Modifier.weight(1f))
                            }
                        }
                        OutlinedTextField(
                            value = catatanKhusus,
                            onValueChange = { viewModel.setCatatanKhusus(it) },
                            label = stitchLabel("Catatan khusus (opsional)", textPrimary),
                            modifier = Modifier.fillMaxWidth(),
                            textStyle = stitchTextFieldStyle(textPrimary),
                            colors = stitchTextFieldColors(textPrimary, subCardBg)
                        )
                    }
                }
            }


            /* =================================================
               7. RINGKASAN PEMBAYARAN
               ================================================= */

            item {

                Card(

                    modifier =
                        Modifier.fillMaxWidth(),

                    shape =
                        RoundedCornerShape(14.dp),

                    colors =
                        CardDefaults.cardColors(
                            containerColor =
                                subCardBg
                        ),

                    border =
                        BorderStroke(
                            1.dp,
                            borderCol
                        )
                ) {

                    Column(

                        modifier =
                            Modifier.padding(14.dp),

                        verticalArrangement =
                            Arrangement.spacedBy(10.dp)
                    ) {

                        Row(

                            modifier =
                                Modifier.fillMaxWidth(),

                            horizontalArrangement =
                                Arrangement.SpaceBetween,

                            verticalAlignment =
                                Alignment.CenterVertically
                        ) {

                            Text(

                                text =
                                    "Sub Total",

                                fontSize = 12.sp,

                                color =
                                    textSecondary
                            )


                            Text(

                                text =
                                    Formatters
                                        .formatRupiah(
                                            subtotal
                                        ),

                                fontSize = 13.sp,

                                fontWeight =
                                    FontWeight.Bold,

                                color =
                                    textPrimary
                            )
                        }

                        Row(modifier = Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                            Text("Margin pesanan", fontSize = 12.sp, color = textSecondary, modifier = Modifier.weight(1f))
                            InvoiceMarginBadge(marginInvoice)
                        }
                        if (marginInvoice?.let { it < Formatters.MARGIN_MIN_PERSEN } == true) {
                            Text(
                                text = "Margin di bawah ${Formatters.MARGIN_MIN_PERSEN.toInt()}%: pesanan masuk Persetujuan Owner dulu, stok baru dipotong setelah disetujui.",
                                fontSize = 11.sp,
                                color = ApexRed
                            )
                        }

                        /* SYARAT PEMBAYARAN (TOP) */
                        Column(modifier = Modifier.fillMaxWidth()) {
                            Text(
                                text = "Syarat Pembayaran (Term of Payment)",
                                fontSize = 11.sp,
                                fontWeight = FontWeight.Bold,
                                color = StitchTertiary
                            )
                            Spacer(modifier = Modifier.height(6.dp))
                            Row(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .horizontalScroll(rememberScrollState()),
                                horizontalArrangement = Arrangement.spacedBy(6.dp)
                            ) {
                                listOf(
                                    Pair("CASH", "Lunas Tunai"),
                                    Pair("DP_COD", "DP + COD"),
                                    Pair("TEMPO_7", "Tempo 7 Hari"),
                                    Pair("TEMPO_14", "Tempo 14 Hari"),
                                    Pair("TEMPO_30", "Tempo 30 Hari")
                                ).forEach { (key, label) ->
                                    val isSelected = paymentTerms == key
                                    FilterChip(
                                        selected = isSelected,
                                        onClick = { viewModel.setPaymentTerms(key) },
                                        label = {
                                            Text(
                                                text = label,
                                                fontSize = 11.sp,
                                                fontWeight = if (isSelected) FontWeight.Bold else FontWeight.Normal
                                            )
                                        },
                                        colors = FilterChipDefaults.filterChipColors(
                                            selectedContainerColor = ApexRed,
                                            selectedLabelColor = Color.White
                                        )
                                    )
                                }
                            }
                        }

                        Spacer(modifier = Modifier.height(10.dp))

                        Row(
                            modifier =
                                Modifier.fillMaxWidth(),

                            horizontalArrangement =
                                Arrangement.spacedBy(10.dp)
                        ) {


                            /* DISKON */

                            Column(
                                modifier =
                                    Modifier.weight(1f)
                            ) {

                                Text(

                                    text =
                                        "Diskon (%)",

                                    fontSize = 11.sp,

                                    fontWeight =
                                        FontWeight.Bold,

                                    color =
                                        textSecondary
                                )


                                Spacer(
                                    modifier =
                                        Modifier.height(4.dp)
                                )


                                OutlinedTextField(

                                    value =
                                        diskonInputStr,

                                    onValueChange = {

                                        diskonInputStr =
                                            it.filter {
                                                    c ->
                                                c.isDigit()
                                            }

                                        viewModel
                                            .setDiskonPersen(

                                                diskonInputStr
                                                    .toDoubleOrNull()
                                                    ?: 0.0
                                            )
                                    },

                                    modifier =
                                        Modifier
                                            .fillMaxWidth()
                                            .heightIn(
                                                min = 48.dp
                                            ),

                                    singleLine = true,

                                    shape =
                                        RoundedCornerShape(
                                            10.dp
                                        ),

                                    suffix = {

                                        Text(

                                            text =
                                                "%",

                                            fontSize = 12.sp,

                                            color =
                                                textPrimary
                                        )
                                    },

                                    textStyle =
                                        stitchTextFieldStyle(
                                            textPrimary
                                        ).copy(
                                            fontSize = 13.sp
                                        ),

                                    keyboardOptions =
                                        androidx.compose.foundation.text
                                            .KeyboardOptions(

                                                keyboardType =
                                                    androidx.compose.ui.text
                                                        .input
                                                        .KeyboardType
                                                        .Number
                                            ),

                                    colors =
                                        stitchTextFieldColors(
                                            textPrimary,
                                            cardBg
                                        )
                                )


                                Text(

                                    text =
                                        "- ${Formatters.formatRupiah(diskonNominal)}",

                                    fontSize = 11.sp,

                                    fontWeight =
                                        FontWeight.Bold,

                                    color =
                                        ApexRed,

                                    modifier =
                                        Modifier.padding(
                                            top = 4.dp
                                        )
                                )
                            }


                            /* DP */

                            Column(
                                modifier =
                                    Modifier.weight(1f)
                            ) {

                                Text(

                                    text =
                                        "Down Payment (DP)",

                                    fontSize = 11.sp,

                                    fontWeight =
                                        FontWeight.Bold,

                                    color =
                                        StitchTertiary
                                )


                                Spacer(
                                    modifier =
                                        Modifier.height(4.dp)
                                )


                                OutlinedTextField(

                                    value =
                                        dpInputStr,

                                    onValueChange = {
                                        dpInputStr = Formatters.formatInputRibuan(it)
                                        viewModel.setDownPayment(
                                            Formatters.parseInputRibuan(dpInputStr)
                                        )
                                    },

                                    prefix = {

                                        Text(

                                            text =
                                                "Rp ",

                                            fontSize = 12.sp,

                                            color =
                                                textPrimary
                                        )
                                    },

                                    modifier =
                                        Modifier
                                            .fillMaxWidth()
                                            .heightIn(
                                                min = 48.dp
                                            ),

                                    singleLine = true,

                                    shape =
                                        RoundedCornerShape(
                                            10.dp
                                        ),

                                    textStyle =
                                        stitchTextFieldStyle(
                                            textPrimary
                                        ).copy(
                                            fontSize = 13.sp
                                        ),

                                    keyboardOptions =
                                        androidx.compose.foundation.text
                                            .KeyboardOptions(

                                                keyboardType =
                                                    androidx.compose.ui.text
                                                        .input
                                                        .KeyboardType
                                                        .Number
                                            ),

                                    colors =
                                        stitchTextFieldColors(
                                            textPrimary,
                                            cardBg
                                        )
                                )
                            }
                        }

                        // Panel Konfirmasi Verifikasi Penerimaan Uang DP & Bukti Transfer
                        val currentDpNum = Formatters.parseInputRibuan(dpInputStr)
                        if (currentDpNum > 0.0) {
                            Card(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .padding(vertical = 4.dp),
                                shape = RoundedCornerShape(10.dp),
                                colors = CardDefaults.cardColors(
                                    containerColor = if (isDark) CardDarkElevated else SurfaceContainerLow
                                ),
                                border = BorderStroke(1.dp, if (catatDpKeCashflow) StitchTertiary.copy(alpha = 0.5f) else borderCol)
                            ) {
                                Column(
                                    modifier = Modifier.padding(12.dp),
                                    verticalArrangement = Arrangement.spacedBy(8.dp)
                                ) {
                                    Row(
                                        modifier = Modifier.fillMaxWidth(),
                                        horizontalArrangement = Arrangement.SpaceBetween,
                                        verticalAlignment = Alignment.CenterVertically
                                    ) {
                                        Column(modifier = Modifier.weight(1f)) {
                                            Text(
                                                text = "Konfirmasi Penerimaan Uang DP",
                                                fontSize = 11.sp,
                                                fontWeight = FontWeight.Bold,
                                                color = textPrimary
                                            )
                                            Text(
                                                text = if (catatDpKeCashflow) "✅ Uang sudah masuk riil (Dicatat ke Cashflow)" else "ℹ️ Uang belum diterima (Invoice ditagihkan dulu)",
                                                fontSize = 9.sp,
                                                color = if (catatDpKeCashflow) StitchTertiaryDark else textSecondary
                                            )
                                        }
                                        Switch(
                                            checked = catatDpKeCashflow,
                                            onCheckedChange = { catatDpKeCashflow = it }
                                        )
                                    }

                                    if (catatDpKeCashflow) {
                                        Row(
                                            modifier = Modifier.fillMaxWidth(),
                                            horizontalArrangement = Arrangement.spacedBy(6.dp),
                                            verticalAlignment = Alignment.CenterVertically
                                        ) {
                                            Text("Rekening Masuk:", fontSize = 10.sp, fontWeight = FontWeight.Medium, color = textSecondary)
                                            rekeningDpList.forEach { rek ->
                                                val isSel = rekeningPenerimaDp == rek
                                                Surface(
                                                    shape = RoundedCornerShape(12.dp),
                                                    color = if (isSel) ApexRed else cardBg,
                                                    border = if (isSel) null else BorderStroke(1.dp, borderCol),
                                                    modifier = Modifier.clickable { rekeningPenerimaDp = rek }
                                                ) {
                                                    Text(
                                                        text = rek,
                                                        fontSize = 9.sp,
                                                        fontWeight = if (isSel) FontWeight.Bold else FontWeight.Normal,
                                                        color = if (isSel) Color.White else textPrimary,
                                                        modifier = Modifier.padding(horizontal = 8.dp, vertical = 3.dp)
                                                    )
                                                }
                                            }
                                        }

                                        Row(
                                            modifier = Modifier.fillMaxWidth(),
                                            horizontalArrangement = Arrangement.SpaceBetween,
                                            verticalAlignment = Alignment.CenterVertically
                                        ) {
                                            Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.weight(1f)) {
                                                Icon(
                                                    imageVector = if (buktiDpUriStr != null) Icons.Default.CheckCircle else Icons.Default.Receipt,
                                                    contentDescription = null,
                                                    tint = if (buktiDpUriStr != null) StitchTertiaryDark else textSecondary,
                                                    modifier = Modifier.size(15.dp)
                                                )
                                                Spacer(modifier = Modifier.width(6.dp))
                                                Text(
                                                    text = if (buktiDpUriStr != null) "Bukti transfer terlampir" else "Bukti transfer (Opsional)",
                                                    fontSize = 10.sp,
                                                    color = if (buktiDpUriStr != null) textPrimary else textSecondary,
                                                    fontWeight = if (buktiDpUriStr != null) FontWeight.SemiBold else FontWeight.Normal
                                                )
                                            }

                                            OutlinedButton(
                                                onClick = {
                                                    buktiDpPickerLauncher.launch(
                                                        PickVisualMediaRequest(ActivityResultContracts.PickVisualMedia.ImageOnly)
                                                    )
                                                },
                                                shape = RoundedCornerShape(8.dp),
                                                contentPadding = PaddingValues(horizontal = 8.dp, vertical = 3.dp),
                                                enabled = !isUploadingBuktiDp
                                            ) {
                                                if (isUploadingBuktiDp) {
                                                    CircularProgressIndicator(modifier = Modifier.size(12.dp), strokeWidth = 2.dp)
                                                } else {
                                                    Icon(Icons.Default.AttachFile, contentDescription = null, modifier = Modifier.size(13.dp))
                                                    Spacer(modifier = Modifier.width(4.dp))
                                                    Text(if (buktiDpUriStr != null) "Ganti Bukti" else "Pilih Bukti", fontSize = 10.sp)
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }



                        HorizontalDivider(
                            color =
                                borderCol
                        )


                        Row(

                            modifier =
                                Modifier.fillMaxWidth(),

                            horizontalArrangement =
                                Arrangement.SpaceBetween,

                            verticalAlignment =
                                Alignment.CenterVertically
                        ) {

                            Text(

                                text =
                                    "Total Invoice",

                                fontSize = 12.sp,

                                fontWeight =
                                    FontWeight.Bold,

                                color =
                                    textPrimary
                            )


                            Text(

                                text =
                                    Formatters
                                        .formatRupiah(
                                            grandTotal
                                        ),

                                fontSize = 14.sp,

                                fontWeight =
                                    FontWeight.Bold,

                                color =
                                    textPrimary
                            )
                        }


                        Row(

                            modifier =
                                Modifier.fillMaxWidth(),

                            horizontalArrangement =
                                Arrangement.SpaceBetween,

                            verticalAlignment =
                                Alignment.CenterVertically
                        ) {

                            Text(

                                text =
                                    "SISA TAGIHAN",

                                fontSize = 12.sp,

                                fontWeight =
                                    FontWeight.Bold,

                                color =
                                    ApexRed
                            )


                            Text(

                                text =
                                    Formatters
                                        .formatRupiah(
                                            sisaTagihan
                                        ),

                                fontSize = 18.sp,

                                fontWeight =
                                    FontWeight.Bold,

                                color =
                                    ApexRed
                            )
                        }


                        Row(

                            modifier =
                                Modifier
                                    .fillMaxWidth()
                                    .clip(
                                        RoundedCornerShape(8.dp)
                                    )
                                    .background(
                                        cardBg
                                    )
                                    .padding(8.dp),

                            verticalAlignment =
                                Alignment.CenterVertically
                        ) {

                            Icon(

                                Icons.Default.RecordVoiceOver,

                                contentDescription =
                                    null,

                                tint =
                                    textTertiary,

                                modifier =
                                    Modifier.size(15.dp)
                            )


                            Spacer(
                                modifier =
                                    Modifier.width(6.dp)
                            )


                            Text(

                                text =
                                    "Terbilang: ${Formatters.formatTerbilangRupiah(grandTotal)}",

                                fontSize = 10.sp,

                                fontWeight =
                                    FontWeight.Medium,

                                color =
                                    textSecondary
                            )
                        }
                    }
                }
            }


            /* =================================================
               ERROR
               ================================================= */

            if (errorMessage != null) {
                item {
                    Surface(
                        shape = RoundedCornerShape(10.dp),
                        color = Color(0xFFFEF2F2),
                        border = BorderStroke(1.dp, ApexRed.copy(alpha = 0.5f)),
                        modifier = Modifier
                            .fillMaxWidth()
                            .padding(vertical = 4.dp)
                    ) {
                        Row(
                            modifier = Modifier.padding(12.dp),
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Icon(
                                Icons.Default.ErrorOutline,
                                contentDescription = null,
                                tint = ApexRed,
                                modifier = Modifier.size(20.dp)
                            )
                            Spacer(modifier = Modifier.width(10.dp))
                            Text(
                                text = errorMessage!!,
                                color = ApexRedDark,
                                fontSize = 12.sp,
                                fontWeight = FontWeight.SemiBold
                            )
                        }
                    }
                }
            }


            /* =================================================
               7. ACTION
               ================================================= */

            item {

                Row(

                    modifier =
                        Modifier.fillMaxWidth(),

                    horizontalArrangement =
                        Arrangement.spacedBy(10.dp)
                ) {


                    /* DRAFT */
                    OutlinedButton(
                        onClick = {
                            coroutineScope.launch {
                                viewModel.submitInvoice(
                                    status = "Draft",
                                    buktiDpUri = null,
                                    asDraft = true,
                                    onSuccess = { invId ->
                                        navController.navigate(Screen.OrderDetail.createRoute(invId)) {
                                            popUpTo(Screen.Invoices.route)
                                        }
                                    }
                                )
                            }
                        },
                        modifier = Modifier
                            .weight(1f)
                            .height(48.dp),
                        shape = RoundedCornerShape(12.dp),
                        border = BorderStroke(1.dp, borderCol),
                        colors = ButtonDefaults.outlinedButtonColors(contentColor = textPrimary),
                        enabled = !isSaving
                    ) {
                        Icon(
                            Icons.Default.Drafts,
                            contentDescription = null,
                            tint = textPrimary,
                            modifier = Modifier.size(16.dp)
                        )
                        Spacer(modifier = Modifier.width(6.dp))
                        Text(
                            text = "Simpan Draft",
                            fontWeight = FontWeight.Bold,
                            fontSize = 12.sp,
                            color = textPrimary,
                            maxLines = 1
                        )
                    }

                    /* SIMPAN & CETAK PDF */
                    Button(
                        onClick = {
                            coroutineScope.launch {
                                val currentDp = Formatters.parseInputRibuan(dpInputStr)
                                if (catatDpKeCashflow && currentDp > 0.0 &&
                                    !com.gudangku.admin.ui.screens.cashflow.isRekeningTunai(rekeningPenerimaDp) && buktiDpUriStr == null
                                ) {
                                    Toast.makeText(context, "DP lewat transfer wajib melampirkan foto bukti transfer.", Toast.LENGTH_SHORT).show()
                                    return@launch
                                }
                                val targetStatus = if (currentDp > 0.0) {
                                    if (catatDpKeCashflow) "DP" else "Draft"
                                } else "Draft"
                                viewModel.submitInvoice(
                                    status = targetStatus,
                                    buktiDpUri = buktiDpUriStr,
                                    catatKeCashflow = catatDpKeCashflow && currentDp > 0.0,
                                    rekeningSumber = rekeningPenerimaDp.also { if (catatDpKeCashflow) com.gudangku.admin.ui.screens.cashflow.simpanRekeningTerakhir(context, it) },
                                    onSuccess = { invId ->
                                        navController.navigate(Screen.OrderDetail.createRoute(invId)) {
                                            popUpTo(Screen.Invoices.route)
                                        }
                                    }
                                )
                            }
                        },
                        modifier = Modifier
                            .weight(1.3f)
                            .height(48.dp),
                        shape = RoundedCornerShape(12.dp),
                        colors = ButtonDefaults.buttonColors(containerColor = ApexRed),
                        enabled = !isSaving
                    ) {
                        if (isSaving) {
                            CircularProgressIndicator(
                                color = Color.White,
                                modifier = Modifier.size(16.dp)
                            )
                        } else {
                            Icon(
                                Icons.Default.PictureAsPdf,
                                contentDescription = null,
                                tint = Color.White,
                                modifier = Modifier.size(16.dp)
                            )
                            Spacer(modifier = Modifier.width(6.dp))
                            Text(
                                text = "Simpan & Cetak PDF",
                                fontWeight = FontWeight.Bold,
                                fontSize = 12.sp,
                                color = Color.White,
                                maxLines = 1
                            )
                        }
                    }
                }


                Spacer(
                    modifier =
                        Modifier.height(40.dp)
                )
            }
        }


        /* =====================================================
           NEW CUSTOMER DIALOG
           ===================================================== */

        if (
            showNewCustomerDialog
        ) {

            StitchNewCustomerDialog(

                kotaList = customers.mapNotNull { it.lokasi?.trim()?.takeIf { k -> k.isNotBlank() } }
                    .groupBy { it.lowercase() }.values.sortedByDescending { it.size }.map { it.first() },

                cardBg =
                    cardBg,

                subCardBg =
                    subCardBg,

                borderCol =
                    borderCol,

                textPrimary =
                    textPrimary,

                textSecondary =
                    textSecondary,

                onDismiss = {

                    showNewCustomerDialog =
                        false
                },

                onSave = { customer ->

                    viewModel
                        .saveNewCustomer(
                            customer
                        )

                    showNewCustomerDialog =
                        false
                }
            )
        }


        /* =====================================================
           REORDER DIALOG
           ===================================================== */

        if (
            showReorderDialog &&
            selectedCustomer != null
        ) {

            ReorderHistoryDialog(

                customerName =
                    selectedCustomer!!
                        .namaCustomer,

                invoices =
                    customerInvoices,

                cardBg =
                    cardBg,

                subCardBg =
                    subCardBg,

                textPrimary =
                    textPrimary,

                textSecondary =
                    textSecondary,

                onDismiss = {

                    showReorderDialog =
                        false
                },

                onSelectInvoice = {
                        invoiceId ->

                    viewModel
                        .reorderFromInvoice(
                            invoiceId
                        )

                    showReorderDialog =
                        false
                }
            )
        }

        if (showAlamatBaru) {
            var alamatBaru by remember { mutableStateOf("") }
            AlertDialog(
                onDismissRequest = { showAlamatBaru = false },
                title = { Text("Alamat Kirim Baru", fontWeight = FontWeight.Bold, color = textPrimary) },
                text = {
                    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                        OutlinedTextField(
                            value = alamatBaru,
                            onValueChange = { alamatBaru = it },
                            label = stitchLabel("Alamat lengkap", textPrimary),
                            minLines = 2,
                            modifier = Modifier.fillMaxWidth(),
                            textStyle = stitchTextFieldStyle(textPrimary),
                            colors = stitchTextFieldColors(textPrimary)
                        )
                        Text("Disimpan ke data customer untuk pesanan berikutnya.", fontSize = 11.sp, color = textSecondary)
                    }
                },
                confirmButton = {
                    Button(
                        onClick = {
                            viewModel.addAlamatKirimBaru(alamatBaru)
                            showAlamatBaru = false
                        },
                        enabled = alamatBaru.isNotBlank(),
                        colors = ButtonDefaults.buttonColors(containerColor = ApexRed)
                    ) { Text("Simpan & Pakai", color = Color.White) }
                },
                dismissButton = { OutlinedButton(onClick = { showAlamatBaru = false }) { Text("Batal") } }
            )
        }

        /* =====================================================
           TAMBAH WARNA SABLON LANGSUNG DARI FORM
           ===================================================== */

        addColorForIndex?.let { colorIndex ->
            var namaWarna by remember { mutableStateOf("") }
            var hexWarna by remember { mutableStateOf("#000000") }
            val paletWarna = listOf("#000000", "#FFFFFF", "#B61722", "#1D4ED8", "#059669", "#F59E0B", "#D4AF37", "#7C3AED")
            AlertDialog(
                onDismissRequest = { addColorForIndex = null },
                title = { Text("Tambah Warna Sablon", fontWeight = FontWeight.Bold, color = textPrimary) },
                text = {
                    Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                        OutlinedTextField(
                            value = namaWarna,
                            onValueChange = { namaWarna = it },
                            label = stitchLabel("Nama warna (cth: Biru Navy)", textPrimary),
                            singleLine = true,
                            modifier = Modifier.fillMaxWidth(),
                            textStyle = stitchTextFieldStyle(textPrimary),
                            colors = stitchTextFieldColors(textPrimary)
                        )
                        Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                            paletWarna.forEach { hex ->
                                val dipilih = hexWarna == hex
                                Box(
                                    modifier = Modifier
                                        .size(28.dp)
                                        .clip(CircleShape)
                                        .background(parseHexColor(hex))
                                        .border(if (dipilih) 3.dp else 1.dp, if (dipilih) ApexRed else borderCol, CircleShape)
                                        .clickable { hexWarna = hex }
                                )
                            }
                        }
                        Text("Warna baru juga tersimpan di Pengaturan untuk invoice berikutnya.", fontSize = 11.sp, color = textSecondary)
                    }
                },
                confirmButton = {
                    Button(
                        onClick = {
                            val nama = namaWarna.trim()
                            val baru = StitchDesignTokens.withColor(StitchDesignTokens.getColorOptions(context), nama, hexWarna)
                            StitchDesignTokens.saveColorOptions(context, baru)
                            settingsVersion++
                            val tersimpan = baru.first { it.nama.equals(nama, ignoreCase = true) }.nama
                            draftItems.getOrNull(colorIndex)?.let { viewModel.updateItemSablon(colorIndex, it.printSablon, tersimpan, "-") }
                            addColorForIndex = null
                        },
                        enabled = namaWarna.isNotBlank(),
                        colors = ButtonDefaults.buttonColors(containerColor = ApexRed)
                    ) { Text("Simpan & Pakai", color = Color.White) }
                },
                dismissButton = { OutlinedButton(onClick = { addColorForIndex = null }) { Text("Batal") } }
            )
        }

        /* =====================================================
           PILIH BARANG DARI STOK (bottom sheet + cari)
           ===================================================== */

        if (pickerForBodyId != null) {
            val forLid = !pickerForBodyId.isNullOrEmpty()
            val closePicker = {
                pickerForBodyId = null
                productSearchQuery = ""
            }
            ModalBottomSheet(
                onDismissRequest = closePicker,
                sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true),
                containerColor = bgPage
            ) {
                Column(
                    modifier = Modifier
                        .fillMaxWidth()
                        .fillMaxHeight(0.92f)
                        .padding(horizontal = 16.dp),
                    verticalArrangement = Arrangement.spacedBy(10.dp)
                ) {
                    Text(
                        text = if (forLid) "Pilih Tutup" else "Pilih Barang",
                        fontSize = 17.sp,
                        fontWeight = FontWeight.Bold,
                        color = textPrimary
                    )
                    if (!forLid) {
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .clip(RoundedCornerShape(10.dp))
                                .background(subCardBg)
                                .padding(3.dp),
                            horizontalArrangement = Arrangement.spacedBy(4.dp)
                        ) {
                            listOf("BODY (CUP)", "TUTUP (CAP/LID)").forEachIndexed { idx, label ->
                                val isSelected = productCategoryTab == idx
                                Box(
                                    modifier = Modifier
                                        .weight(1f)
                                        .clip(RoundedCornerShape(8.dp))
                                        .background(if (isSelected) cardBg else Color.Transparent)
                                        .clickable { productCategoryTab = idx }
                                        .padding(vertical = 10.dp),
                                    contentAlignment = Alignment.Center
                                ) {
                                    Text(
                                        text = label,
                                        fontSize = 12.sp,
                                        fontWeight = if (isSelected) FontWeight.Bold else FontWeight.Medium,
                                        color = if (isSelected) ApexRed else textSecondary
                                    )
                                }
                            }
                        }
                    }
                    OutlinedTextField(
                        value = productSearchQuery,
                        onValueChange = { productSearchQuery = it },
                        placeholder = stitchPlaceholder("Cari kode, nama, bahan, ukuran, warna…", textTertiary),
                        leadingIcon = {
                            Icon(Icons.Default.Search, contentDescription = null, tint = ApexRed, modifier = Modifier.size(20.dp))
                        },
                        trailingIcon = {
                            if (productSearchQuery.isNotEmpty()) {
                                IconButton(onClick = { productSearchQuery = "" }) {
                                    Icon(Icons.Default.Close, contentDescription = "Hapus pencarian", tint = textSecondary)
                                }
                            }
                        },
                        modifier = Modifier.fillMaxWidth(),
                        singleLine = true,
                        shape = RoundedCornerShape(12.dp),
                        textStyle = stitchTextFieldStyle(textPrimary),
                        colors = stitchTextFieldColors(textPrimary, cardBg)
                    )
                    Text(
                        text = if (productSearchQuery.isBlank()) "${filteredCatalog.size} barang di stok · ketuk untuk menambahkan"
                        else "${filteredCatalog.size} barang cocok untuk \"${productSearchQuery.trim()}\"",
                        fontSize = 11.sp,
                        color = textSecondary
                    )
                    if (filteredCatalog.isEmpty()) {
                        Text(
                            text = "Tidak ketemu. Coba ketik kode, bahan, atau ukuran saja.",
                            fontSize = 12.sp,
                            color = textSecondary,
                            modifier = Modifier.fillMaxWidth().padding(vertical = 24.dp),
                            textAlign = androidx.compose.ui.text.style.TextAlign.Center
                        )
                    }
                    LazyColumn(
                        modifier = Modifier.weight(1f),
                        verticalArrangement = Arrangement.spacedBy(8.dp),
                        contentPadding = PaddingValues(bottom = 24.dp)
                    ) {
                        items(filteredCatalog, key = { it.kodeBarang }) { prod ->
                            val tersedia = prod.stockQty - (stokDipesan[prod.kodeBarang] ?: 0)
                            val (stokBg, stokFg, stokLabel) = when {
                                tersedia <= 0 -> Triple(ApexRedContainer, ApexRed, if (prod.stockQty > 0) labelStok(prod.kodeBarang, prod.stockQty) else "Stok 0")
                                tersedia <= prod.reorderPoint -> Triple(Color(0xFFFEF3C7), Color(0xFF92400E), "${labelStok(prod.kodeBarang, prod.stockQty)} · menipis")
                                else -> Triple(StitchTertiaryContainer, StitchTertiaryDark, labelStok(prod.kodeBarang, prod.stockQty))
                            }
                            Card(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .clickable {
                                        val bodyId = pickerForBodyId
                                        if (forLid && bodyId != null) viewModel.attachLid(bodyId, prod)
                                        else viewModel.addItemFromProduct(prod)
                                        closePicker()
                                    },
                                shape = RoundedCornerShape(14.dp),
                                colors = CardDefaults.cardColors(containerColor = cardBg),
                                border = BorderStroke(1.dp, borderCol)
                            ) {
                                Column(
                                    modifier = Modifier.padding(horizontal = 14.dp, vertical = 12.dp),
                                    verticalArrangement = Arrangement.spacedBy(6.dp)
                                ) {
                                    Row(
                                        modifier = Modifier.fillMaxWidth(),
                                        horizontalArrangement = Arrangement.SpaceBetween,
                                        verticalAlignment = Alignment.CenterVertically
                                    ) {
                                        InvoiceItemChip(prod.kodeBarang, subCardBg, textPrimary, mono = true)
                                        InvoiceItemChip(stokLabel, stokBg, stokFg, bold = true)
                                    }
                                    Text(prod.namaBarang, fontSize = 15.sp, fontWeight = FontWeight.Bold, color = textPrimary)
                                    if (prod.kodeBarang in barangCustomer) {
                                        Text("Pernah dipesan customer ini", fontSize = 11.sp, fontWeight = FontWeight.SemiBold, color = Color(0xFF059669))
                                    }
                                    Text(
                                        text = (listOf(prod.material, prod.warna, prod.ukuran).filter { it.isNotBlank() && it != "-" } +
                                            "${Formatters.formatRupiah(prod.hargaJual.takeIf { it > 0 } ?: prod.harga)}/pcs").joinToString(" · "),
                                        fontSize = 12.sp,
                                        color = textSecondary
                                    )
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}


/* =========================================================
   PARSE HEX COLOR
   ========================================================= */

fun parseHexColor(
    hex: String
): Color {

    return try {

        val cleanHex =
            hex.removePrefix("#")

        if (
            cleanHex.length == 6
        ) {

            Color(
                android.graphics.Color.parseColor(
                    "#$cleanHex"
                )
            )

        } else {

            Color.Gray
        }

    } catch (
        _: Exception
    ) {

        Color.Gray
    }
}


/* =========================================================
   NEW CUSTOMER DIALOG
   ========================================================= */

@Composable
fun StitchNewCustomerDialog(

    kotaList: List<String> = emptyList(),

    cardBg: Color,

    subCardBg: Color,

    borderCol: Color,

    textPrimary: Color,

    textSecondary: Color,

    onDismiss: () -> Unit,

    onSave: (CustomerEntity) -> Unit

) {

    var picName by
    remember {
        mutableStateOf("")
    }

    var phone by
    remember {
        mutableStateOf("")
    }

    var businessName by
    remember {
        mutableStateOf("")
    }

    var selectedCategory by
    remember {
        mutableStateOf("Cafe")
    }

    var cityArea by
    remember {
        mutableStateOf("")
    }

    var addressDetail by
    remember {
        mutableStateOf("")
    }

    var shippingNotes by
    remember {
        mutableStateOf("")
    }

    var formError by
    remember {
        mutableStateOf<String?>(null)
    }


    Dialog(
        onDismissRequest =
            onDismiss
    ) {

        Card(

            modifier =
                Modifier
                    .fillMaxWidth()
                    .padding(6.dp),

            shape =
                RoundedCornerShape(16.dp),

            colors =
                CardDefaults.cardColors(
                    containerColor =
                        cardBg
                )
        ) {

            Column(

                modifier =
                    Modifier
                        .padding(18.dp)
                        .verticalScroll(
                            rememberScrollState()
                        ),

                verticalArrangement =
                    Arrangement.spacedBy(10.dp)
            ) {

                Row(

                    modifier =
                        Modifier.fillMaxWidth(),

                    horizontalArrangement =
                        Arrangement.SpaceBetween,

                    verticalAlignment =
                        Alignment.CenterVertically
                ) {

                    Column {

                        Text(

                            text =
                                "Tambah Customer Baru",

                            fontSize = 15.sp,

                            fontWeight =
                                FontWeight.Bold,

                            color =
                                textPrimary
                        )

                        Text(

                            text =
                                "Master Data Mitra & Outlet Pemesan",

                            fontSize = 11.sp,

                            color =
                                textSecondary
                        )
                    }


                    Surface(

                        shape =
                            RoundedCornerShape(20.dp),

                        color =
                            StitchTertiaryContainer
                    ) {

                        Text(
                            text = "Tersimpan",
                            fontSize = 9.sp,
                            fontWeight = FontWeight.Bold,
                            color = StitchTertiary,
                            modifier = Modifier.padding(
                                horizontal = 6.dp,
                                vertical = 2.dp
                            )
                        )
                    }
                }


                HorizontalDivider(
                    color =
                        borderCol
                )


                OutlinedTextField(

                    value =
                        picName,

                    onValueChange = {
                        picName = it
                    },

                    label =
                        stitchLabel(
                            "Nama Lengkap PIC / Kontak *",
                            textPrimary
                        ),

                    placeholder =
                        stitchPlaceholder(
                            "cth: Hendra Setiawan",
                            textPrimary
                        ),

                    leadingIcon = {

                        Icon(

                            Icons.Default.Person,

                            contentDescription =
                                null,

                            tint =
                                textSecondary,

                            modifier =
                                Modifier.size(18.dp)
                        )
                    },

                    modifier =
                        Modifier.fillMaxWidth(),

                    singleLine = true,

                    shape =
                        RoundedCornerShape(10.dp),

                    textStyle =
                        stitchTextFieldStyle(
                            textPrimary
                        ),

                    colors =
                        stitchTextFieldColors(
                            textPrimary,
                            subCardBg
                        )
                )


                OutlinedTextField(

                    value =
                        phone,

                    onValueChange = {

                        phone =
                            it.filter {
                                    c ->
                                c.isDigit() ||
                                        c == '-'
                            }
                    },

                    label =
                        stitchLabel(
                            "No. WhatsApp / Telepon *",
                            textPrimary
                        ),

                    placeholder =
                        stitchPlaceholder(
                            "812-3456-7890",
                            textPrimary
                        ),

                    leadingIcon = {

                        Text(

                            text =
                                "🇮🇩 +62 ",

                            fontSize = 12.sp,

                            fontWeight =
                                FontWeight.Bold,

                            color =
                                textPrimary,

                            modifier =
                                Modifier.padding(
                                    start = 10.dp
                                )
                        )
                    },

                    modifier =
                        Modifier.fillMaxWidth(),

                    singleLine = true,

                    shape =
                        RoundedCornerShape(10.dp),

                    textStyle =
                        stitchTextFieldStyle(
                            textPrimary
                        ),

                    colors =
                        stitchTextFieldColors(
                            textPrimary,
                            subCardBg
                        )
                )


                OutlinedTextField(

                    value =
                        businessName,

                    onValueChange = {
                        businessName = it
                    },

                    label =
                        stitchLabel(
                            "Nama Bisnis / Brand *",
                            textPrimary
                        ),

                    placeholder =
                        stitchPlaceholder(
                            "cth: Empat Coffee Cilegon",
                            textPrimary
                        ),

                    leadingIcon = {

                        Icon(

                            Icons.Default.Store,

                            contentDescription =
                                null,

                            tint =
                                textSecondary,

                            modifier =
                                Modifier.size(18.dp)
                        )
                    },

                    modifier =
                        Modifier.fillMaxWidth(),

                    singleLine = true,

                    shape =
                        RoundedCornerShape(10.dp),

                    textStyle =
                        stitchTextFieldStyle(
                            textPrimary
                        ),

                    colors =
                        stitchTextFieldColors(
                            textPrimary,
                            subCardBg
                        )
                )


                Text(

                    text =
                        "Kategori Usaha:",

                    fontSize = 11.sp,

                    fontWeight =
                        FontWeight.Bold,

                    color =
                        textSecondary
                )


                Row(

                    modifier =
                        Modifier.fillMaxWidth(),

                    horizontalArrangement =
                        Arrangement.spacedBy(6.dp)
                ) {

                    listOf(
                        "Cafe",
                        "Minuman",
                        "Lainnya"
                    ).forEach { category ->

                        val isSelected =
                            selectedCategory ==
                                    category

                        Box(

                            modifier =
                                Modifier
                                    .weight(1f)
                                    .clip(
                                        RoundedCornerShape(
                                            8.dp
                                        )
                                    )
                                    .background(

                                        if (
                                            isSelected
                                        ) {
                                            ApexRed
                                        } else {
                                            subCardBg
                                        }
                                    )
                                    .clickable {

                                        selectedCategory =
                                            category
                                    }
                                    .padding(
                                        vertical = 8.dp
                                    ),

                            contentAlignment =
                                Alignment.Center
                        ) {

                            Text(

                                text =
                                    category,

                                fontSize = 11.sp,

                                fontWeight =
                                    if (
                                        isSelected
                                    ) {
                                        FontWeight.Bold
                                    } else {
                                        FontWeight.Medium
                                    },

                                color =
                                    if (
                                        isSelected
                                    ) {
                                        Color.White
                                    } else {
                                        textSecondary
                                    },

                                maxLines = 1
                            )
                        }
                    }
                }


                OutlinedTextField(

                    value =
                        cityArea,

                    onValueChange = {
                        cityArea = it
                    },

                    label =
                        stitchLabel(
                            "Kota / Wilayah Logistik *",
                            textPrimary
                        ),

                    placeholder =
                        stitchPlaceholder(
                            "cth: Cilegon, Tangerang, Bekasi",
                            textPrimary
                        ),

                    supportingText = {
                        // pilih kota yang sudah ada supaya ejaannya seragam (bukan Tangerang / Tanggerang)
                        val saran = kotaList.filter { it.contains(cityArea.trim(), ignoreCase = true) && !it.equals(cityArea.trim(), ignoreCase = true) }.take(6)
                        if (saran.isNotEmpty()) Row(
                            modifier = Modifier.horizontalScroll(rememberScrollState()),
                            horizontalArrangement = Arrangement.spacedBy(6.dp)
                        ) {
                            saran.forEach { k -> AssistChip(onClick = { cityArea = k }, label = { Text(k, fontSize = 11.sp) }) }
                        }
                    },

                    leadingIcon = {

                        Icon(

                            Icons.Default.LocationCity,

                            contentDescription =
                                null,

                            tint =
                                textSecondary,

                            modifier =
                                Modifier.size(18.dp)
                        )
                    },

                    modifier =
                        Modifier.fillMaxWidth(),

                    singleLine = true,

                    shape =
                        RoundedCornerShape(10.dp),

                    textStyle =
                        stitchTextFieldStyle(
                            textPrimary
                        ),

                    colors =
                        stitchTextFieldColors(
                            textPrimary,
                            subCardBg
                        )
                )


                OutlinedTextField(

                    value =
                        addressDetail,

                    onValueChange = {
                        addressDetail = it
                    },

                    label =
                        stitchLabel(
                            "Alamat Lengkap Pengiriman *",
                            textPrimary
                        ),

                    placeholder =
                        stitchPlaceholder(
                            "cth: Jl. Raya Cikarang Cibarusah No. 42",
                            textPrimary
                        ),

                    modifier =
                        Modifier.fillMaxWidth(),

                    maxLines = 2,

                    shape =
                        RoundedCornerShape(10.dp),

                    textStyle =
                        stitchTextFieldStyle(
                            textPrimary
                        ),

                    colors =
                        stitchTextFieldColors(
                            textPrimary,
                            subCardBg
                        )
                )


                OutlinedTextField(

                    value =
                        shippingNotes,

                    onValueChange = {
                        shippingNotes = it
                    },

                    label =
                        stitchLabel(
                            "Catatan Pengiriman (Opsional)",
                            textPrimary
                        ),

                    placeholder =
                        stitchPlaceholder(
                            "cth: Wajib kirim sebelum jam 16:00",
                            textPrimary
                        ),

                    modifier =
                        Modifier.fillMaxWidth(),

                    singleLine = true,

                    shape =
                        RoundedCornerShape(10.dp),

                    textStyle =
                        stitchTextFieldStyle(
                            textPrimary
                        ),

                    colors =
                        stitchTextFieldColors(
                            textPrimary,
                            subCardBg
                        )
                )


                if (
                    formError != null
                ) {

                    Text(

                        text =
                            formError!!,

                        color =
                            ApexRed,

                        fontSize = 11.sp,

                        fontWeight =
                            FontWeight.Bold
                    )
                }


                Spacer(
                    modifier =
                        Modifier.height(6.dp)
                )


                Row(

                    modifier =
                        Modifier.fillMaxWidth(),

                    horizontalArrangement =
                        Arrangement.spacedBy(10.dp)
                ) {

                    OutlinedButton(

                        onClick =
                            onDismiss,

                        modifier =
                            Modifier.weight(1f),

                        border =
                            BorderStroke(
                                1.dp,
                                borderCol
                            ),

                        colors =
                            ButtonDefaults
                                .outlinedButtonColors(
                                    contentColor =
                                        textPrimary
                                )
                    ) {

                        Text(
                            text =
                                "Batal",

                            color =
                                textPrimary
                        )
                    }


                    Button(

                        onClick = {

                            if (
                                picName.isBlank() ||
                                businessName.isBlank() ||
                                addressDetail.isBlank()
                            ) {

                                formError =
                                    "Mohon lengkapi Nama PIC, Nama Bisnis, dan Alamat!"

                                return@Button
                            }


                            val formattedPhone =

                                if (
                                    phone.isNotBlank()
                                ) {

                                    "+62 $phone"

                                } else {

                                    null
                                }


                            val fullAlamat =

                                if (
                                    shippingNotes.isNotBlank()
                                ) {

                                    "$addressDetail (Catatan: $shippingNotes)"

                                } else {

                                    addressDetail
                                }


                            val newCustomer =

                                CustomerEntity(

                                    id =
                                        "CUST-${System.currentTimeMillis()}",

                                    namaCustomer =
                                        picName.trim(),

                                    namaBisnis =
                                        "$businessName [$selectedCategory]",

                                    phone =
                                        formattedPhone,

                                    alamat =
                                        fullAlamat.trim(),

                                    lokasi =
                                        cityArea
                                            .trim()
                                            .ifEmpty {
                                                null
                                            }
                                )


                            onSave(
                                newCustomer
                            )
                        },

                        modifier =
                            Modifier.weight(1.2f),

                        colors =
                            ButtonDefaults
                                .buttonColors(
                                    containerColor =
                                        ApexRed
                                )
                    ) {

                        Text(

                            text =
                                "Simpan Customer",

                            fontWeight =
                                FontWeight.Bold,

                            color =
                                Color.White
                        )
                    }
                }
            }
        }
    }
}


/* =========================================================
   REORDER HISTORY DIALOG
   ========================================================= */

@Composable
fun ReorderHistoryDialog(

    customerName: String,

    invoices: List<InvoiceEntity>,

    cardBg: Color,

    subCardBg: Color,

    textPrimary: Color,

    textSecondary: Color,

    onDismiss: () -> Unit,

    onSelectInvoice: (String) -> Unit

) {

    Dialog(
        onDismissRequest =
            onDismiss
    ) {

        Card(

            modifier =
                Modifier
                    .fillMaxWidth()
                    .height(420.dp)
                    .padding(6.dp),

            shape =
                RoundedCornerShape(16.dp),

            colors =
                CardDefaults.cardColors(
                    containerColor =
                        cardBg
                )
        ) {

            Column(
                modifier =
                    Modifier.padding(16.dp)
            ) {

                Text(

                    text =
                        "Riwayat Pesanan Customer",

                    fontSize = 14.sp,

                    fontWeight =
                        FontWeight.Bold,

                    color =
                        textPrimary
                )


                Text(

                    text =
                        "Pilih invoice sebelumnya untuk duplikasi item ke pesanan baru",

                    fontSize = 11.sp,

                    color =
                        textSecondary
                )


                Spacer(
                    modifier =
                        Modifier.height(10.dp)
                )


                if (
                    invoices.isEmpty()
                ) {

                    Box(

                        modifier =
                            Modifier
                                .weight(1f)
                                .fillMaxWidth(),

                        contentAlignment =
                            Alignment.Center
                    ) {

                        Text(

                            text =
                                "Belum ada riwayat invoice untuk $customerName.",

                            fontSize = 12.sp,

                            color =
                                textSecondary
                        )
                    }

                } else {

                    LazyColumn(

                        modifier =
                            Modifier.weight(1f),

                        verticalArrangement =
                            Arrangement.spacedBy(8.dp)
                    ) {

                        items(
                            invoices
                        ) { invoice ->

                            Card(

                                modifier =
                                    Modifier
                                        .fillMaxWidth()
                                        .clickable {

                                            onSelectInvoice(
                                                invoice.id
                                            )
                                        },

                                shape =
                                    RoundedCornerShape(
                                        10.dp
                                    ),

                                colors =
                                    CardDefaults.cardColors(
                                        containerColor =
                                            subCardBg
                                    )
                            ) {

                                Row(

                                    modifier =
                                        Modifier
                                            .fillMaxWidth()
                                            .padding(10.dp),

                                    horizontalArrangement =
                                        Arrangement.SpaceBetween,

                                    verticalAlignment =
                                        Alignment.CenterVertically
                                ) {

                                    Column {

                                        Text(

                                            text =
                                                invoice
                                                    .nomorInvoice,

                                            fontFamily =
                                                FontFamily.Monospace,

                                            fontSize = 12.sp,

                                            fontWeight =
                                                FontWeight.Bold,

                                            color =
                                                ApexRed
                                        )

                                        Text(

                                            text =
                                                invoice.tanggal,

                                            fontSize = 10.sp,

                                            color =
                                                textSecondary
                                        )
                                    }


                                    Column(

                                        horizontalAlignment =
                                            Alignment.End
                                    ) {

                                        Text(

                                            text =
                                                Formatters
                                                    .formatRupiah(
                                                        invoice.totalAkhir
                                                    ),

                                            fontSize = 12.sp,

                                            fontWeight =
                                                FontWeight.Bold,

                                            color =
                                                textPrimary
                                        )


                                        Text(

                                            text =
                                                "Pilih →",

                                            fontSize = 10.sp,

                                            fontWeight =
                                                FontWeight.Bold,

                                            color =
                                                StitchTertiary
                                        )
                                    }
                                }
                            }
                        }
                    }
                }


                Spacer(
                    modifier =
                        Modifier.height(8.dp)
                )


                OutlinedButton(

                    onClick =
                        onDismiss,

                    modifier =
                        Modifier.fillMaxWidth()
                ) {

                    Text(

                        text =
                            "Tutup",

                        color =
                            textSecondary
                    )
                }
            }
        }
    }
}

/* =========================================================
   KARTU BARANG INVOICE: CHIP & KOLOM BODY/TUTUP
   ========================================================= */

@Composable
private fun InvoiceItemChip(
    text: String,
    bg: Color,
    fg: Color,
    mono: Boolean = false,
    bold: Boolean = mono
) {
    Text(
        text = text,
        fontSize = 11.sp,
        fontWeight = if (bold) FontWeight.Bold else FontWeight.Medium,
        fontFamily = if (mono) FontFamily.Monospace else null,
        color = fg,
        maxLines = 1,
        overflow = TextOverflow.Ellipsis,
        modifier = Modifier
            .clip(RoundedCornerShape(6.dp))
            .background(bg)
            .padding(horizontal = 8.dp, vertical = 3.dp)
    )
}

/** Badge margin 4 tingkat: <10% perlu ACC Owner, 10-15 tipis, 15-25 normal, >25 bagus. */
@Composable
private fun InvoiceMarginBadge(persen: Double?) {
    if (persen == null) {
        InvoiceItemChip("Modal belum diisi", Color(0xFFF3F4F6), Color(0xFF6B7280), bold = true)
        return
    }
    val (bg, fg) = when {
        persen < Formatters.MARGIN_MIN_PERSEN -> ApexRedContainer to ApexRed
        persen < 15.0 -> Color(0xFFFEF3C7) to Color(0xFF92400E)
        else -> StitchTertiaryContainer to StitchTertiaryDark
    }
    val label = String.format(java.util.Locale("id", "ID"), "%.1f%% · %s", persen, Formatters.marginTier(persen))
    InvoiceItemChip(label, bg, fg, bold = true)
}

/** Satu kolom BODY atau TUTUP: stepper qty + harga per pcs, keduanya bisa diketik langsung. */
@Composable
private fun InvoiceItemPartBox(
    label: String,
    title: String,
    subtitle: String,
    qty: Int,
    step: Int,
    harga: Double,
    onQtyChange: (Int) -> Unit,
    onHargaChange: (Double) -> Unit,
    borderCol: Color,
    textPrimary: Color,
    textSecondary: Color,
    modifier: Modifier = Modifier,
    actions: @Composable RowScope.() -> Unit = {}
) {
    var qtyText by remember(qty) { mutableStateOf(qty.toString()) }
    var hargaText by remember(harga) { mutableStateOf(harga.toLong().toString()) }
    val fieldStyle = TextStyle(fontSize = 14.sp, fontWeight = FontWeight.Bold, color = textPrimary)
    val cursor = androidx.compose.ui.graphics.SolidColor(textPrimary)
    val numberKeyboard = androidx.compose.foundation.text.KeyboardOptions(
        keyboardType = androidx.compose.ui.text.input.KeyboardType.Number
    )

    Column(
        modifier = modifier
            .border(1.dp, borderCol, RoundedCornerShape(10.dp))
            .padding(8.dp),
        verticalArrangement = Arrangement.spacedBy(6.dp)
    ) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(
                text = label,
                fontSize = 10.sp,
                fontWeight = FontWeight.Bold,
                letterSpacing = 0.6.sp,
                color = textSecondary,
                modifier = Modifier.weight(1f)
            )
            actions()
        }
        Text(title, fontSize = 12.sp, fontWeight = FontWeight.Bold, color = textPrimary, maxLines = 2, overflow = TextOverflow.Ellipsis)
        Text(subtitle, fontSize = 11.sp, color = textSecondary, maxLines = 1, overflow = TextOverflow.Ellipsis)
        Spacer(modifier = Modifier.weight(1f))
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .height(40.dp)
                .border(1.dp, borderCol, RoundedCornerShape(8.dp)),
            verticalAlignment = Alignment.CenterVertically
        ) {
            IconButton(onClick = { if (qty > step) onQtyChange(qty - step) }, modifier = Modifier.size(40.dp)) {
                Icon(Icons.Default.Remove, contentDescription = "Kurangi $label", tint = textSecondary, modifier = Modifier.size(18.dp))
            }
            androidx.compose.foundation.text.BasicTextField(
                value = qtyText,
                onValueChange = { t ->
                    val clean = t.filter { it.isDigit() }.take(9)
                    qtyText = clean
                    clean.toIntOrNull()?.let(onQtyChange)
                },
                singleLine = true,
                keyboardOptions = numberKeyboard,
                textStyle = fieldStyle.copy(textAlign = androidx.compose.ui.text.style.TextAlign.Center),
                cursorBrush = cursor,
                modifier = Modifier.weight(1f)
            )
            IconButton(onClick = { onQtyChange(qty + step) }, modifier = Modifier.size(40.dp)) {
                Icon(Icons.Default.Add, contentDescription = "Tambah $label", tint = ApexRed, modifier = Modifier.size(18.dp))
            }
        }
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .height(40.dp)
                .border(1.dp, borderCol, RoundedCornerShape(8.dp))
                .padding(horizontal = 8.dp),
            verticalAlignment = Alignment.CenterVertically
        ) {
            Text("Rp", fontSize = 12.sp, color = textSecondary)
            Spacer(modifier = Modifier.width(4.dp))
            androidx.compose.foundation.text.BasicTextField(
                value = hargaText,
                onValueChange = { t ->
                    val clean = t.filter { it.isDigit() }.take(12)
                    hargaText = clean
                    clean.toDoubleOrNull()?.let(onHargaChange)
                },
                singleLine = true,
                keyboardOptions = numberKeyboard,
                textStyle = fieldStyle,
                cursorBrush = cursor,
                modifier = Modifier.weight(1f)
            )
        }
    }
}
