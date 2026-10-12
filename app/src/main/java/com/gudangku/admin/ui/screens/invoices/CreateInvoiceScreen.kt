package com.gudangku.admin.ui.screens.invoices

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

    var buktiDpUriStr by remember { mutableStateOf<String?>(null) }
    var catatDpKeCashflow by remember { mutableStateOf(false) }
    var rekeningPenerimaDp by remember { mutableStateOf("BCA") }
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


            val searchMatch =

                productSearchQuery.isEmpty() ||

                        product.kodeBarang.contains(
                            productSearchQuery,
                            ignoreCase = true
                        ) ||

                        product.namaBarang.contains(
                            productSearchQuery,
                            ignoreCase = true
                        ) ||

                        product.merk.contains(
                            productSearchQuery,
                            ignoreCase = true
                        )


            categoryMatch &&
                    searchMatch
        }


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
                                        "${selectedCustomer!!.alamat}, ${selectedCustomer!!.lokasi ?: ""}",

                                    fontSize = 11.sp,

                                    color =
                                        textSecondary
                                )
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

                            Text(

                                text =
                                    "Pastikan barang siap kirim sebelum tanggal ini agar sesuai permintaan customer.",

                                fontSize = 10.sp,

                                color =
                                    textSecondary
                            )
                        }
                    }
                }
            }


            /* =================================================
               4. KATALOG BARANG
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
                            Modifier.padding(14.dp),

                        verticalArrangement =
                            Arrangement.spacedBy(10.dp)
                    ) {

                        Row(
                            verticalAlignment =
                                Alignment.CenterVertically
                        ) {

                            Icon(

                                Icons.Default.Inventory2,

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
                                    "PILIH BARANG DARI KATALOG",

                                fontSize = 10.sp,

                                fontWeight =
                                    FontWeight.Bold,

                                color =
                                    textTertiary
                            )
                        }


                        Row(

                            modifier =
                                Modifier
                                    .fillMaxWidth()
                                    .clip(
                                        RoundedCornerShape(
                                            10.dp
                                        )
                                    )
                                    .background(
                                        subCardBg
                                    )
                                    .padding(3.dp),

                            horizontalArrangement =
                                Arrangement.spacedBy(4.dp)
                        ) {

                            listOf(
                                "BODY (CUP)",
                                "TUTUP (CAP/LID)"
                            ).forEachIndexed {
                                    idx,
                                    label ->

                                val isSelected =
                                    productCategoryTab ==
                                            idx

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
                                                    cardBg
                                                } else {
                                                    Color.Transparent
                                                }
                                            )
                                            .clickable {
                                                productCategoryTab =
                                                    idx
                                            }
                                            .padding(
                                                vertical = 8.dp
                                            ),

                                    contentAlignment =
                                        Alignment.Center
                                ) {

                                    Text(

                                        text =
                                            label,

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
                                                ApexRed
                                            } else {
                                                textSecondary
                                            }
                                    )
                                }
                            }
                        }


                        OutlinedTextField(

                            value =
                                productSearchQuery,

                            onValueChange = {
                                productSearchQuery =
                                    it
                            },

                            placeholder =
                                stitchPlaceholder(
                                    "Filter barang...",
                                    textTertiary
                                ),

                            leadingIcon = {

                                Icon(

                                    Icons.Default.Search,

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
                                RoundedCornerShape(8.dp),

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


                        Column(

                            verticalArrangement =
                                Arrangement.spacedBy(6.dp)
                        ) {

                            filteredCatalog
                                .take(4)
                                .forEach { prod ->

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
                                                .clickable {

                                                    viewModel
                                                        .addItemFromProduct(
                                                            prod
                                                        )
                                                }
                                                .padding(10.dp),

                                        horizontalArrangement =
                                            Arrangement.SpaceBetween,

                                        verticalAlignment =
                                            Alignment.CenterVertically
                                    ) {

                                        Column(

                                            modifier =
                                                Modifier.weight(1f)
                                        ) {

                                            Text(

                                                text =
                                                    prod.namaBarang,

                                                fontSize = 12.sp,

                                                fontWeight =
                                                    FontWeight.Bold,

                                                color =
                                                    textPrimary
                                            )

                                            Text(

                                                text =
                                                    "${prod.kodeBarang} • Stok: ${Formatters.formatNumber(prod.stockQty)}",

                                                fontSize = 10.sp,

                                                color =
                                                    textSecondary
                                            )
                                        }


                                        Row(

                                            verticalAlignment =
                                                Alignment.CenterVertically
                                        ) {

                                            Text(

                                                text =
                                                    Formatters
                                                        .formatRupiah(
                                                            prod.hargaJual.takeIf { it > 0 } ?: prod.harga
                                                        ),

                                                fontSize = 11.sp,

                                                fontWeight =
                                                    FontWeight.Bold,

                                                color =
                                                    ApexRed
                                            )

                                            Spacer(
                                                modifier =
                                                    Modifier.width(6.dp)
                                            )

                                            Icon(

                                                Icons.Default.AddCircle,

                                                contentDescription =
                                                    "Tambah",

                                                tint =
                                                    ApexRed,

                                                modifier =
                                                    Modifier.size(
                                                        20.dp
                                                    )
                                            )
                                        }
                                    }
                                }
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
                                "Belum ada item dipilih. Klik barang di katalog atau gunakan 'Order Ulang'.",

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

                itemsIndexed(

                    items =
                        draftItems,

                    key = {
                            _, item ->
                        item.id
                    }

                ) { index, item ->


                    Card(

                        modifier =
                            Modifier.fillMaxWidth(),

                        shape =
                            RoundedCornerShape(12.dp),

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
                                Modifier.padding(12.dp),

                            verticalArrangement =
                                Arrangement.spacedBy(8.dp)
                        ) {


                            /* =================================
                               HEADER ITEM
                               ================================= */

                            Row(

                                modifier =
                                    Modifier.fillMaxWidth(),

                                horizontalArrangement =
                                    Arrangement.SpaceBetween,

                                verticalAlignment =
                                    Alignment.CenterVertically
                            ) {

                                Column(

                                    modifier =
                                        Modifier.weight(1f)
                                ) {

                                    Text(

                                        text =
                                            item.namaBarang,

                                        fontSize = 13.sp,

                                        fontWeight =
                                            FontWeight.Bold,

                                        color =
                                            textPrimary
                                    )

                                    Text(

                                        text =
                                            item.kodeBarang,

                                        fontFamily =
                                            FontFamily.Monospace,

                                        fontSize = 10.sp,

                                        color =
                                            ApexRed
                                    )
                                }


                                IconButton(

                                    onClick = {

                                        viewModel
                                            .removeItem(
                                                index
                                            )
                                    },

                                    modifier =
                                        Modifier.size(28.dp)
                                ) {

                                    Icon(

                                        Icons.Default.Close,

                                        contentDescription =
                                            "Hapus",

                                        tint =
                                            ApexRed,

                                        modifier =
                                            Modifier.size(18.dp)
                                    )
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
                                            text = "Belum ada warna aktif. Atur melalui Pengaturan.",
                                            fontSize = 9.sp,
                                            color = ApexRed,
                                            modifier = Modifier.weight(1f)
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

                                // 4. Pilihan Tutup
                                Row(
                                    modifier = Modifier.fillMaxWidth().padding(top = 2.dp),
                                    verticalAlignment = Alignment.CenterVertically
                                ) {
                                    Text(
                                        text = "Tutup:",
                                        fontSize = 10.sp,
                                        fontWeight = FontWeight.Bold,
                                        color = textSecondary,
                                        modifier = Modifier.width(42.dp)
                                    )
                                    val tutupOptions = listOf("-" to "Tanpa Tutup", "Natural" to "Natural", "Black" to "Hitam", "White" to "Putih")
                                    Row(
                                        modifier = Modifier.fillMaxWidth(),
                                        horizontalArrangement = Arrangement.spacedBy(4.dp)
                                    ) {
                                        tutupOptions.forEach { (valKey, valLabel) ->
                                            val isTcSelected = (item.warnaTutup.ifBlank { "-" }) == valKey
                                            Box(
                                                modifier = Modifier
                                                    .weight(1f)
                                                    .clip(RoundedCornerShape(6.dp))
                                                    .background(if (isTcSelected) StitchTertiary else subCardBg)
                                                    .clickable { viewModel.updateItemWarnaTutup(index, valKey) }
                                                    .padding(vertical = 4.dp),
                                                contentAlignment = Alignment.Center
                                            ) {
                                                Text(
                                                    text = valLabel,
                                                    fontSize = 8.sp,
                                                    fontWeight = if (isTcSelected) FontWeight.Bold else FontWeight.Medium,
                                                    color = if (isTcSelected) Color.White else textSecondary,
                                                    maxLines = 1,
                                                    overflow = TextOverflow.Ellipsis
                                                )
                                            }
                                        }
                                    }
                                }

                                val isPakeTutup = (item.warnaTutup.ifBlank { "-" }) != "-"
                                if (isPakeTutup) {
                                    Spacer(modifier = Modifier.height(6.dp))
                                    Surface(
                                        shape = RoundedCornerShape(8.dp),
                                        color = subCardBg,
                                        border = androidx.compose.foundation.BorderStroke(1.dp, borderCol),
                                        modifier = Modifier.fillMaxWidth()
                                    ) {
                                        Row(
                                            modifier = Modifier
                                                .fillMaxWidth()
                                                .padding(horizontal = 8.dp, vertical = 6.dp),
                                            verticalAlignment = Alignment.CenterVertically,
                                            horizontalArrangement = Arrangement.SpaceBetween
                                        ) {
                                            Row(
                                                verticalAlignment = Alignment.CenterVertically,
                                                modifier = Modifier.weight(1f)
                                            ) {
                                                Icon(
                                                    imageVector = Icons.Default.CheckCircle,
                                                    contentDescription = null,
                                                    tint = StitchTertiaryDark,
                                                    modifier = Modifier.size(14.dp)
                                                )
                                                Spacer(modifier = Modifier.width(6.dp))
                                                Column {
                                                    Text(
                                                        text = "Auto-potong Stok Tutup",
                                                        fontSize = 10.sp,
                                                        fontWeight = FontWeight.Bold,
                                                        color = textPrimary
                                                    )
                                                    Text(
                                                        text = "Bisa disesuaikan jika pesan beda jumlah",
                                                        fontSize = 8.sp,
                                                        color = textSecondary
                                                    )
                                                }
                                            }

                                            // Input Qty Tutup (Bebas Diedit!)
                                            Row(verticalAlignment = Alignment.CenterVertically) {
                                                val displayQty = if (item.qtyTutup > 0) item.qtyTutup else item.qty
                                                var textVal by remember(item.qtyTutup, item.qty) {
                                                    mutableStateOf(displayQty.toString())
                                                }
                                                androidx.compose.foundation.text.BasicTextField(
                                                    value = textVal,
                                                    onValueChange = { input ->
                                                        val clean = input.filter { it.isDigit() }
                                                        textVal = clean
                                                        val num = clean.toIntOrNull() ?: 0
                                                        viewModel.updateItemQtyTutup(index, num)
                                                    },
                                                    keyboardOptions = androidx.compose.foundation.text.KeyboardOptions(
                                                        keyboardType = androidx.compose.ui.text.input.KeyboardType.Number
                                                    ),
                                                    singleLine = true,
                                                    textStyle = androidx.compose.ui.text.TextStyle(
                                                        fontSize = 11.sp,
                                                        fontWeight = FontWeight.Bold,
                                                        color = StitchTertiaryDark,
                                                        textAlign = androidx.compose.ui.text.style.TextAlign.Center
                                                    ),
                                                    modifier = Modifier
                                                        .width(65.dp)
                                                        .clip(RoundedCornerShape(6.dp))
                                                        .background(cardBg)
                                                        .border(1.dp, borderCol, RoundedCornerShape(6.dp))
                                                        .padding(horizontal = 4.dp, vertical = 3.dp)
                                                )
                                                Spacer(modifier = Modifier.width(4.dp))
                                                Text("pcs", fontSize = 10.sp, fontWeight = FontWeight.SemiBold, color = textSecondary)
                                            }
                                        }
                                    }
                                }
                            }



                            /* =================================
                               PEMISAH
                               ================================= */

                            HorizontalDivider(

                                color =
                                    borderCol,

                                thickness =
                                    0.5.dp
                            )


                            /* =================================
                               QTY & UOM CONVERSION
                               ================================= */
                            val prod = products.find { it.kodeBarang == item.kodeBarang }
                            val uomRatio = prod?.uomDusToPcs ?: 1000
                            val hasUomConversion = uomRatio > 1
                            val isDusMode = hasUomConversion && item.selectedUom == "DUS"

                            Column(modifier = Modifier.fillMaxWidth()) {
                                Row(
                                    modifier = Modifier.fillMaxWidth(),
                                    horizontalArrangement = Arrangement.SpaceBetween,
                                    verticalAlignment = Alignment.CenterVertically
                                ) {
                                    Row(verticalAlignment = Alignment.CenterVertically) {
                                        // Stepper
                                        IconButton(
                                            onClick = {
                                                if (isDusMode) {
                                                    if (item.qty > uomRatio) {
                                                        viewModel.updateItemQty(index, item.qty - uomRatio)
                                                    }
                                                } else {
                                                    if (item.qty > 500) {
                                                        viewModel.updateItemQty(index, item.qty - 500)
                                                    }
                                                }
                                            },
                                            modifier = Modifier.size(28.dp)
                                        ) {
                                            Icon(
                                                Icons.Default.RemoveCircleOutline,
                                                contentDescription = "Kurang",
                                                tint = textSecondary
                                            )
                                        }

                                        Text(
                                            text = if (isDusMode) {
                                                "${item.qty / uomRatio} Dus"
                                            } else {
                                                "${Formatters.formatNumber(item.qty)} pcs"
                                            },
                                            fontSize = 12.sp,
                                            fontWeight = FontWeight.Bold,
                                            color = textPrimary,
                                            modifier = Modifier.padding(horizontal = 6.dp)
                                        )

                                        IconButton(
                                            onClick = {
                                                if (isDusMode) {
                                                    viewModel.updateItemQty(index, item.qty + uomRatio)
                                                } else {
                                                    viewModel.updateItemQty(index, item.qty + 500)
                                                }
                                            },
                                            modifier = Modifier.size(28.dp)
                                        ) {
                                            Icon(
                                                Icons.Default.AddCircleOutline,
                                                contentDescription = "Tambah",
                                                tint = ApexRed
                                            )
                                        }

                                        // UoM Toggle (hanya jika uomDusToPcs > 1)
                                        if (hasUomConversion) {
                                            Spacer(modifier = Modifier.width(6.dp))
                                            Surface(
                                                shape = RoundedCornerShape(6.dp),
                                                color = if (isDusMode) ApexRedContainer else subCardBg,
                                                modifier = Modifier.clickable {
                                                    if (isDusMode) {
                                                        viewModel.updateItemUom(index, "PCS")
                                                    } else {
                                                        viewModel.updateItemUom(index, "DUS")
                                                        if (item.qty < uomRatio) {
                                                            viewModel.updateItemQty(index, uomRatio)
                                                        }
                                                    }
                                                }
                                            ) {
                                                Text(
                                                    text = if (isDusMode) "Mode: Dus" else "Mode: Pcs",
                                                    fontSize = 10.sp,
                                                    fontWeight = FontWeight.Bold,
                                                    color = if (isDusMode) ApexRedDark else textSecondary,
                                                    modifier = Modifier.padding(horizontal = 6.dp, vertical = 2.dp)
                                                )
                                            }
                                        }
                                    }

                                    Text(
                                        text = Formatters.formatRupiah(item.subtotal),
                                        fontSize = 13.sp,
                                        fontWeight = FontWeight.Bold,
                                        color = textPrimary
                                    )
                                }

                                // Real-time preview jika dalam mode Dus
                                if (isDusMode) {
                                    Text(
                                        text = "= ${Formatters.formatNumber(item.qty)} Pcs (1 Dus = ${Formatters.formatNumber(uomRatio)} Pcs)",
                                        fontSize = 11.sp,
                                        fontWeight = FontWeight.SemiBold,
                                        color = ApexRed,
                                        modifier = Modifier.padding(start = 28.dp, top = 2.dp)
                                    )
                                }
                        }
                    }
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

                        if (!desainPath.isNullOrBlank()) {
                            val file = java.io.File(desainPath!!)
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
                                    model = file,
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
                                            listOf("BCA", "Mandiri", "BRI", "Kas Tunai").forEach { rek ->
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
                                val targetStatus = if (currentDp > 0.0) {
                                    if (catatDpKeCashflow) "DP" else "Draft"
                                } else "Draft"
                                viewModel.submitInvoice(
                                    status = targetStatus,
                                    buktiDpUri = buktiDpUriStr,
                                    catatKeCashflow = catatDpKeCashflow && currentDp > 0.0,
                                    rekeningSumber = rekeningPenerimaDp,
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