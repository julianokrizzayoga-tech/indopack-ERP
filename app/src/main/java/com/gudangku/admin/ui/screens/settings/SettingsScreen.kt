package com.gudangku.admin.ui.screens.settings

import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.filled.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import androidx.navigation.NavController
import com.gudangku.admin.GudangKuApp
import com.gudangku.admin.R
import com.gudangku.admin.ui.navigation.Screen
import com.gudangku.admin.ui.theme.*
import com.gudangku.admin.utils.Formatters
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

/**
 * =====================================================================
 * SettingsScreen — disesuaikan dengan design system "Industrial
 * Warehouse Precision" (lihat DESIGN.md):
 *
 *  - Radius kartu standar 14dp, tombol/input 8dp, chip 4–6dp
 *  - Elevation 0dp — pemisahan visual pakai border 1dp struktural,
 *    bukan shadow lembut
 *  - Judul & body memakai IBM Plex Sans; nilai data / angka / versi
 *    memakai JetBrains Mono agar tidak ambigu saat dibaca cepat
 *  - Container aktif/terpilih memakai border 1.5dp warna primer
 *    (Level 2 — Active/Focused Containers)
 *  - Target sentuh tombol tetap dijaga minimal 48dp
 *
 *  UPDATE: kartu pilihan Cetakan & Warna dipertegas — border 1.5dp
 *  + aksen strip kiri ApexRed saat aktif, redup saat nonaktif — dan
 *  seluruh tombol/switch/CTA memakai warna merah brand (ApexRed).
 * =====================================================================
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun SettingsScreen(
    navController: NavController? = null
) {
    val context = LocalContext.current

    val currentThemeMode by ThemeManager.themeMode.collectAsState()

    val repo =
        (context.applicationContext as GudangKuApp).repository

    val products by repo
        .getAllProductsFlow()
        .collectAsState(initial = emptyList())

    val invoices by repo
        .getAllInvoicesFlow()
        .collectAsState(initial = emptyList())

    val suratJalan by repo
        .getAllSuratJalanFlow()
        .collectAsState(initial = emptyList())

    val companyProfile by repo
        .getCompanyProfileFlow()
        .collectAsState(initial = null)

    val pendingCashflows by repo
        .getPendingApprovalTransactionsFlow()
        .collectAsState(initial = emptyList())

    val pendingInvoices by repo
        .getPendingApprovalInvoicesFlow()
        .collectAsState(initial = emptyList())

    val totalPendingApprovals = pendingCashflows.size + pendingInvoices.size

    val suppliers by repo
        .getAllSuppliersFlow()
        .collectAsState(initial = emptyList())

    val currentUser = remember { com.gudangku.admin.auth.FirebaseAuthManager.getCurrentUser() }

    val scope = rememberCoroutineScope()
    var refreshKey by remember { mutableIntStateOf(0) }
    var showPrintDialog by remember { mutableStateOf(false) }
    var showColorDialog by remember { mutableStateOf(false) }
    var showSupplierDialog by remember { mutableStateOf(false) }
    var showPaymentMethodDialog by remember { mutableStateOf(false) }
    var showResetDialog by remember { mutableStateOf(false) }
    var showEditKapasitasDialog by remember { mutableStateOf(false) }
    var showEditApprovalDialog by remember { mutableStateOf(false) }
    var showEditCompanyDialog by remember { mutableStateOf(false) }
    var showPurgeDummyDialog by remember { mutableStateOf(false) }
    var showLogoutDialog by remember { mutableStateOf(false) }

    var isExporting by remember { mutableStateOf(false) }
    var isImporting by remember { mutableStateOf(false) }
    var pendingRestoreUri by remember { mutableStateOf<android.net.Uri?>(null) }
    var showRestoreConfirmDialog by remember { mutableStateOf(false) }
    var daftarCloud by remember { mutableStateOf<List<com.gudangku.admin.utils.BackupCloud.Cadangan>?>(null) }
    var cloudSibuk by remember { mutableStateOf(false) }
    var lastBackupTime by remember(refreshKey) {
        mutableStateOf(com.gudangku.admin.utils.BackupHelper.getLastBackupTimestamp(context))
    }

    val restoreFileLauncher = androidx.activity.compose.rememberLauncherForActivityResult(
        contract = androidx.activity.result.contract.ActivityResultContracts.OpenDocument()
    ) { uri ->
        if (uri != null) {
            val isValid = com.gudangku.admin.utils.BackupHelper.validateBackupZip(context, uri)
            if (isValid) {
                pendingRestoreUri = uri
                showRestoreConfirmDialog = true
            } else {
                android.widget.Toast.makeText(
                    context,
                    "File ZIP tidak valid atau bukan file backup IndoPack (tidak ditemukan indopack_gudang.db)!",
                    android.widget.Toast.LENGTH_LONG
                ).show()
            }
        }
    }

    // Memaksa Compose membaca ulang SharedPreferences setelah ada perubahan.
    val printOptions = remember(refreshKey) { SettingsOptions.getPrintOptions(context) }
    val colorOptions = remember(refreshKey) { SettingsOptions.getColorOptions(context) }

    val activePrintCount = printOptions.count { it.isActive }
    val activeColorCount = colorOptions.count { it.isActive }

    val isDark = MaterialTheme.colorScheme.background.red < 0.5f

    val cardBg = if (isDark) CardDark else Color.White
    val subCardBg = if (isDark) CardDarkElevated else SurfaceContainerLow
    val borderCol = if (isDark) BorderDark else BorderLight
    val textSecondaryCol = if (isDark) TextSecondary else TextSecondaryLight

    Scaffold(
        topBar = {
            TopAppBar(
                title = {
                    Column {
                        Text(
                            text = "Pengaturan & Tampilan",
                            style = StitchType.headlineSm.copy(
                                fontSize = 16.sp,
                                color = MaterialTheme.colorScheme.onBackground
                            )
                        )
                        Text(
                            text = "Kustomisasi Tema & Sistem",
                            style = StitchType.bodySm.copy(color = textSecondaryCol)
                        )
                    }
                },
                navigationIcon = {
                    if (navController != null) {
                        IconButton(onClick = { navController.popBackStack() }) {
                            Icon(
                                imageVector = Icons.AutoMirrored.Filled.ArrowBack,
                                contentDescription = "Kembali",
                                tint = MaterialTheme.colorScheme.onBackground
                            )
                        }
                    }
                },
                colors = TopAppBarDefaults.topAppBarColors(
                    containerColor = MaterialTheme.colorScheme.background
                )
            )
        },
        containerColor = MaterialTheme.colorScheme.background
    ) { padding ->

        Column(
            modifier = Modifier
                .fillMaxSize()
                .padding(padding)
                .padding(horizontal = 16.dp)
                .verticalScroll(rememberScrollState()),
            verticalArrangement = Arrangement.spacedBy(14.dp)
        ) {

            Spacer(modifier = Modifier.height(2.dp))

            // =====================================================
            // 0. AKUN CLOUD & PENGGUNA MULTI-DEVICE
            // =====================================================
            val currentRole = com.gudangku.admin.auth.FirebaseAuthManager.getCurrentRole(context)
            Surface(
                shape = RoundedCornerShape(14.dp),
                color = cardBg,
                border = androidx.compose.foundation.BorderStroke(1.dp, borderCol),
                modifier = Modifier.fillMaxWidth()
            ) {
                Column(modifier = Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    // Header Informasi Profil Pengguna
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Surface(
                            shape = CircleShape,
                            color = ApexRed.copy(alpha = 0.1f),
                            modifier = Modifier.size(42.dp)
                        ) {
                            Box(contentAlignment = Alignment.Center) {
                                Icon(
                                    imageVector = when (currentRole) {
                                        com.gudangku.admin.auth.UserRole.SUPER_ADMIN -> Icons.Default.AdminPanelSettings
                                        com.gudangku.admin.auth.UserRole.AKUNTAN -> Icons.Default.AccountBalanceWallet
                                        com.gudangku.admin.auth.UserRole.OPERATOR -> Icons.Default.PrecisionManufacturing
                                    },
                                    contentDescription = null,
                                    tint = ApexRed,
                                    modifier = Modifier.size(22.dp)
                                )
                            }
                        }
                        Spacer(modifier = Modifier.width(12.dp))
                        Column(modifier = Modifier.weight(1f)) {
                            Text(
                                text = currentUser?.email ?: "Mode Offline / Lokal",
                                fontSize = 13.5.sp,
                                fontWeight = FontWeight.Bold,
                                color = MaterialTheme.colorScheme.onBackground,
                                maxLines = 1,
                                overflow = androidx.compose.ui.text.style.TextOverflow.Ellipsis
                            )
                            Spacer(modifier = Modifier.height(2.dp))
                            Row(verticalAlignment = Alignment.CenterVertically) {
                                Surface(
                                    shape = RoundedCornerShape(4.dp),
                                    color = ApexRedContainer.copy(alpha = 0.6f)
                                ) {
                                    Text(
                                        text = "Peran: ${currentRole.displayName}",
                                        fontSize = 10.sp,
                                        fontWeight = FontWeight.SemiBold,
                                        color = ApexRedDark,
                                        modifier = Modifier.padding(horizontal = 6.dp, vertical = 2.dp)
                                    )
                                }
                                if (currentRole != com.gudangku.admin.auth.UserRole.SUPER_ADMIN) {
                                    Spacer(modifier = Modifier.width(8.dp))
                                    Surface(
                                        shape = RoundedCornerShape(4.dp),
                                        color = Color(0xFFEFF6FF),
                                        modifier = Modifier.clickable {
                                            com.gudangku.admin.auth.FirebaseAuthManager.setCurrentRole(
                                                context,
                                                com.gudangku.admin.auth.UserRole.SUPER_ADMIN
                                            )
                                            refreshKey++
                                            android.widget.Toast.makeText(
                                                context,
                                                "Peran akun dialihkan ke Super Admin!",
                                                android.widget.Toast.LENGTH_SHORT
                                            ).show()
                                        }
                                    ) {
                                        Text(
                                            text = "Ubah ke Super Admin",
                                            fontSize = 10.sp,
                                            fontWeight = FontWeight.Bold,
                                            color = Color(0xFF1D4ED8),
                                            modifier = Modifier.padding(horizontal = 6.dp, vertical = 2.dp)
                                        )
                                    }
                                }
                            }
                        }
                    }

                    // Tombol Keluar Akun Berjarak Lega & Aman
                    OutlinedButton(
                        onClick = { showLogoutDialog = true },
                        shape = RoundedCornerShape(8.dp),
                        contentPadding = PaddingValues(horizontal = 14.dp, vertical = 6.dp),
                        colors = ButtonDefaults.outlinedButtonColors(
                            contentColor = ApexRed,
                            containerColor = ApexRed.copy(alpha = 0.04f)
                        ),
                        border = androidx.compose.foundation.BorderStroke(1.dp, ApexRed.copy(alpha = 0.35f)),
                        modifier = Modifier
                            .fillMaxWidth()
                            .height(38.dp)
                    ) {
                        Icon(Icons.Default.Logout, contentDescription = "Logout", modifier = Modifier.size(15.dp))
                        Spacer(modifier = Modifier.width(8.dp))
                        Text("Keluar dari Akun", fontSize = 12.sp, fontWeight = FontWeight.SemiBold)
                    }

                    Surface(
                        shape = RoundedCornerShape(8.dp),
                        color = Color(0xFFF0FDF4),
                        border = androidx.compose.foundation.BorderStroke(1.dp, Color(0xFF86EFAC)),
                        modifier = Modifier.fillMaxWidth()
                    ) {
                        Row(
                            modifier = Modifier.padding(horizontal = 10.dp, vertical = 6.dp),
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Icon(
                                imageVector = Icons.Default.CloudSync,
                                contentDescription = null,
                                tint = Color(0xFF16A34A),
                                modifier = Modifier.size(16.dp)
                            )
                            Spacer(modifier = Modifier.width(6.dp))
                            Text(
                                text = "Cloud Multi-Device Aktif • indopack-lestari",
                                fontSize = 11.sp,
                                color = Color(0xFF166534),
                                fontWeight = FontWeight.Medium
                            )
                        }
                    }

                    var isManualSyncing by remember { mutableStateOf(false) }
                    Button(
                        onClick = {
                            isManualSyncing = true
                            scope.launch {
                                val appDb = (context.applicationContext as GudangKuApp).database
                                val res = com.gudangku.admin.sync.FirestoreSyncManager.pullAllDataFromCloud(appDb)
                                isManualSyncing = false
                                if (res.isSuccess) {
                                    val sum = res.getOrNull()
                                    android.widget.Toast.makeText(
                                        context,
                                        "Sinkronisasi berhasil! ${sum?.totalDocuments ?: 0} data dimuat dari Cloud.",
                                        android.widget.Toast.LENGTH_SHORT
                                    ).show()
                                } else {
                                    android.widget.Toast.makeText(
                                        context,
                                        "Gagal sinkronisasi: ${res.exceptionOrNull()?.localizedMessage ?: "Periksa koneksi internet"}",
                                        android.widget.Toast.LENGTH_SHORT
                                    ).show()
                                }
                            }
                        },
                        enabled = !isManualSyncing,
                        shape = RoundedCornerShape(8.dp),
                        colors = ButtonDefaults.buttonColors(containerColor = StitchTertiary),
                        modifier = Modifier
                            .fillMaxWidth()
                            .height(38.dp)
                    ) {
                        if (isManualSyncing) {
                            CircularProgressIndicator(color = Color.White, modifier = Modifier.size(16.dp), strokeWidth = 2.dp)
                            Spacer(modifier = Modifier.width(8.dp))
                            Text("Menyinkronkan data...", fontSize = 12.sp, color = Color.White)
                        } else {
                            Icon(Icons.Default.Sync, contentDescription = null, tint = Color.White, modifier = Modifier.size(16.dp))
                            Spacer(modifier = Modifier.width(8.dp))
                            Text("Tarik / Sinkronkan Semua Data Cloud", fontSize = 12.sp, fontWeight = FontWeight.Bold, color = Color.White)
                        }
                    }

                    Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            horizontalArrangement = Arrangement.SpaceBetween,
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Text(
                                text = "HAK AKSES / PERAN SISTEM",
                                fontSize = 10.sp,
                                fontWeight = FontWeight.Bold,
                                color = textSecondaryCol,
                                letterSpacing = 0.5.sp
                            )
                            Surface(shape = RoundedCornerShape(4.dp), color = ApexRedContainer) {
                                Text(
                                    text = "SUPER ADMIN",
                                    fontSize = 9.sp,
                                    fontWeight = FontWeight.Bold,
                                    color = ApexRedDark,
                                    modifier = Modifier.padding(horizontal = 6.dp, vertical = 2.dp)
                                )
                            }
                        }

                        Surface(
                            shape = RoundedCornerShape(8.dp),
                            color = subCardBg,
                            border = androidx.compose.foundation.BorderStroke(1.dp, borderCol),
                            modifier = Modifier.fillMaxWidth()
                        ) {
                            Row(
                                modifier = Modifier.padding(horizontal = 12.dp, vertical = 10.dp),
                                verticalAlignment = Alignment.CenterVertically
                            ) {
                                Icon(Icons.Default.AdminPanelSettings, contentDescription = null, tint = ApexRed, modifier = Modifier.size(20.dp))
                                Spacer(modifier = Modifier.width(10.dp))
                                Column {
                                    Text("Akses Super Admin Aktif", fontWeight = FontWeight.Bold, fontSize = 12.sp, color = MaterialTheme.colorScheme.onBackground)
                                    Text("Memiliki izin penuh melihat dan mengelola seluruh modul gudang & kas", fontSize = 10.sp, color = textSecondaryCol)
                                }
                            }
                        }
                    }
                }
            }

            // =====================================================
            // 1. SPESIFIKASI PRODUK
            // =====================================================

            SettingsSectionTitle(
                title = "INVOICE & SPESIFIKASI PRODUK",
                subtitle = "Atur template invoice dan pilihan pada formulir invoice",
                textSecondaryCol = textSecondaryCol
            )

            if (navController != null) {
                SettingsNavigationCard(
                    icon = Icons.Default.Description,
                    title = "Pengaturan Invoice",
                    subtitle = "Data perusahaan, detail bank & catatan default",
                    trailingText = "Template",
                    cardBg = cardBg,
                    borderCol = borderCol,
                    onClick = { navController.navigate(Screen.InvoiceSettings.route) }
                )
            }

            SettingsNavigationCard(
                icon = Icons.Default.Print,
                title = "Pengaturan Cetakan",
                subtitle = "Kelola pilihan cetakan pada invoice",
                trailingText = "$activePrintCount Pilihan Aktif",
                cardBg = cardBg,
                borderCol = borderCol,
                onClick = { showPrintDialog = true }
            )

            SettingsNavigationCard(
                icon = Icons.Default.Palette,
                title = "Pengaturan Warna",
                subtitle = "Kelola pilihan warna sablon",
                trailingText = "$activeColorCount Warna Aktif",
                cardBg = cardBg,
                borderCol = borderCol,
                onClick = { showColorDialog = true }
            )

            SettingsNavigationCard(
                icon = Icons.Default.LocalShipping,
                title = "Pengaturan Supplier",
                subtitle = "Kelola daftar rekanan supplier untuk restock otomatis",
                trailingText = "${suppliers.size} Supplier",
                cardBg = cardBg,
                borderCol = borderCol,
                onClick = { showSupplierDialog = true }
            )

            SettingsNavigationCard(
                icon = Icons.Default.AccountBalanceWallet,
                title = "Metode Pembayaran",
                subtitle = "Atur rekening & metode kas masuk dan keluar",
                trailingText = "Atur",
                cardBg = cardBg,
                borderCol = borderCol,
                onClick = { showPaymentMethodDialog = true }
            )

            // =====================================================
            // 2. TEMA
            // =====================================================

            StitchCard(cardBg = cardBg, borderCol = borderCol) {
                Column(
                    modifier = Modifier.padding(14.dp),
                    verticalArrangement = Arrangement.spacedBy(12.dp)
                ) {

                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Box(
                            modifier = Modifier
                                .size(32.dp)
                                .clip(RoundedCornerShape(StitchRadius.chipLg))
                                .background(ApexRedContainer),
                            contentAlignment = Alignment.Center
                        ) {
                            Icon(
                                imageVector = Icons.Default.Palette,
                                contentDescription = null,
                                tint = ApexRedDark,
                                modifier = Modifier.size(18.dp)
                            )
                        }

                        Spacer(modifier = Modifier.width(10.dp))

                        Column {
                            Text(
                                text = "TEMA & TAMPILAN APLIKASI",
                                style = StitchType.labelSm.copy(
                                    fontSize = 11.sp,
                                    fontWeight = FontWeight.Bold,
                                    color = ApexRed,
                                    letterSpacing = 0.5.sp
                                )
                            )
                            Text(
                                text = "Pilih mode visual yang nyaman untuk operasional",
                                style = StitchType.bodySm.copy(color = textSecondaryCol)
                            )
                        }
                    }

                    AppThemeMode.values().forEach { mode ->
                        val isSelected = currentThemeMode == mode

                        Surface(
                            shape = RoundedCornerShape(12.dp),
                            color = if (isSelected) {
                                if (isDark) CardDarkElevated
                                else ApexRedContainer.copy(alpha = 0.4f)
                            } else {
                                subCardBg
                            },
                            border = if (isSelected) {
                                androidx.compose.foundation.BorderStroke(1.5.dp, ApexRed)
                            } else {
                                androidx.compose.foundation.BorderStroke(1.dp, borderCol)
                            },
                            modifier = Modifier
                                .fillMaxWidth()
                                .clickable { ThemeManager.setThemeMode(context, mode) }
                        ) {
                            Row(
                                modifier = Modifier
                                    .padding(12.dp)
                                    .heightIn(min = 48.dp),
                                verticalAlignment = Alignment.CenterVertically
                            ) {
                                Box(
                                    modifier = Modifier
                                        .size(36.dp)
                                        .clip(CircleShape)
                                        .background(if (isSelected) ApexRed else subCardBg),
                                    contentAlignment = Alignment.Center
                                ) {
                                    Icon(
                                        imageVector = when (mode) {
                                            AppThemeMode.LIGHT -> Icons.Default.LightMode
                                            AppThemeMode.DARK -> Icons.Default.DarkMode
                                            AppThemeMode.SYSTEM -> Icons.Default.SettingsBrightness
                                        },
                                        contentDescription = null,
                                        tint = if (isSelected) Color.White else textSecondaryCol,
                                        modifier = Modifier.size(18.dp)
                                    )
                                }

                                Spacer(modifier = Modifier.width(12.dp))

                                Column(modifier = Modifier.weight(1f)) {
                                    Text(
                                        text = mode.title,
                                        style = StitchType.bodyMd.copy(
                                            fontSize = 13.sp,
                                            fontWeight = FontWeight.Bold,
                                            color = MaterialTheme.colorScheme.onBackground
                                        )
                                    )
                                    Text(
                                        text = mode.description,
                                        style = StitchType.bodySm.copy(color = textSecondaryCol)
                                    )
                                }

                                RadioButton(
                                    selected = isSelected,
                                    onClick = { ThemeManager.setThemeMode(context, mode) },
                                    colors = RadioButtonDefaults.colors(selectedColor = ApexRed)
                                )
                            }
                        }
                    }
                }
            }

            // =====================================================
            // 3. PROFIL PERUSAHAAN
            // =====================================================

            StitchCard(cardBg = cardBg, borderCol = borderCol) {
                Column(
                    modifier = Modifier.padding(14.dp),
                    verticalArrangement = Arrangement.spacedBy(6.dp)
                ) {
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.SpaceBetween,
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Text(
                            text = "PROFIL PERUSAHAAN",
                            style = StitchType.labelSm.copy(
                                fontSize = 10.sp,
                                fontWeight = FontWeight.Bold,
                                color = ApexRed,
                                letterSpacing = 0.5.sp
                            )
                        )
                        FilledTonalButton(
                            onClick = { showEditCompanyDialog = true },
                            shape = RoundedCornerShape(8.dp),
                            contentPadding = PaddingValues(horizontal = 10.dp, vertical = 0.dp),
                            modifier = Modifier.height(30.dp)
                        ) {
                            Icon(Icons.Default.Edit, contentDescription = "Edit Profil", modifier = Modifier.size(13.dp))
                            Spacer(modifier = Modifier.width(4.dp))
                            Text("Edit Profil", fontSize = 11.sp, fontWeight = FontWeight.SemiBold)
                        }
                    }

                    Text(
                        text = companyProfile?.namaPerusahaan?.takeIf { it.isNotBlank() } ?: "PT INDOPACK LESTARI",
                        style = StitchType.bodyMd.copy(
                            fontSize = 15.sp,
                            fontWeight = FontWeight.Bold,
                            color = MaterialTheme.colorScheme.onBackground
                        )
                    )

                    Text(
                        text = companyProfile?.alamat?.takeIf { it.isNotBlank() }
                            ?: "Jln Edelweis Blok KA No. 27 Bumi Indah Tahap 5, Sukamantri, Pasarkemis, Kab. Tangerang 15560",
                        style = StitchType.bodySm.copy(fontSize = 11.sp, color = textSecondaryCol)
                    )

                    if (!companyProfile?.telepon.isNullOrBlank() || !companyProfile?.email.isNullOrBlank()) {
                        Text(
                            text = listOfNotNull(
                                companyProfile?.telepon?.takeIf { it.isNotBlank() }?.let { "Telp: $it" },
                                companyProfile?.email?.takeIf { it.isNotBlank() }
                            ).joinToString(" • "),
                            style = StitchType.bodySm.copy(fontSize = 10.5.sp, color = textSecondaryCol)
                        )
                    }

                    Text(
                        text = companyProfile?.tagline?.takeIf { it.isNotBlank() }
                            ?: "Distributor Kemasan Minuman, Cup Plastik PP/PET & Sablon Custom",
                        style = StitchType.bodySm.copy(
                            fontSize = 10.sp,
                            color = StitchTertiary,
                            fontWeight = FontWeight.SemiBold
                        )
                    )

                    HorizontalDivider(modifier = Modifier.padding(vertical = 4.dp), color = borderCol)

                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .clip(RoundedCornerShape(8.dp))
                            .clickable { showEditKapasitasDialog = true }
                            .padding(vertical = 4.dp),
                        horizontalArrangement = Arrangement.SpaceBetween,
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Column(modifier = Modifier.weight(1f)) {
                            Text(
                                text = "Kapasitas Produksi Harian",
                                style = StitchType.bodyMd.copy(
                                    fontSize = 13.sp,
                                    fontWeight = FontWeight.SemiBold,
                                    color = MaterialTheme.colorScheme.onBackground
                                )
                            )
                            Text(
                                text = "Batas antrean order sablon/hari untuk peringatan kapasitas penuh",
                                style = StitchType.bodySm.copy(fontSize = 11.sp, color = textSecondaryCol)
                            )
                        }
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Surface(
                                shape = RoundedCornerShape(6.dp),
                                color = ApexRedContainer
                            ) {
                                val cap = companyProfile?.kapasitasProduksiPerHari?.let { if (it > 100) 5 else it } ?: 5
                                Text(
                                    text = "$cap Slot / Hari",
                                    modifier = Modifier.padding(horizontal = 8.dp, vertical = 4.dp),
                                    style = StitchType.labelSm.copy(
                                        fontSize = 11.sp,
                                        fontWeight = FontWeight.Bold,
                                        color = ApexRedDark
                                    )
                                )
                            }
                            Spacer(modifier = Modifier.width(6.dp))
                            Icon(
                                Icons.Default.Edit,
                                contentDescription = "Edit Kapasitas",
                                tint = textSecondaryCol,
                                modifier = Modifier.size(16.dp)
                            )
                        }
                    }
                }
            }

            // =====================================================
            // 4.5 KEBIJAKAN & WORKFLOW PERSETUJUAN (APPROVAL)
            // =====================================================

            SettingsSectionTitle(
                title = "KEBIJAKAN PERSETUJUAN (APPROVAL)",
                subtitle = "Kontrol verifikasi untuk diskon invoice",
                textSecondaryCol = textSecondaryCol
            )

            if (navController != null) {
                SettingsNavigationCard(
                    icon = Icons.Default.VerifiedUser,
                    title = "Persetujuan Tertunda",
                    subtitle = "Daftar invoice yang membutuhkan persetujuan",
                    trailingText = if (totalPendingApprovals > 0) "$totalPendingApprovals Menunggu" else "Bersih",
                    cardBg = cardBg,
                    borderCol = if (totalPendingApprovals > 0) AccentAmber else borderCol,
                    onClick = { navController.navigate(Screen.PendingApprovals.route) }
                )
            }

            StitchCard(cardBg = cardBg, borderCol = borderCol) {
                Column(
                    modifier = Modifier.padding(14.dp),
                    verticalArrangement = Arrangement.spacedBy(8.dp)
                ) {
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .clip(RoundedCornerShape(8.dp))
                            .clickable { showEditApprovalDialog = true }
                            .padding(vertical = 4.dp),
                        horizontalArrangement = Arrangement.SpaceBetween,
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Column(modifier = Modifier.weight(1f)) {
                            Text(
                                text = "Batas Diskon Invoice Wajib Approval",
                                style = StitchType.bodyMd.copy(
                                    fontSize = 13.sp,
                                    fontWeight = FontWeight.SemiBold,
                                    color = MaterialTheme.colorScheme.onBackground
                                )
                            )
                            Text(
                                text = "Diskon >= persentase ini wajib diverifikasi",
                                style = StitchType.bodySm.copy(fontSize = 11.sp, color = textSecondaryCol)
                            )
                        }
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Surface(
                                shape = RoundedCornerShape(6.dp),
                                color = ApexRedContainer
                            ) {
                                val diskon = companyProfile?.thresholdApprovalDiskonPersen ?: 15.0
                                Text(
                                    text = "${diskon.toInt()}%",
                                    modifier = Modifier.padding(horizontal = 8.dp, vertical = 4.dp),
                                    style = StitchType.labelSm.copy(
                                        fontSize = 11.sp,
                                        fontWeight = FontWeight.Bold,
                                        color = ApexRedDark
                                    )
                                )
                            }
                            Spacer(modifier = Modifier.width(6.dp))
                            Icon(
                                Icons.Default.Edit,
                                contentDescription = "Edit Batas Approval Diskon",
                                tint = textSecondaryCol,
                                modifier = Modifier.size(16.dp)
                            )
                        }
                    }
                }
            }

            // =====================================================
            // 5. PENYIMPANAN LOKAL
            // =====================================================

            StitchCard(cardBg = cardBg, borderCol = borderCol) {
                Column(
                    modifier = Modifier.padding(14.dp),
                    verticalArrangement = Arrangement.spacedBy(8.dp)
                ) {
                    Text(
                        text = "STATUS DATA OPERASIONAL",
                        style = StitchType.labelSm.copy(
                            fontSize = 10.sp,
                            fontWeight = FontWeight.Bold,
                            color = ApexRed,
                            letterSpacing = 0.5.sp
                        )
                    )
                    Text(
                        text = "Ringkasan data transaksi dan operasional pada perangkat ini",
                        style = StitchType.bodySm.copy(fontSize = 11.sp, color = textSecondaryCol)
                    )

                    HorizontalDivider(color = borderCol)

                    SettingsStatRow(
                        label = "Produk Terdaftar",
                        value = "${products.size} Varian",
                        textColor = MaterialTheme.colorScheme.onBackground,
                        secondaryColor = textSecondaryCol
                    )
                    SettingsStatRow(
                        label = "Invoice Tersimpan",
                        value = "${invoices.size} Dokumen",
                        textColor = ApexRed,
                        secondaryColor = textSecondaryCol
                    )
                    SettingsStatRow(
                        label = "Surat Jalan Terbit",
                        value = "${suratJalan.size} Dokumen",
                        textColor = StitchTertiary,
                        secondaryColor = textSecondaryCol
                    )
                    SettingsStatRow(
                        label = "Pilihan Cetakan Aktif",
                        value = "$activePrintCount dari ${printOptions.size}",
                        textColor = ApexRed,
                        secondaryColor = textSecondaryCol
                    )
                    SettingsStatRow(
                        label = "Warna Sablon Aktif",
                        value = "$activeColorCount dari ${colorOptions.size}",
                        textColor = StitchTertiary,
                        secondaryColor = textSecondaryCol
                    )
                    SettingsStatRow(
                        label = "Status Data",
                        value = "Tersimpan Aman",
                        textColor = MaterialTheme.colorScheme.onBackground,
                        secondaryColor = textSecondaryCol
                    )
                }
            }

            // =====================================================
            // 5.5 CADANGAN & PEMULIHAN (BACKUP & RESTORE ZIP)
            // =====================================================
            StitchCard(cardBg = cardBg, borderCol = borderCol) {
                Column(
                    modifier = Modifier.padding(14.dp),
                    verticalArrangement = Arrangement.spacedBy(10.dp)
                ) {
                    Text(
                        text = "CADANGAN & PEMULIHAN DATA",
                        style = StitchType.labelSm.copy(
                            fontSize = 10.sp,
                            fontWeight = FontWeight.Bold,
                            color = ApexRed,
                            letterSpacing = 0.5.sp
                        )
                    )

                    Text(
                        text = "Ekspor seluruh data operasional (produk, invoice, surat jalan, cashflow, logistik) beserta foto bukti transfer internal ke dalam satu file ZIP, atau pulihkan data dari file cadangan sebelumnya.",
                        style = StitchType.bodySm.copy(fontSize = 11.sp, color = textSecondaryCol)
                    )

                    // Info Backup Terakhir
                    Surface(
                        shape = RoundedCornerShape(8.dp),
                        color = subCardBg,
                        border = androidx.compose.foundation.BorderStroke(1.dp, borderCol),
                        modifier = Modifier.fillMaxWidth()
                    ) {
                        Row(
                            modifier = Modifier.padding(horizontal = 10.dp, vertical = 8.dp),
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Icon(
                                imageVector = Icons.Default.Schedule,
                                contentDescription = null,
                                tint = textSecondaryCol,
                                modifier = Modifier.size(16.dp)
                            )
                            Spacer(modifier = Modifier.width(8.dp))
                            Text(
                                text = if (lastBackupTime != null) "Terakhir di-backup: $lastBackupTime" else "Terakhir di-backup: Belum pernah",
                                fontSize = 11.sp,
                                fontWeight = FontWeight.Medium,
                                color = MaterialTheme.colorScheme.onBackground
                            )
                        }
                    }

                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.spacedBy(8.dp)
                    ) {
                        Button(
                            onClick = {
                                if (isExporting) return@Button
                                isExporting = true
                                scope.launch(kotlinx.coroutines.Dispatchers.IO) {
                                    try {
                                        val zipFile = com.gudangku.admin.utils.BackupHelper.createBackupZip(context)
                                        kotlinx.coroutines.withContext(kotlinx.coroutines.Dispatchers.Main) {
                                            isExporting = false
                                            lastBackupTime = com.gudangku.admin.utils.BackupHelper.getLastBackupTimestamp(context)
                                            val uri = androidx.core.content.FileProvider.getUriForFile(
                                                context,
                                                "${context.packageName}.provider",
                                                zipFile
                                            )
                                            val intent = android.content.Intent(android.content.Intent.ACTION_SEND).apply {
                                                type = "application/zip"
                                                putExtra(android.content.Intent.EXTRA_STREAM, uri)
                                                putExtra(android.content.Intent.EXTRA_SUBJECT, zipFile.name)
                                                flags = android.content.Intent.FLAG_GRANT_READ_URI_PERMISSION
                                            }
                                            context.startActivity(android.content.Intent.createChooser(intent, "Simpan / Bagikan Backup Database"))
                                        }
                                    } catch (e: Exception) {
                                        kotlinx.coroutines.withContext(kotlinx.coroutines.Dispatchers.Main) {
                                            isExporting = false
                                            android.widget.Toast.makeText(context, "Gagal backup: ${e.message}", android.widget.Toast.LENGTH_SHORT).show()
                                        }
                                    }
                                }
                            },
                            enabled = !isExporting && !isImporting,
                            modifier = Modifier.weight(1f),
                            shape = RoundedCornerShape(StitchRadius.button),
                            colors = ButtonDefaults.buttonColors(containerColor = ApexRed)
                        ) {
                            if (isExporting) {
                                CircularProgressIndicator(
                                    modifier = Modifier.size(16.dp),
                                    color = Color.White,
                                    strokeWidth = 2.dp
                                )
                                Spacer(modifier = Modifier.width(6.dp))
                                Text("Mengekspor...", fontSize = 11.sp, fontWeight = FontWeight.Bold)
                            } else {
                                Icon(Icons.Default.CloudDownload, contentDescription = null, modifier = Modifier.size(16.dp))
                                Spacer(modifier = Modifier.width(6.dp))
                                Text("Export Backup", fontSize = 11.sp, fontWeight = FontWeight.Bold)
                            }
                        }

                        OutlinedButton(
                            onClick = {
                                if (!isImporting) {
                                    restoreFileLauncher.launch(arrayOf("application/zip", "application/octet-stream", "*/*"))
                                }
                            },
                            enabled = !isExporting && !isImporting,
                            modifier = Modifier.weight(1f),
                            shape = RoundedCornerShape(StitchRadius.button),
                            border = androidx.compose.foundation.BorderStroke(1.dp, borderCol),
                            colors = ButtonDefaults.outlinedButtonColors(contentColor = MaterialTheme.colorScheme.onBackground)
                        ) {
                            if (isImporting) {
                                CircularProgressIndicator(
                                    modifier = Modifier.size(16.dp),
                                    color = ApexRed,
                                    strokeWidth = 2.dp
                                )
                                Spacer(modifier = Modifier.width(6.dp))
                                Text("Memulihkan...", fontSize = 11.sp, fontWeight = FontWeight.Bold)
                            } else {
                                Icon(Icons.Default.Restore, contentDescription = null, modifier = Modifier.size(16.dp))
                                Spacer(modifier = Modifier.width(6.dp))
                                Text("Import Backup", fontSize = 11.sp, fontWeight = FontWeight.Bold)
                            }
                        }
                    }

                    // Backup cloud (Cloudinary, terenkripsi): aman walau HP hilang. Otomatis harian dari HP Owner.
                    Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        OutlinedButton(
                            onClick = {
                                cloudSibuk = true
                                scope.launch {
                                    val pesan = runCatching { "Backup ke cloud berhasil: ${com.gudangku.admin.utils.BackupCloud.unggah(context)}" }
                                        .getOrElse { it.message ?: "Gagal backup ke cloud" }
                                    cloudSibuk = false
                                    android.widget.Toast.makeText(context, pesan, android.widget.Toast.LENGTH_LONG).show()
                                }
                            },
                            enabled = !cloudSibuk && !isImporting,
                            modifier = Modifier.weight(1f),
                            shape = RoundedCornerShape(StitchRadius.button)
                        ) { Text(if (cloudSibuk) "Memproses..." else "Backup ke Cloud", fontSize = 11.sp, fontWeight = FontWeight.Bold) }
                        OutlinedButton(
                            onClick = {
                                cloudSibuk = true
                                scope.launch {
                                    runCatching { com.gudangku.admin.utils.BackupCloud.daftar() }
                                        .onSuccess { daftarCloud = it }
                                        .onFailure { android.widget.Toast.makeText(context, "Gagal membuka daftar backup: ${it.message}", android.widget.Toast.LENGTH_LONG).show() }
                                    cloudSibuk = false
                                }
                            },
                            enabled = !cloudSibuk && !isImporting,
                            modifier = Modifier.weight(1f),
                            shape = RoundedCornerShape(StitchRadius.button)
                        ) { Text("Pulihkan dari Cloud", fontSize = 11.sp, fontWeight = FontWeight.Bold) }
                    }
                    Text(
                        "Backup otomatis setiap hari dari HP Owner ke cloud, terenkripsi. Data tetap aman walau HP hilang.",
                        fontSize = 11.sp,
                        color = MaterialTheme.colorScheme.onBackground.copy(alpha = 0.6f)
                    )
                }
            }

            // =====================================================
            // 6. RESET CONFIGURATION
            // =====================================================

            OutlinedButton(
                onClick = { showResetDialog = true },
                modifier = Modifier
                    .fillMaxWidth()
                    .heightIn(min = 48.dp),
                shape = RoundedCornerShape(StitchRadius.button),
                border = androidx.compose.foundation.BorderStroke(1.dp, borderCol),
                colors = ButtonDefaults.outlinedButtonColors(
                    contentColor = MaterialTheme.colorScheme.onBackground
                )
            ) {
                Icon(
                    Icons.Default.RestartAlt,
                    contentDescription = null,
                    modifier = Modifier.size(17.dp)
                )
                Spacer(modifier = Modifier.width(6.dp))
                Text(
                    text = "Reset Pilihan Cetakan & Warna",
                    style = StitchType.labelMd.copy(fontSize = 12.sp, fontWeight = FontWeight.Bold)
                )
            }

            Spacer(modifier = Modifier.height(8.dp))

            OutlinedButton(
                onClick = { showPurgeDummyDialog = true },
                modifier = Modifier
                    .fillMaxWidth()
                    .heightIn(min = 48.dp),
                shape = RoundedCornerShape(StitchRadius.button),
                border = androidx.compose.foundation.BorderStroke(1.5.dp, ApexRed),
                colors = ButtonDefaults.outlinedButtonColors(
                    containerColor = ApexRed.copy(alpha = 0.05f),
                    contentColor = ApexRed
                )
            ) {
                Icon(
                    Icons.Default.DeleteForever,
                    contentDescription = null,
                    modifier = Modifier.size(19.dp),
                    tint = ApexRed
                )
                Spacer(modifier = Modifier.width(8.dp))
                Text(
                    text = "Reset Total Database (Masuk Mode Produksi)",
                    style = StitchType.labelMd.copy(fontSize = 12.sp, fontWeight = FontWeight.Bold, color = ApexRed)
                )
            }

            // =====================================================
            // 7. APP INFO & LEGAL (MATCH SCREENSHOT LAYOUT)
            // =====================================================

            // Card 1: Logo bulat, Nama App, dan Versi
            Surface(
                shape = RoundedCornerShape(20.dp),
                color = cardBg,
                border = androidx.compose.foundation.BorderStroke(1.dp, borderCol),
                modifier = Modifier.fillMaxWidth()
            ) {
                Column(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(vertical = 28.dp, horizontal = 20.dp),
                    horizontalAlignment = Alignment.CenterHorizontally
                ) {
                    // Logo Bundar Sesuai Dashboard
                    Surface(
                        shape = CircleShape,
                        color = if (isDark) CardDarkElevated else Color.White,
                        shadowElevation = 3.dp,
                        border = androidx.compose.foundation.BorderStroke(1.5.dp, ApexRed.copy(alpha = 0.25f)),
                        modifier = Modifier
                            .size(72.dp)
                            .clip(CircleShape)
                    ) {
                        Image(
                            painter = painterResource(id = R.drawable.logo_ipl_icon),
                            contentDescription = "Logo IndoPack Lestari",
                            modifier = Modifier
                                .fillMaxSize()
                                .padding(3.dp)
                                .clip(CircleShape)
                        )
                    }

                    Spacer(modifier = Modifier.height(16.dp))

                    Text(
                        text = "IndoPackTrack",
                        style = StitchType.headlineSm.copy(
                            fontSize = 18.sp,
                            fontWeight = FontWeight.Bold,
                            color = MaterialTheme.colorScheme.onBackground
                        )
                    )

                    Spacer(modifier = Modifier.height(4.dp))

                    Text(
                        text = "Version 1.0.2",
                        style = StitchType.bodySm.copy(
                            fontSize = 13.sp,
                            fontWeight = FontWeight.Normal,
                            color = textSecondaryCol
                        )
                    )
                }
            }

            // Card 2: Copyright & Footer Links (Privacy Policy & Terms of Use)
            Surface(
                shape = RoundedCornerShape(18.dp),
                color = cardBg,
                border = androidx.compose.foundation.BorderStroke(1.dp, borderCol),
                modifier = Modifier.fillMaxWidth()
            ) {
                Column(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(vertical = 16.dp, horizontal = 20.dp),
                    horizontalAlignment = Alignment.CenterHorizontally,
                    verticalArrangement = Arrangement.spacedBy(8.dp)
                ) {
                    Text(
                        text = "© 2026 IndoPackTrack • All Rights Reserved",
                        style = StitchType.bodySm.copy(
                            fontSize = 11.5.sp,
                            color = textSecondaryCol,
                            fontWeight = FontWeight.Normal
                        )
                    )

                    Row(
                        horizontalArrangement = Arrangement.spacedBy(28.dp),
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Text(
                            text = "Privacy Policy",
                            style = StitchType.bodyMd.copy(
                                fontSize = 13.sp,
                                fontWeight = FontWeight.SemiBold,
                                color = MaterialTheme.colorScheme.onBackground
                            ),
                            modifier = Modifier
                                .clip(RoundedCornerShape(6.dp))
                                .clickable {
                                    navController?.navigate(Screen.PrivacyPolicy.route)
                                }
                                .padding(vertical = 4.dp, horizontal = 6.dp)
                        )

                        Text(
                            text = "Terms of Use",
                            style = StitchType.bodyMd.copy(
                                fontSize = 13.sp,
                                fontWeight = FontWeight.SemiBold,
                                color = MaterialTheme.colorScheme.onBackground
                            ),
                            modifier = Modifier
                                .clip(RoundedCornerShape(6.dp))
                                .clickable {
                                    navController?.navigate(Screen.TermsOfUse.route)
                                }
                                .padding(vertical = 4.dp, horizontal = 6.dp)
                        )
                    }
                }
            }

            Spacer(modifier = Modifier.height(30.dp))
        }
    }

    // =============================================================
    // PRINT DIALOG
    // =============================================================

    if (showPrintDialog) {
        PrintOptionsDialog(
            context = context,
            options = printOptions,
            onDismiss = { showPrintDialog = false },
            onChanged = { refreshKey++ }
        )
    }

    // =============================================================
    // COLOR DIALOG
    // =============================================================

    if (showColorDialog) {
        ColorOptionsDialog(
            context = context,
            options = colorOptions,
            onDismiss = { showColorDialog = false },
            onChanged = { refreshKey++ }
        )
    }

    // =============================================================
    // SUPPLIER MANAGEMENT DIALOG
    // =============================================================

    if (showSupplierDialog) {
        SupplierManagementDialog(
            repository = repo,
            onDismiss = { showSupplierDialog = false }
        )
    }

    if (showPaymentMethodDialog) {
        PaymentMethodSettingsDialog(
            onDismiss = { showPaymentMethodDialog = false }
        )
    }

    // =============================================================
    // EDIT KAPASITAS PRODUKSI DIALOG
    // =============================================================

    if (showEditKapasitasDialog) {
        var kapasitasCount by remember {
            val curVal = companyProfile?.kapasitasProduksiPerHari?.let { if (it > 100) 5 else it } ?: 5
            mutableIntStateOf(curVal)
        }
        AlertDialog(
            onDismissRequest = { showEditKapasitasDialog = false },
            shape = RoundedCornerShape(StitchRadius.card),
            icon = {
                Icon(Icons.Default.PrecisionManufacturing, contentDescription = null, tint = ApexRed, modifier = Modifier.size(28.dp))
            },
            title = {
                Text(
                    text = "Edit Kapasitas Produksi",
                    style = StitchType.headlineSm.copy(
                        fontWeight = FontWeight.Bold,
                        color = MaterialTheme.colorScheme.onBackground
                    )
                )
            },
            text = {
                Column(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalAlignment = Alignment.CenterHorizontally,
                    verticalArrangement = Arrangement.spacedBy(14.dp)
                ) {
                    Text(
                        text = "Tentukan batas maksimal kuota antrean produksi per hari. Sistem akan menampilkan status kuota penuh jika pesanan mencapai batas.",
                        style = StitchType.bodySm.copy(fontSize = 12.sp, color = textSecondaryCol),
                        textAlign = androidx.compose.ui.text.style.TextAlign.Center
                    )

                    // Stepper (- / +)
                    Surface(
                        shape = RoundedCornerShape(14.dp),
                        color = subCardBg,
                        border = androidx.compose.foundation.BorderStroke(1.dp, borderCol)
                    ) {
                        Row(
                            verticalAlignment = Alignment.CenterVertically,
                            modifier = Modifier.padding(horizontal = 8.dp, vertical = 6.dp)
                        ) {
                            IconButton(
                                onClick = { if (kapasitasCount > 1) kapasitasCount-- },
                                enabled = kapasitasCount > 1
                            ) {
                                Icon(
                                    Icons.Default.Remove,
                                    contentDescription = "Kurang",
                                    tint = if (kapasitasCount > 1) MaterialTheme.colorScheme.onBackground else textSecondaryCol.copy(alpha = 0.3f)
                                )
                            }

                            Column(
                                horizontalAlignment = Alignment.CenterHorizontally,
                                modifier = Modifier.padding(horizontal = 20.dp)
                            ) {
                                Text(
                                    text = "$kapasitasCount",
                                    fontSize = 28.sp,
                                    fontWeight = FontWeight.Bold,
                                    color = ApexRed
                                )
                                Text("Slot / Hari", fontSize = 11.sp, color = textSecondaryCol)
                            }

                            IconButton(
                                onClick = { if (kapasitasCount < 100) kapasitasCount++ }
                            ) {
                                Icon(Icons.Default.Add, contentDescription = "Tambah", tint = MaterialTheme.colorScheme.onBackground)
                            }
                        }
                    }

                    // Preset Chips
                    Row(
                        horizontalArrangement = Arrangement.spacedBy(6.dp),
                        modifier = Modifier.horizontalScroll(rememberScrollState())
                    ) {
                        listOf(5, 8, 10, 15, 20).forEach { preset ->
                            val isSel = kapasitasCount == preset
                            Surface(
                                shape = RoundedCornerShape(8.dp),
                                color = if (isSel) ApexRed else cardBg,
                                border = androidx.compose.foundation.BorderStroke(1.dp, if (isSel) ApexRed else borderCol),
                                modifier = Modifier.clickable { kapasitasCount = preset }
                            ) {
                                Text(
                                    text = "$preset Slot",
                                    fontSize = 11.sp,
                                    fontWeight = if (isSel) FontWeight.Bold else FontWeight.Medium,
                                    color = if (isSel) Color.White else textSecondaryCol,
                                    modifier = Modifier.padding(horizontal = 10.dp, vertical = 6.dp)
                                )
                            }
                        }
                    }
                }
            },
            confirmButton = {
                Button(
                    onClick = {
                        val newCap = kapasitasCount
                        scope.launch {
                            val current = companyProfile ?: repo.getCompanyProfile() ?: com.gudangku.admin.data.local.entities.CompanyProfileEntity()
                            repo.saveCompanyProfile(current.copy(kapasitasProduksiPerHari = newCap, updatedAt = System.currentTimeMillis()))
                            showEditKapasitasDialog = false
                        }
                    },
                    colors = ButtonDefaults.buttonColors(containerColor = ApexRed)
                ) {
                    Text("Simpan", fontWeight = FontWeight.Bold, color = Color.White)
                }
            },
            dismissButton = {
                TextButton(onClick = { showEditKapasitasDialog = false }) {
                    Text("Batal")
                }
            }
        )
    }

    // =============================================================
    // EDIT THRESHOLD APPROVAL DIALOG
    // =============================================================

    if (showEditApprovalDialog) {
        var diskonCount by remember {
            val curDiskon = companyProfile?.thresholdApprovalDiskonPersen ?: 15.0
            mutableIntStateOf(curDiskon.toInt().coerceIn(0, 100))
        }

        AlertDialog(
            onDismissRequest = { showEditApprovalDialog = false },
            shape = RoundedCornerShape(StitchRadius.card),
            icon = {
                Icon(Icons.Default.VerifiedUser, contentDescription = null, tint = ApexRed, modifier = Modifier.size(28.dp))
            },
            title = {
                Text(
                    text = "Batas Diskon Invoice",
                    style = StitchType.headlineSm.copy(
                        fontWeight = FontWeight.Bold,
                        color = MaterialTheme.colorScheme.onBackground
                    )
                )
            },
            text = {
                Column(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalAlignment = Alignment.CenterHorizontally,
                    verticalArrangement = Arrangement.spacedBy(14.dp)
                ) {
                    Text(
                        text = "Diskon pesanan invoice yang mencapai atau melampaui ambang batas ini wajib disetujui Super Admin sebelum dapat diterbitkan.",
                        style = StitchType.bodySm.copy(fontSize = 12.sp, color = textSecondaryCol),
                        textAlign = androidx.compose.ui.text.style.TextAlign.Center
                    )

                    // Stepper (- / +)
                    Surface(
                        shape = RoundedCornerShape(14.dp),
                        color = subCardBg,
                        border = androidx.compose.foundation.BorderStroke(1.dp, borderCol)
                    ) {
                        Row(
                            verticalAlignment = Alignment.CenterVertically,
                            modifier = Modifier.padding(horizontal = 8.dp, vertical = 6.dp)
                        ) {
                            IconButton(
                                onClick = { if (diskonCount > 0) diskonCount-- },
                                enabled = diskonCount > 0
                            ) {
                                Icon(
                                    Icons.Default.Remove,
                                    contentDescription = "Kurang",
                                    tint = if (diskonCount > 0) MaterialTheme.colorScheme.onBackground else textSecondaryCol.copy(alpha = 0.3f)
                                )
                            }

                            Column(
                                horizontalAlignment = Alignment.CenterHorizontally,
                                modifier = Modifier.padding(horizontal = 24.dp)
                            ) {
                                Text(
                                    text = "$diskonCount%",
                                    fontSize = 28.sp,
                                    fontWeight = FontWeight.Bold,
                                    color = ApexRed
                                )
                                Text("Ambang Batas", fontSize = 11.sp, color = textSecondaryCol)
                            }

                            IconButton(
                                onClick = { if (diskonCount < 100) diskonCount++ }
                            ) {
                                Icon(Icons.Default.Add, contentDescription = "Tambah", tint = MaterialTheme.colorScheme.onBackground)
                            }
                        }
                    }

                    // Preset Chips
                    Row(
                        horizontalArrangement = Arrangement.spacedBy(6.dp),
                        modifier = Modifier.horizontalScroll(rememberScrollState())
                    ) {
                        listOf(0, 5, 10, 15, 20, 25).forEach { preset ->
                            val isSel = diskonCount == preset
                            val label = if (preset == 0) "Tanpa Batas" else "$preset%"
                            Surface(
                                shape = RoundedCornerShape(8.dp),
                                color = if (isSel) ApexRed else cardBg,
                                border = androidx.compose.foundation.BorderStroke(1.dp, if (isSel) ApexRed else borderCol),
                                modifier = Modifier.clickable { diskonCount = preset }
                            ) {
                                Text(
                                    text = label,
                                    fontSize = 11.sp,
                                    fontWeight = if (isSel) FontWeight.Bold else FontWeight.Medium,
                                    color = if (isSel) Color.White else textSecondaryCol,
                                    modifier = Modifier.padding(horizontal = 10.dp, vertical = 6.dp)
                                )
                            }
                        }
                    }

                    // Keterangan status
                    Surface(
                        shape = RoundedCornerShape(8.dp),
                        color = if (diskonCount == 0) StitchTertiaryContainer else ApexRedContainer.copy(alpha = 0.6f),
                        modifier = Modifier.fillMaxWidth()
                    ) {
                        Text(
                            text = if (diskonCount == 0)
                                "Semua diskon invoice dapat langsung diterbitkan tanpa persetujuan."
                            else
                                "Invoice dengan diskon >= $diskonCount% otomatis ditahan untuk persetujuan Super Admin.",
                            fontSize = 11.sp,
                            fontWeight = FontWeight.Medium,
                            color = if (diskonCount == 0) StitchTertiaryDark else ApexRedDark,
                            textAlign = androidx.compose.ui.text.style.TextAlign.Center,
                            modifier = Modifier.padding(horizontal = 10.dp, vertical = 8.dp)
                        )
                    }
                }
            },
            confirmButton = {
                Button(
                    onClick = {
                        val newDiskon = diskonCount.toDouble()
                        scope.launch {
                            val current = companyProfile ?: repo.getCompanyProfile() ?: com.gudangku.admin.data.local.entities.CompanyProfileEntity()
                            repo.saveCompanyProfile(
                                current.copy(
                                    thresholdApprovalDiskonPersen = newDiskon,
                                    updatedAt = System.currentTimeMillis()
                                )
                            )
                            showEditApprovalDialog = false
                        }
                    },
                    colors = ButtonDefaults.buttonColors(containerColor = ApexRed)
                ) {
                    Text("Simpan Kebijakan", fontWeight = FontWeight.Bold, color = Color.White)
                }
            },
            dismissButton = {
                TextButton(onClick = { showEditApprovalDialog = false }) {
                    Text("Batal")
                }
            }
        )
    }

    // =============================================================
    // RESET
    // =============================================================

    if (showResetDialog) {
        AlertDialog(
            onDismissRequest = { showResetDialog = false },
            shape = RoundedCornerShape(StitchRadius.card),
            icon = {
                Icon(Icons.Default.RestartAlt, contentDescription = null, tint = ApexRed)
            },
            title = {
                Text("Reset Konfigurasi?", style = StitchType.headlineSm.copy(fontSize = 16.sp))
            },
            text = {
                Text(
                    "Pilihan cetakan dan warna akan dikembalikan ke konfigurasi default.",
                    style = StitchType.bodyMd
                )
            },
            confirmButton = {
                Button(
                    onClick = {
                        SettingsOptions.resetToDefault(context)
                        refreshKey++
                        showResetDialog = false
                    },
                    shape = RoundedCornerShape(StitchRadius.button),
                    colors = ButtonDefaults.buttonColors(containerColor = ApexRed)
                ) {
                    Text("Reset", color = Color.White, style = StitchType.labelMd.copy(fontWeight = FontWeight.Bold))
                }
            },
            dismissButton = {
                TextButton(onClick = { showResetDialog = false }) {
                    Text("Batal", style = StitchType.bodyMd)
                }
            }
        )
    }

    if (showPurgeDummyDialog) {
        var isPurging by remember { mutableStateOf(false) }
        AlertDialog(
            onDismissRequest = { if (!isPurging) showPurgeDummyDialog = false },
            shape = RoundedCornerShape(StitchRadius.card),
            icon = {
                Icon(Icons.Default.DeleteForever, contentDescription = null, tint = ApexRed, modifier = Modifier.size(32.dp))
            },
            title = {
                Text(
                    "Reset Total Mode Produksi?",
                    style = StitchType.headlineSm.copy(fontSize = 16.sp, fontWeight = FontWeight.Bold, color = MaterialTheme.colorScheme.onBackground)
                )
            },
            text = {
                Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    Text(
                        "Tindakan ini akan mengosongkan SELURUH master barang, stok gudang, riwayat invoice, transaksi kas, surat jalan, dan hutang/piutang baik dari HP ini maupun dari Cloud Firestore.",
                        style = StitchType.bodySm.copy(color = textSecondaryCol, lineHeight = 18.sp)
                    )
                    Text(
                        "Sinyal reset global akan dikirim ke Cloud sehingga seluruh HP cabang/karyawan lain otomatis ikut bersih dan siap untuk input data riil operasional pabrik.",
                        style = StitchType.bodySm.copy(fontWeight = FontWeight.SemiBold, color = ApexRed, lineHeight = 18.sp)
                    )
                }
            },
            confirmButton = {
                Button(
                    onClick = {
                        isPurging = true
                        scope.launch {
                            try {
                                val db = (context.applicationContext as com.gudangku.admin.GudangKuApp).database
                                com.gudangku.admin.sync.FirestoreSyncManager.factoryResetForProduction(context, db)
                                isPurging = false
                                showPurgeDummyDialog = false
                                refreshKey++
                                android.widget.Toast.makeText(
                                    context,
                                    "Database & Cloud Berhasil Dikosongkan! Aplikasi siap untuk mode produksi riil.",
                                    android.widget.Toast.LENGTH_LONG
                                ).show()
                            } catch (e: Exception) {
                                isPurging = false
                                android.widget.Toast.makeText(
                                    context,
                                    "Gagal reset: ${e.message}",
                                    android.widget.Toast.LENGTH_SHORT
                                ).show()
                            }
                        }
                    },
                    enabled = !isPurging,
                    shape = RoundedCornerShape(StitchRadius.button),
                    colors = ButtonDefaults.buttonColors(containerColor = ApexRed)
                ) {
                    if (isPurging) {
                        CircularProgressIndicator(color = Color.White, modifier = Modifier.size(16.dp), strokeWidth = 2.dp)
                        Spacer(modifier = Modifier.width(6.dp))
                        Text("Mengosongkan Semua Data...")
                    } else {
                        Text("KOSONGKAN SEMUA & RESET CLOUD", color = Color.White, fontWeight = FontWeight.Bold, fontSize = 11.5.sp)
                    }
                }
            },
            dismissButton = {
                TextButton(
                    onClick = { showPurgeDummyDialog = false },
                    enabled = !isPurging
                ) {
                    Text("Batal")
                }
            }
        )
    }

    // =============================================================
    // RESTORE CONFIRMATION DIALOG (PERINGATAN KERAS)
    // =============================================================
    // Pilih backup cloud -> unduh & buka kunci -> lanjut ke dialog konfirmasi pulihkan yang sama
    daftarCloud?.let { daftar ->
        AlertDialog(
            onDismissRequest = { daftarCloud = null },
            title = { Text("Pilih backup cloud") },
            text = {
                if (daftar.isEmpty()) Text("Belum ada backup di cloud. Tekan \"Backup ke Cloud\" dulu.")
                else Column(Modifier.heightIn(max = 360.dp).verticalScroll(rememberScrollState())) {
                    daftar.forEach { c ->
                        TextButton(onClick = {
                            daftarCloud = null
                            cloudSibuk = true
                            scope.launch {
                                runCatching { com.gudangku.admin.utils.BackupCloud.unduh(context, c) }
                                    .onSuccess { f -> pendingRestoreUri = android.net.Uri.fromFile(f); showRestoreConfirmDialog = true }
                                    .onFailure { android.widget.Toast.makeText(context, "Gagal mengunduh backup: ${it.message}", android.widget.Toast.LENGTH_LONG).show() }
                                cloudSibuk = false
                            }
                        }) { Text("${c.tanggal} · ${c.ukuran / 1024} KB") }
                    }
                }
            },
            confirmButton = { TextButton(onClick = { daftarCloud = null }) { Text("Tutup") } }
        )
    }

    if (showRestoreConfirmDialog && pendingRestoreUri != null) {
        AlertDialog(
            onDismissRequest = {
                if (!isImporting) {
                    showRestoreConfirmDialog = false
                    pendingRestoreUri = null
                }
            },
            shape = RoundedCornerShape(StitchRadius.card),
            icon = {
                Icon(
                    imageVector = Icons.Default.Warning,
                    contentDescription = null,
                    tint = ApexRed,
                    modifier = Modifier.size(36.dp)
                )
            },
            title = {
                Text(
                    text = "PERINGATAN KERAS: Pulihkan Data",
                    style = StitchType.headlineSm.copy(fontSize = 16.sp, color = ApexRed, fontWeight = FontWeight.Bold)
                )
            },
            text = {
                Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    Text(
                        text = "Tindakan ini akan MENGGANTI SELURUH data saat ini dengan data dari file backup. Data yang belum di-backup akan HILANG. Lanjutkan?",
                        style = StitchType.bodyMd.copy(fontSize = 13.sp, fontWeight = FontWeight.SemiBold)
                    )
                    Text(
                        text = "• Seluruh database gudang, invoice, customer, dan cashflow akan ditimpa.\n• Seluruh foto bukti struk/transfer akan dipulihkan.\n• Setelah proses selesai, aplikasi akan otomatis memuat ulang (restart) dari awal.",
                        style = StitchType.bodySm.copy(fontSize = 11.sp, color = textSecondaryCol)
                    )
                }
            },
            confirmButton = {
                Button(
                    onClick = {
                        val uri = pendingRestoreUri ?: return@Button
                        isImporting = true
                        scope.launch(kotlinx.coroutines.Dispatchers.IO) {
                            val success = com.gudangku.admin.utils.BackupHelper.restoreBackupZip(context, uri)
                            kotlinx.coroutines.withContext(kotlinx.coroutines.Dispatchers.Main) {
                                isImporting = false
                                showRestoreConfirmDialog = false
                                pendingRestoreUri = null
                                if (success) {
                                    android.widget.Toast.makeText(
                                        context,
                                        "Data berhasil dipulihkan! Aplikasi akan memuat ulang...",
                                        android.widget.Toast.LENGTH_LONG
                                    ).show()
                                    com.gudangku.admin.utils.BackupHelper.restartApp(context)
                                } else {
                                    android.widget.Toast.makeText(
                                        context,
                                        "Gagal memulihkan database dari file ZIP terpilih.",
                                        android.widget.Toast.LENGTH_LONG
                                    ).show()
                                }
                            }
                        }
                    },
                    enabled = !isImporting,
                    shape = RoundedCornerShape(StitchRadius.button),
                    colors = ButtonDefaults.buttonColors(containerColor = ApexRed)
                ) {
                    if (isImporting) {
                        CircularProgressIndicator(
                            modifier = Modifier.size(16.dp),
                            color = Color.White,
                            strokeWidth = 2.dp
                        )
                        Spacer(modifier = Modifier.width(6.dp))
                        Text("Memproses...", color = Color.White)
                    } else {
                        Text(
                            text = "TIMPA & PULIHKAN DATA",
                            color = Color.White,
                            style = StitchType.labelMd.copy(fontWeight = FontWeight.Bold)
                        )
                    }
                }
            },
            dismissButton = {
                TextButton(
                    onClick = {
                        showRestoreConfirmDialog = false
                        pendingRestoreUri = null
                    },
                    enabled = !isImporting
                ) {
                    Text("Batal", style = StitchType.bodyMd)
                }
            }
        )
    }

    // =============================================================
    // KONFIRMASI LOGOUT
    // =============================================================
    if (showLogoutDialog) {
        AlertDialog(
            onDismissRequest = { showLogoutDialog = false },
            shape = RoundedCornerShape(StitchRadius.card),
            icon = {
                Icon(
                    imageVector = Icons.Default.Logout,
                    contentDescription = null,
                    tint = ApexRed,
                    modifier = Modifier.size(32.dp)
                )
            },
            title = {
                Text(
                    text = "Konfirmasi Keluar Akun",
                    style = StitchType.headlineSm.copy(fontSize = 16.sp, fontWeight = FontWeight.Bold)
                )
            },
            text = {
                Text(
                    text = "Apakah Anda yakin ingin keluar dari akun (${currentUser?.email ?: "Sesi Lokal"})? Data yang tersimpan offline di perangkat ini tetap aman.",
                    style = StitchType.bodyMd.copy(fontSize = 13.sp, color = textSecondaryCol)
                )
            },
            confirmButton = {
                Button(
                    onClick = {
                        showLogoutDialog = false
                        com.gudangku.admin.auth.FirebaseAuthManager.signOut(context)
                        navController?.navigate(com.gudangku.admin.ui.navigation.Screen.Login.route) {
                            popUpTo(0) { inclusive = true }
                        }
                    },
                    shape = RoundedCornerShape(StitchRadius.button),
                    colors = ButtonDefaults.buttonColors(containerColor = ApexRed)
                ) {
                    Text("Ya, Keluar", color = Color.White, fontWeight = FontWeight.Bold)
                }
            },
            dismissButton = {
                TextButton(onClick = { showLogoutDialog = false }) {
                    Text("Batal", style = StitchType.bodyMd)
                }
            }
        )
    }

    // =============================================================
    // EDIT PROFIL PERUSAHAAN DIALOG
    // =============================================================
    if (showEditCompanyDialog) {
        var editNama by remember(companyProfile) {
            mutableStateOf(companyProfile?.namaPerusahaan ?: "PT INDOPACK LESTARI")
        }
        var editTagline by remember(companyProfile) {
            mutableStateOf(companyProfile?.tagline ?: "Distributor Kemasan Minuman, Sablon Cup & Packaging Custom")
        }
        var editAlamat by remember(companyProfile) {
            mutableStateOf(companyProfile?.alamat ?: "Jln Edelweis Blok KA No. 27 Bumi Indah Tahap 5, Sukamantri, Pasarkemis, Tangerang 15560")
        }
        var editTelepon by remember(companyProfile) {
            mutableStateOf(companyProfile?.telepon ?: "+62 812-8888-0000")
        }
        var editEmail by remember(companyProfile) {
            mutableStateOf(companyProfile?.email ?: "order@indopacklestari.com")
        }
        var editBank by remember(companyProfile) {
            mutableStateOf(companyProfile?.namaBank ?: "BANK BCA")
        }
        var editAtasNama by remember(companyProfile) {
            mutableStateOf(companyProfile?.atasNama ?: "ANDRIANSYAH")
        }
        var editNoRekening by remember(companyProfile) {
            mutableStateOf(companyProfile?.nomorRekening ?: "0450940534")
        }

        Dialog(
            onDismissRequest = { showEditCompanyDialog = false },
            properties = DialogProperties(usePlatformDefaultWidth = false)
        ) {
            Surface(
                modifier = Modifier
                    .fillMaxWidth(0.94f)
                    .fillMaxHeight(0.88f),
                shape = RoundedCornerShape(16.dp),
                color = MaterialTheme.colorScheme.surface,
                tonalElevation = 6.dp,
                border = androidx.compose.foundation.BorderStroke(1.dp, borderCol)
            ) {
                Column(
                    modifier = Modifier
                        .fillMaxSize()
                        .padding(20.dp)
                ) {
                    // Header Dialog
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.SpaceBetween,
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Surface(
                                shape = RoundedCornerShape(10.dp),
                                color = ApexRedContainer,
                                modifier = Modifier.size(38.dp)
                            ) {
                                Box(contentAlignment = Alignment.Center) {
                                    Icon(Icons.Default.Business, contentDescription = null, tint = ApexRed, modifier = Modifier.size(20.dp))
                                }
                            }
                            Spacer(modifier = Modifier.width(12.dp))
                            Column {
                                Text(
                                    text = "Edit Profil Perusahaan",
                                    style = StitchType.headlineSm.copy(fontSize = 16.sp, fontWeight = FontWeight.Bold)
                                )
                                Text(
                                    text = "Identitas kop surat invoice & surat jalan",
                                    style = StitchType.bodySm.copy(fontSize = 11.sp, color = textSecondaryCol)
                                )
                            }
                        }
                        IconButton(onClick = { showEditCompanyDialog = false }) {
                            Icon(Icons.Default.Close, contentDescription = "Tutup", tint = textSecondaryCol)
                        }
                    }

                    Spacer(modifier = Modifier.height(14.dp))
                    HorizontalDivider(color = borderCol.copy(alpha = 0.5f))
                    Spacer(modifier = Modifier.height(14.dp))

                    // Form Fields (Scrollable)
                    val inputBg = if (isDark) CardDarkElevated else SurfaceContainerLow
                    val inputColors = OutlinedTextFieldDefaults.colors(
                        focusedBorderColor = ApexRed,
                        unfocusedBorderColor = borderCol,
                        focusedLabelColor = ApexRed,
                        unfocusedLabelColor = textSecondaryCol,
                        focusedContainerColor = inputBg,
                        unfocusedContainerColor = inputBg
                    )

                    Column(
                        modifier = Modifier
                            .weight(1f)
                            .verticalScroll(rememberScrollState()),
                        verticalArrangement = Arrangement.spacedBy(14.dp)
                    ) {
                        OutlinedTextField(
                            value = editNama,
                            onValueChange = { editNama = it },
                            label = { Text("Nama Perusahaan / Bisnis", fontWeight = FontWeight.SemiBold) },
                            placeholder = { Text("cth: PT INDOPACK LESTARI") },
                            leadingIcon = {
                                Icon(Icons.Default.Business, contentDescription = null, tint = ApexRed, modifier = Modifier.size(18.dp))
                            },
                            singleLine = true,
                            colors = inputColors,
                            modifier = Modifier.fillMaxWidth(),
                            shape = RoundedCornerShape(10.dp)
                        )

                        OutlinedTextField(
                            value = editTagline,
                            onValueChange = { editTagline = it },
                            label = { Text("Slogan / Tagline Bisnis", fontWeight = FontWeight.SemiBold) },
                            placeholder = { Text("cth: Distributor Kemasan & Sablon") },
                            leadingIcon = {
                                Icon(Icons.Default.Storefront, contentDescription = null, tint = ApexRed, modifier = Modifier.size(18.dp))
                            },
                            singleLine = true,
                            colors = inputColors,
                            modifier = Modifier.fillMaxWidth(),
                            shape = RoundedCornerShape(10.dp)
                        )

                        OutlinedTextField(
                            value = editAlamat,
                            onValueChange = { editAlamat = it },
                            label = { Text("Alamat Kantor & Gudang", fontWeight = FontWeight.SemiBold) },
                            placeholder = { Text("Alamat lengkap yang tercetak pada invoice") },
                            leadingIcon = {
                                Icon(Icons.Default.Place, contentDescription = null, tint = ApexRed, modifier = Modifier.size(18.dp))
                            },
                            minLines = 2,
                            maxLines = 3,
                            colors = inputColors,
                            modifier = Modifier.fillMaxWidth(),
                            shape = RoundedCornerShape(10.dp)
                        )

                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            horizontalArrangement = Arrangement.spacedBy(10.dp)
                        ) {
                            OutlinedTextField(
                                value = editTelepon,
                                onValueChange = { editTelepon = it },
                                label = { Text("WhatsApp / Telp", fontWeight = FontWeight.SemiBold) },
                                placeholder = { Text("+62 812...") },
                                leadingIcon = {
                                    Icon(Icons.Default.Phone, contentDescription = null, tint = ApexRed, modifier = Modifier.size(17.dp))
                                },
                                singleLine = true,
                                colors = inputColors,
                                modifier = Modifier.weight(1f),
                                shape = RoundedCornerShape(10.dp)
                            )

                            OutlinedTextField(
                                value = editEmail,
                                onValueChange = { editEmail = it },
                                label = { Text("Email Kantor", fontWeight = FontWeight.SemiBold) },
                                placeholder = { Text("kontak@...") },
                                leadingIcon = {
                                    Icon(Icons.Default.Email, contentDescription = null, tint = ApexRed, modifier = Modifier.size(17.dp))
                                },
                                singleLine = true,
                                colors = inputColors,
                                modifier = Modifier.weight(1f),
                                shape = RoundedCornerShape(10.dp)
                            )
                        }

                        Surface(
                            shape = RoundedCornerShape(8.dp),
                            color = ApexRedContainer.copy(alpha = 0.5f),
                            border = androidx.compose.foundation.BorderStroke(1.dp, ApexRed.copy(alpha = 0.25f)),
                            modifier = Modifier.fillMaxWidth()
                        ) {
                            Row(
                                modifier = Modifier.padding(horizontal = 12.dp, vertical = 8.dp),
                                verticalAlignment = Alignment.CenterVertically
                            ) {
                                Icon(Icons.Default.AccountBalance, contentDescription = null, tint = ApexRedDark, modifier = Modifier.size(16.dp))
                                Spacer(modifier = Modifier.width(8.dp))
                                Text(
                                    text = "REKENING PEMBAYARAN FAKTUR & INVOICE",
                                    fontSize = 11.sp,
                                    fontWeight = FontWeight.Bold,
                                    color = ApexRedDark,
                                    letterSpacing = 0.4.sp
                                )
                            }
                        }

                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            horizontalArrangement = Arrangement.spacedBy(10.dp)
                        ) {
                            OutlinedTextField(
                                value = editBank,
                                onValueChange = { editBank = it },
                                label = { Text("Nama Bank", fontWeight = FontWeight.SemiBold) },
                                placeholder = { Text("BCA / Mandiri") },
                                leadingIcon = {
                                    Icon(Icons.Default.Payment, contentDescription = null, tint = ApexRed, modifier = Modifier.size(17.dp))
                                },
                                singleLine = true,
                                colors = inputColors,
                                modifier = Modifier.weight(0.9f),
                                shape = RoundedCornerShape(10.dp)
                            )

                            OutlinedTextField(
                                value = editNoRekening,
                                onValueChange = { editNoRekening = it },
                                label = { Text("No. Rekening", fontWeight = FontWeight.SemiBold) },
                                placeholder = { Text("04509...") },
                                singleLine = true,
                                colors = inputColors,
                                modifier = Modifier.weight(1.1f),
                                shape = RoundedCornerShape(10.dp)
                            )
                        }

                        OutlinedTextField(
                            value = editAtasNama,
                            onValueChange = { editAtasNama = it },
                            label = { Text("Atas Nama Pemilik Rekening", fontWeight = FontWeight.SemiBold) },
                            placeholder = { Text("Nama pemilik akun bank") },
                            leadingIcon = {
                                Icon(Icons.Default.Person, contentDescription = null, tint = ApexRed, modifier = Modifier.size(17.dp))
                            },
                            singleLine = true,
                            colors = inputColors,
                            modifier = Modifier.fillMaxWidth(),
                            shape = RoundedCornerShape(10.dp)
                        )
                    }

                    Spacer(modifier = Modifier.height(14.dp))
                    HorizontalDivider(color = borderCol.copy(alpha = 0.5f))
                    Spacer(modifier = Modifier.height(14.dp))

                    // Action Buttons
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.spacedBy(10.dp)
                    ) {
                        OutlinedButton(
                            onClick = { showEditCompanyDialog = false },
                            shape = RoundedCornerShape(8.dp),
                            modifier = Modifier.weight(1f).height(44.dp)
                        ) {
                            Text("Batal")
                        }

                        Button(
                            onClick = {
                                if (editNama.isBlank()) {
                                    android.widget.Toast.makeText(context, "Nama perusahaan tidak boleh kosong", android.widget.Toast.LENGTH_SHORT).show()
                                    return@Button
                                }
                                scope.launch {
                                    val current = companyProfile ?: repo.getCompanyProfile() ?: com.gudangku.admin.data.local.entities.CompanyProfileEntity()
                                    val updated = current.copy(
                                        namaPerusahaan = editNama.trim(),
                                        tagline = editTagline.trim(),
                                        alamat = editAlamat.trim(),
                                        telepon = editTelepon.trim(),
                                        email = editEmail.trim(),
                                        namaBank = editBank.trim(),
                                        atasNama = editAtasNama.trim(),
                                        nomorRekening = editNoRekening.trim(),
                                        updatedAt = System.currentTimeMillis()
                                    )
                                    repo.saveCompanyProfile(updated)
                                    showEditCompanyDialog = false
                                    android.widget.Toast.makeText(context, "Profil perusahaan berhasil diperbarui", android.widget.Toast.LENGTH_SHORT).show()
                                }
                            },
                            shape = RoundedCornerShape(8.dp),
                            colors = ButtonDefaults.buttonColors(containerColor = ApexRed),
                            modifier = Modifier.weight(1f).height(44.dp)
                        ) {
                            Icon(Icons.Default.Save, contentDescription = null, modifier = Modifier.size(16.dp))
                            Spacer(modifier = Modifier.width(6.dp))
                            Text("Simpan Perubahan", fontWeight = FontWeight.Bold)
                        }
                    }
                }
            }
        }
    }
}

// =================================================================
// STITCH CARD — wrapper standar: radius 14dp, border 1dp, elevation 0
// (menegakkan aturan "no box-shadow" dari DESIGN.md)
// =================================================================

@Composable
private fun StitchCard(
    cardBg: Color,
    borderCol: Color,
    content: @Composable ColumnScope.() -> Unit
) {
    Card(
        modifier = Modifier.fillMaxWidth(),
        shape = RoundedCornerShape(StitchRadius.card),
        colors = CardDefaults.cardColors(containerColor = cardBg),
        elevation = CardDefaults.cardElevation(
            defaultElevation = StitchElevation.level1,
            pressedElevation = StitchElevation.level1,
            focusedElevation = StitchElevation.level1
        ),
        border = androidx.compose.foundation.BorderStroke(1.dp, borderCol)
    ) {
        Column(content = content)
    }
}

// =================================================================
// SECTION TITLE
// =================================================================

@Composable
private fun SettingsSectionTitle(
    title: String,
    subtitle: String,
    textSecondaryCol: Color
) {
    Column {
        Text(
            text = title,
            style = StitchType.labelSm.copy(
                fontSize = 10.sp,
                fontWeight = FontWeight.Bold,
                color = ApexRed,
                letterSpacing = 1.sp
            )
        )
        Text(
            text = subtitle,
            style = StitchType.bodySm.copy(fontSize = 10.sp, color = textSecondaryCol.copy(alpha = 0.9f))
        )
    }
}

// =================================================================
// NAVIGATION CARD
// =================================================================

@Composable
private fun SettingsNavigationCard(
    icon: androidx.compose.ui.graphics.vector.ImageVector,
    title: String,
    subtitle: String,
    trailingText: String,
    cardBg: Color,
    borderCol: Color,
    onClick: () -> Unit
) {
    Card(
        modifier = Modifier
            .fillMaxWidth()
            .clickable { onClick() },
        shape = RoundedCornerShape(StitchRadius.card),
        colors = CardDefaults.cardColors(containerColor = cardBg),
        elevation = CardDefaults.cardElevation(defaultElevation = StitchElevation.level1),
        border = androidx.compose.foundation.BorderStroke(1.dp, borderCol)
    ) {
        Row(
            modifier = Modifier
                .padding(14.dp)
                .heightIn(min = 48.dp),
            verticalAlignment = Alignment.CenterVertically
        ) {
            Box(
                modifier = Modifier
                    .size(42.dp)
                    .clip(RoundedCornerShape(10.dp))
                    .background(ApexRedContainer),
                contentAlignment = Alignment.Center
            ) {
                Icon(
                    imageVector = icon,
                    contentDescription = null,
                    tint = ApexRedDark,
                    modifier = Modifier.size(21.dp)
                )
            }

            Spacer(modifier = Modifier.width(12.dp))

            Column(modifier = Modifier.weight(1f)) {
                Text(
                    text = title,
                    style = StitchType.bodyMd.copy(
                        fontSize = 13.sp,
                        fontWeight = FontWeight.Bold,
                        color = MaterialTheme.colorScheme.onBackground
                    )
                )
                Text(
                    text = subtitle,
                    style = StitchType.bodySm.copy(
                        fontSize = 10.sp,
                        color = MaterialTheme.colorScheme.onBackground.copy(alpha = 0.65f)
                    )
                )
            }

            Column(horizontalAlignment = Alignment.End) {
                Text(
                    text = trailingText,
                    style = StitchType.labelSm.copy(
                        fontSize = 10.sp,
                        fontWeight = FontWeight.Bold,
                        color = ApexRed
                    )
                )
                Icon(
                    Icons.Default.ChevronRight,
                    contentDescription = null,
                    tint = MaterialTheme.colorScheme.onBackground.copy(alpha = 0.5f),
                    modifier = Modifier.size(18.dp)
                )
            }
        }
    }
}

// =================================================================
// STAT ROW — nilai numerik/kode pakai JetBrains Mono (labelLg)
// =================================================================

@Composable
private fun SettingsStatRow(
    label: String,
    value: String,
    textColor: Color,
    secondaryColor: Color
) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .heightIn(min = 24.dp),
        horizontalArrangement = Arrangement.SpaceBetween,
        verticalAlignment = Alignment.CenterVertically
    ) {
        Text(
            text = label,
            style = StitchType.bodyMd.copy(fontSize = 12.sp, color = secondaryColor)
        )
        Text(
            text = value,
            style = StitchType.labelLg.copy(fontSize = 12.sp, color = textColor)
        )
    }
}

// =================================================================
// BOLD OPTION CARD — kartu dipertegas: border 1.5dp + aksen strip
// kiri warna ApexRed saat aktif; redup (alpha 0.5) saat nonaktif.
// Dipakai bersama oleh PrintOptionsDialog & ColorOptionsDialog agar
// bahasa visual "tegas" konsisten di kedua pengaturan.
// =================================================================

@Composable
private fun BoldOptionCard(
    isActive: Boolean,
    cardBg: Color,
    borderCol: Color,
    content: @Composable RowScope.() -> Unit
) {
    Card(
        modifier = Modifier
            .fillMaxWidth()
            .padding(bottom = 10.dp),
        shape = RoundedCornerShape(StitchRadius.card),
        colors = CardDefaults.cardColors(
            containerColor = if (isActive) cardBg else cardBg.copy(alpha = 0.5f)
        ),
        elevation = CardDefaults.cardElevation(defaultElevation = 0.dp),
        border = androidx.compose.foundation.BorderStroke(
            width = if (isActive) 1.5.dp else 1.dp,
            color = if (isActive) ApexRed else borderCol
        )
    ) {
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .height(IntrinsicSize.Min)
        ) {
            Box(
                modifier = Modifier
                    .width(4.dp)
                    .fillMaxHeight()
                    .background(if (isActive) ApexRed else Color.Transparent)
            )
            Row(
                modifier = Modifier
                    .weight(1f)
                    .padding(12.dp)
                    .heightIn(min = 48.dp),
                verticalAlignment = Alignment.CenterVertically,
                content = content
            )
        }
    }
}

// =================================================================
// PRINT OPTIONS DIALOG — Full Screen, sesuai mockup Stitch
// =================================================================

@Composable
private fun PrintOptionsDialog(
    context: android.content.Context,
    options: List<SettingsOptions.PrintOption>,
    onDismiss: () -> Unit,
    onChanged: () -> Unit
) {
    var showAdd by remember { mutableStateOf(false) }

    Dialog(
        onDismissRequest = onDismiss,
        properties = DialogProperties(usePlatformDefaultWidth = false)
    ) {
        Surface(
            modifier = Modifier.fillMaxSize(),
            color = MaterialTheme.colorScheme.background
        ) {
            Column(modifier = Modifier.fillMaxSize()) {

                // Top Bar
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(horizontal = 16.dp, vertical = 14.dp),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    IconButton(onClick = onDismiss) {
                        Icon(Icons.AutoMirrored.Filled.ArrowBack, contentDescription = "Kembali")
                    }
                    Spacer(modifier = Modifier.width(4.dp))
                    Column {
                        Text("Pengaturan Cetakan", style = StitchType.headlineSm.copy(fontSize = 18.sp))
                        Text(
                            "Kelola pilihan cetakan pada invoice",
                            style = StitchType.bodySm.copy(
                                color = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.6f)
                            )
                        )
                    }
                }

                Column(
                    modifier = Modifier
                        .weight(1f)
                        .verticalScroll(rememberScrollState())
                        .padding(horizontal = 16.dp)
                ) {

                    Surface(
                        shape = RoundedCornerShape(StitchRadius.chipLg),
                        color = ApexRedContainer
                    ) {
                        Text(
                            text = "${options.count { it.isActive }} Opsi Aktif • ${options.size} Total",
                            style = StitchType.labelMd.copy(
                                fontSize = 11.sp,
                                fontWeight = FontWeight.Bold,
                                color = ApexRedDark
                            ),
                            modifier = Modifier.padding(horizontal = 12.dp, vertical = 8.dp)
                        )
                    }

                    Spacer(modifier = Modifier.height(14.dp))

                    val borderColLocal = MaterialTheme.colorScheme.outline.copy(alpha = 0.3f)

                    options.forEach { option ->
                        val isDefault = option.id == "print_polos"

                        BoldOptionCard(
                            isActive = option.isActive,
                            cardBg = MaterialTheme.colorScheme.surface,
                            borderCol = borderColLocal
                        ) {
                            Icon(
                                Icons.Default.DragIndicator,
                                contentDescription = null,
                                tint = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.3f)
                            )

                            Spacer(modifier = Modifier.width(8.dp))

                            Column(modifier = Modifier.weight(1f)) {
                                Row(verticalAlignment = Alignment.CenterVertically) {
                                    Text(
                                        text = option.nama,
                                        style = StitchType.bodyMd.copy(
                                            fontSize = 13.sp,
                                            fontWeight = FontWeight.Bold,
                                            textDecoration = if (!option.isActive)
                                                TextDecoration.LineThrough
                                            else null,
                                            color = if (option.isActive)
                                                MaterialTheme.colorScheme.onSurface
                                            else
                                                MaterialTheme.colorScheme.onSurface.copy(alpha = 0.5f)
                                        )
                                    )

                                    if (isDefault) {
                                        Spacer(modifier = Modifier.width(6.dp))
                                        Surface(
                                            shape = RoundedCornerShape(StitchRadius.chipSm),
                                            color = ApexRedContainer
                                        ) {
                                            Text(
                                                "DEFAULT",
                                                style = StitchType.labelSm.copy(
                                                    fontSize = 8.sp,
                                                    fontWeight = FontWeight.Bold,
                                                    color = ApexRedDark
                                                ),
                                                modifier = Modifier.padding(horizontal = 5.dp, vertical = 1.dp)
                                            )
                                        }
                                    }
                                }

                                Text(
                                    text = if (!option.isActive)
                                        "Nonaktif • Tersimpan untuk riwayat invoice"
                                    else option.description,
                                    style = StitchType.bodySm.copy(
                                        fontSize = 10.sp,
                                        color = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.55f)
                                    )
                                )
                            }

                            Switch(
                                checked = option.isActive,
                                onCheckedChange = { checked ->
                                    SettingsOptions.setPrintActive(context, option.id, checked)
                                    onChanged()
                                },
                                colors = SwitchDefaults.colors(
                                    checkedThumbColor = Color.White,
                                    checkedTrackColor = ApexRed
                                )
                            )

                            var showMenu by remember { mutableStateOf(false) }
                            Box {
                                IconButton(onClick = { showMenu = true }, modifier = Modifier.size(32.dp)) {
                                    Icon(
                                        Icons.Default.MoreVert,
                                        contentDescription = "Menu",
                                        tint = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.6f)
                                    )
                                }
                                DropdownMenu(expanded = showMenu, onDismissRequest = { showMenu = false }) {
                                    if (option.id.startsWith("custom_")) {
                                        DropdownMenuItem(
                                            text = { Text("Hapus", color = ApexRed) },
                                            onClick = {
                                                SettingsOptions.deletePrintOption(context, option.id)
                                                onChanged()
                                                showMenu = false
                                            }
                                        )
                                    } else {
                                        DropdownMenuItem(
                                            text = { Text("Tidak ada aksi") },
                                            onClick = { showMenu = false },
                                            enabled = false
                                        )
                                    }
                                }
                            }
                        }
                    }

                    Spacer(modifier = Modifier.height(4.dp))

                    Surface(
                        shape = RoundedCornerShape(StitchRadius.card),
                        color = ApexRedContainer.copy(alpha = 0.3f)
                    ) {
                        Row(
                            modifier = Modifier.padding(12.dp),
                            verticalAlignment = Alignment.Top
                        ) {
                            Icon(
                                Icons.Default.Info,
                                contentDescription = null,
                                tint = ApexRed,
                                modifier = Modifier.size(16.dp)
                            )
                            Spacer(modifier = Modifier.width(8.dp))
                            Text(
                                text = "Opsi yang dinonaktifkan tidak akan muncul pada form invoice baru. Riwayat pada invoice lama tetap aman dan tidak berubah.",
                                style = StitchType.bodySm.copy(
                                    fontSize = 10.sp,
                                    color = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.7f)
                                )
                            )
                        }
                    }

                    Spacer(modifier = Modifier.height(12.dp))

                    Button(
                        onClick = { showAdd = true },
                        modifier = Modifier
                            .fillMaxWidth()
                            .heightIn(min = 48.dp),
                        shape = RoundedCornerShape(StitchRadius.button),
                        colors = ButtonDefaults.buttonColors(containerColor = ApexRed)
                    ) {
                        Icon(Icons.Default.Add, contentDescription = null, modifier = Modifier.size(16.dp))
                        Spacer(modifier = Modifier.width(5.dp))
                        Text("Tambah Cetakan", color = Color.White, style = StitchType.labelMd.copy(fontWeight = FontWeight.Bold))
                    }

                    Spacer(modifier = Modifier.height(24.dp))
                }
            }
        }
    }

    if (showAdd) {
        AddPrintDialog(
            context = context,
            onDismiss = { showAdd = false },
            onSaved = { showAdd = false; onChanged() }
        )
    }
}

// =================================================================
// ADD PRINT
// =================================================================

@Composable
private fun AddPrintDialog(
    context: android.content.Context,
    onDismiss: () -> Unit,
    onSaved: () -> Unit
) {
    var name by remember { mutableStateOf("") }
    var description by remember { mutableStateOf("") }

    AlertDialog(
        onDismissRequest = onDismiss,
        shape = RoundedCornerShape(StitchRadius.card),
        title = { Text("Tambah Cetakan", style = StitchType.headlineSm.copy(fontSize = 16.sp)) },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                OutlinedTextField(
                    value = name,
                    onValueChange = { name = it },
                    label = { Text("Nama Cetakan", style = StitchType.bodySm) },
                    textStyle = StitchType.bodyMd,
                    shape = RoundedCornerShape(StitchRadius.button),
                    modifier = Modifier.fillMaxWidth(),
                    singleLine = true,
                    colors = OutlinedTextFieldDefaults.colors(focusedBorderColor = ApexRed)
                )

                OutlinedTextField(
                    value = description,
                    onValueChange = { description = it },
                    label = { Text("Deskripsi", style = StitchType.bodySm) },
                    textStyle = StitchType.bodyMd,
                    shape = RoundedCornerShape(StitchRadius.button),
                    modifier = Modifier.fillMaxWidth(),
                    maxLines = 3,
                    colors = OutlinedTextFieldDefaults.colors(focusedBorderColor = ApexRed)
                )
            }
        },
        confirmButton = {
            Button(
                onClick = {
                    if (name.isNotBlank()) {
                        SettingsOptions.addPrintOption(context, name, description)
                        onSaved()
                    }
                },
                enabled = name.isNotBlank(),
                shape = RoundedCornerShape(StitchRadius.button),
                colors = ButtonDefaults.buttonColors(containerColor = ApexRed)
            ) {
                Text("Tambah", color = Color.White, style = StitchType.labelMd.copy(fontWeight = FontWeight.Bold))
            }
        },
        dismissButton = {
            TextButton(onClick = onDismiss) { Text("Batal", style = StitchType.bodyMd) }
        }
    )
}

// =================================================================
// COLOR OPTIONS DIALOG — Full Screen, sesuai mockup Stitch
// =================================================================

@Composable
private fun ColorOptionsDialog(
    context: android.content.Context,
    options: List<SettingsOptions.ColorOption>,
    onDismiss: () -> Unit,
    onChanged: () -> Unit
) {
    var showAdd by remember { mutableStateOf(false) }

    Dialog(
        onDismissRequest = onDismiss,
        properties = DialogProperties(usePlatformDefaultWidth = false)
    ) {
        Surface(
            modifier = Modifier.fillMaxSize(),
            color = MaterialTheme.colorScheme.background
        ) {
            Column(modifier = Modifier.fillMaxSize()) {

                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(horizontal = 16.dp, vertical = 14.dp),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    IconButton(onClick = onDismiss) {
                        Icon(Icons.AutoMirrored.Filled.ArrowBack, contentDescription = "Kembali")
                    }
                    Spacer(modifier = Modifier.width(4.dp))
                    Column {
                        Text("Pengaturan Warna", style = StitchType.headlineSm.copy(fontSize = 18.sp))
                        Text(
                            "Kelola pilihan warna sablon",
                            style = StitchType.bodySm.copy(
                                color = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.6f)
                            )
                        )
                    }
                }

                Column(
                    modifier = Modifier
                        .weight(1f)
                        .verticalScroll(rememberScrollState())
                        .padding(horizontal = 16.dp)
                ) {

                    Surface(
                        shape = RoundedCornerShape(StitchRadius.card),
                        color = ApexRedContainer.copy(alpha = 0.4f)
                    ) {
                        Row(
                            modifier = Modifier.padding(12.dp),
                            verticalAlignment = Alignment.Top
                        ) {
                            Icon(
                                Icons.Default.Info,
                                contentDescription = null,
                                tint = ApexRed,
                                modifier = Modifier.size(16.dp)
                            )
                            Spacer(modifier = Modifier.width(8.dp))
                            Text(
                                text = "Warna yang dinonaktifkan tetap tercatat pada dokumen historis transaksi dan kartu stok terdahulu.",
                                style = StitchType.bodySm.copy(
                                    fontSize = 10.sp,
                                    color = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.7f)
                                )
                            )
                        }
                    }

                    Spacer(modifier = Modifier.height(14.dp))

                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.SpaceBetween,
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Text(
                                "PILIHAN WARNA",
                                style = StitchType.labelSm.copy(fontSize = 10.sp, fontWeight = FontWeight.Bold)
                            )
                            Spacer(modifier = Modifier.width(6.dp))
                            Surface(
                                shape = RoundedCornerShape(StitchRadius.chipSm),
                                color = ApexRedContainer
                            ) {
                                Text(
                                    "${options.count { it.isActive }} Aktif",
                                    style = StitchType.labelSm.copy(
                                        fontSize = 9.sp,
                                        fontWeight = FontWeight.Bold,
                                        color = ApexRedDark
                                    ),
                                    modifier = Modifier.padding(horizontal = 6.dp, vertical = 2.dp)
                                )
                            }
                        }

                        TextButton(onClick = { showAdd = true }) {
                            Icon(Icons.Default.Add, contentDescription = null, tint = ApexRed, modifier = Modifier.size(15.dp))
                            Spacer(modifier = Modifier.width(3.dp))
                            Text("Tambah", color = ApexRed, style = StitchType.labelMd.copy(fontWeight = FontWeight.Bold, fontSize = 11.sp))
                        }
                    }

                    Spacer(modifier = Modifier.height(6.dp))

                    val borderColLocal = MaterialTheme.colorScheme.outline.copy(alpha = 0.3f)

                    options.forEach { option ->
                        BoldOptionCard(
                            isActive = option.isActive,
                            cardBg = MaterialTheme.colorScheme.surface,
                            borderCol = borderColLocal
                        ) {
                            Icon(
                                Icons.Default.DragIndicator,
                                contentDescription = null,
                                tint = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.3f)
                            )

                            Spacer(modifier = Modifier.width(6.dp))

                            Box(
                                modifier = Modifier
                                    .size(28.dp)
                                    .clip(CircleShape)
                                    .background(parseHexColor(option.hexColor))
                                    .border(1.dp, Color.Gray.copy(alpha = 0.35f), CircleShape)
                            )

                            Spacer(modifier = Modifier.width(10.dp))

                            Column(modifier = Modifier.weight(1f)) {
                                Text(
                                    text = option.nama,
                                    style = StitchType.bodyMd.copy(
                                        fontSize = 13.sp,
                                        fontWeight = FontWeight.Bold,
                                        textDecoration = if (!option.isActive)
                                            TextDecoration.LineThrough
                                        else null,
                                        color = if (option.isActive)
                                            MaterialTheme.colorScheme.onSurface
                                        else
                                            MaterialTheme.colorScheme.onSurface.copy(alpha = 0.5f)
                                    )
                                )
                                Text(
                                    text = if (!option.isActive)
                                        "Dinonaktifkan • Tidak muncul di invoice baru"
                                    else
                                        "${option.description} • Hex ${option.hexColor}",
                                    style = StitchType.labelSm.copy(
                                        fontSize = 9.sp,
                                        color = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.55f)
                                    )
                                )
                            }

                            Switch(
                                checked = option.isActive,
                                onCheckedChange = { checked ->
                                    SettingsOptions.setColorActive(context, option.id, checked)
                                    onChanged()
                                },
                                colors = SwitchDefaults.colors(
                                    checkedThumbColor = Color.White,
                                    checkedTrackColor = ApexRed
                                )
                            )

                            var showMenu by remember { mutableStateOf(false) }
                            Box {
                                IconButton(onClick = { showMenu = true }, modifier = Modifier.size(32.dp)) {
                                    Icon(
                                        Icons.Default.MoreVert,
                                        contentDescription = "Menu",
                                        tint = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.6f)
                                    )
                                }
                                DropdownMenu(expanded = showMenu, onDismissRequest = { showMenu = false }) {
                                    if (option.id.startsWith("custom_")) {
                                        DropdownMenuItem(
                                            text = { Text("Hapus", color = ApexRed) },
                                            onClick = {
                                                SettingsOptions.deleteColorOption(context, option.id)
                                                onChanged()
                                                showMenu = false
                                            }
                                        )
                                    } else {
                                        DropdownMenuItem(
                                            text = { Text("Tidak ada aksi") },
                                            onClick = { showMenu = false },
                                            enabled = false
                                        )
                                    }
                                }
                            }
                        }
                    }

                    Spacer(modifier = Modifier.height(4.dp))

                    Surface(
                        shape = RoundedCornerShape(StitchRadius.card),
                        color = ApexRedContainer.copy(alpha = 0.35f)
                    ) {
                        Row(
                            modifier = Modifier.padding(12.dp),
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Icon(
                                Icons.Default.Palette,
                                contentDescription = null,
                                tint = ApexRed,
                                modifier = Modifier.size(16.dp)
                            )
                            Spacer(modifier = Modifier.width(8.dp))
                            Text(
                                text = "Total Formula Warna: ${options.size} Entri",
                                style = StitchType.labelMd.copy(
                                    fontSize = 11.sp,
                                    fontWeight = FontWeight.Bold,
                                    color = ApexRed
                                )
                            )
                        }
                    }

                    Spacer(modifier = Modifier.height(12.dp))

                    Button(
                        onClick = { showAdd = true },
                        modifier = Modifier
                            .fillMaxWidth()
                            .heightIn(min = 48.dp),
                        shape = RoundedCornerShape(StitchRadius.button),
                        colors = ButtonDefaults.buttonColors(containerColor = ApexRed)
                    ) {
                        Icon(Icons.Default.Add, contentDescription = null, modifier = Modifier.size(16.dp))
                        Spacer(modifier = Modifier.width(5.dp))
                        Text("Tambah Warna Baru", color = Color.White, style = StitchType.labelMd.copy(fontWeight = FontWeight.Bold))
                    }

                    Spacer(modifier = Modifier.height(24.dp))
                }
            }
        }
    }

    if (showAdd) {
        AddColorDialog(
            context = context,
            onDismiss = { showAdd = false },
            onSaved = { showAdd = false; onChanged() }
        )
    }
}

// =================================================================
// ADD COLOR
// =================================================================

@Composable
private fun AddColorDialog(
    context: android.content.Context,
    onDismiss: () -> Unit,
    onSaved: () -> Unit
) {
    var name by remember { mutableStateOf("") }
    var hex by remember { mutableStateOf("#9CA3AF") }
    var description by remember { mutableStateOf("") }

    AlertDialog(
        onDismissRequest = onDismiss,
        shape = RoundedCornerShape(StitchRadius.card),
        title = { Text("Tambah Warna Baru", style = StitchType.headlineSm.copy(fontSize = 16.sp)) },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                OutlinedTextField(
                    value = name,
                    onValueChange = { name = it },
                    label = { Text("Nama Warna", style = StitchType.bodySm) },
                    textStyle = StitchType.bodyMd,
                    shape = RoundedCornerShape(StitchRadius.button),
                    modifier = Modifier.fillMaxWidth(),
                    singleLine = true,
                    colors = OutlinedTextFieldDefaults.colors(focusedBorderColor = ApexRed)
                )

                OutlinedTextField(
                    value = hex,
                    onValueChange = { hex = it.uppercase() },
                    label = { Text("Kode HEX", style = StitchType.bodySm) },
                    // Kode HEX adalah data serial → JetBrains Mono
                    textStyle = StitchType.labelLg,
                    shape = RoundedCornerShape(StitchRadius.button),
                    modifier = Modifier.fillMaxWidth(),
                    singleLine = true,
                    colors = OutlinedTextFieldDefaults.colors(focusedBorderColor = ApexRed)
                )

                Row(verticalAlignment = Alignment.CenterVertically) {
                    Box(
                        modifier = Modifier
                            .size(32.dp)
                            .clip(CircleShape)
                            .background(parseHexColor(hex))
                            .border(1.dp, Color.Gray, CircleShape)
                    )
                    Spacer(modifier = Modifier.width(8.dp))
                    Text("Preview Warna", style = StitchType.bodySm.copy(fontSize = 10.sp))
                }

                OutlinedTextField(
                    value = description,
                    onValueChange = { description = it },
                    label = { Text("Deskripsi", style = StitchType.bodySm) },
                    textStyle = StitchType.bodyMd,
                    shape = RoundedCornerShape(StitchRadius.button),
                    modifier = Modifier.fillMaxWidth(),
                    maxLines = 2,
                    colors = OutlinedTextFieldDefaults.colors(focusedBorderColor = ApexRed)
                )
            }
        },
        confirmButton = {
            Button(
                onClick = {
                    if (name.isNotBlank() && isValidHex(hex)) {
                        SettingsOptions.addColorOption(context, name, hex, description)
                        onSaved()
                    }
                },
                enabled = name.isNotBlank() && isValidHex(hex),
                shape = RoundedCornerShape(StitchRadius.button),
                colors = ButtonDefaults.buttonColors(containerColor = ApexRed)
            ) {
                Text("Tambah", color = Color.White, style = StitchType.labelMd.copy(fontWeight = FontWeight.Bold))
            }
        },
        dismissButton = {
            TextButton(onClick = onDismiss) { Text("Batal", style = StitchType.bodyMd) }
        }
    )
}

// =================================================================
// COLOR UTILS
// =================================================================

private fun parseHexColor(value: String): Color {
    return try {
        Color(android.graphics.Color.parseColor(if (value.startsWith("#")) value else "#$value"))
    } catch (_: Exception) {
        Color.Gray
    }
}

private fun isValidHex(value: String): Boolean {
    return try {
        android.graphics.Color.parseColor(if (value.startsWith("#")) value else "#$value")
        true
    } catch (_: Exception) {
        false
    }
}