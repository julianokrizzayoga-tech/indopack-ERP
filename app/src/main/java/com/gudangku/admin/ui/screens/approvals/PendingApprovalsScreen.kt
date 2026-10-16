package com.gudangku.admin.ui.screens.approvals

import android.app.Application
import android.widget.Toast
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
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
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.AndroidViewModel
import androidx.lifecycle.viewModelScope
import androidx.lifecycle.viewmodel.compose.viewModel
import androidx.navigation.NavController
import com.gudangku.admin.GudangKuApp
import com.gudangku.admin.data.local.entities.CashflowTransactionEntity
import com.gudangku.admin.data.local.entities.InvoiceEntity
import com.gudangku.admin.ui.theme.*
import com.gudangku.admin.utils.Formatters
import kotlinx.coroutines.flow.*
import kotlinx.coroutines.launch

class PendingApprovalsViewModel(application: Application) : AndroidViewModel(application) {
    private val repo = (application as GudangKuApp).repository

    val pendingCashflows: StateFlow<List<CashflowTransactionEntity>> =
        repo.getPendingApprovalTransactionsFlow()
            .stateIn(viewModelScope, SharingStarted.WhileSubscribed(5000), emptyList())

    val pendingInvoices: StateFlow<List<InvoiceEntity>> =
        repo.getPendingApprovalInvoicesFlow()
            .stateIn(viewModelScope, SharingStarted.WhileSubscribed(5000), emptyList())

    val companyProfile = repo.getCompanyProfileFlow()
        .stateIn(viewModelScope, SharingStarted.WhileSubscribed(5000), null)

    fun approveCashflow(id: String, onDone: () -> Unit) {
        if (!com.gudangku.admin.auth.FirebaseAuthManager.isOwner()) return // hanya Owner yang boleh memutuskan
        viewModelScope.launch {
            repo.approveCashflow(id)
            onDone()
        }
    }

    fun rejectCashflow(id: String, alasan: String?, onDone: () -> Unit) {
        if (!com.gudangku.admin.auth.FirebaseAuthManager.isOwner()) return // hanya Owner yang boleh memutuskan
        viewModelScope.launch {
            repo.rejectCashflow(id, alasan)
            onDone()
        }
    }

    suspend fun alasanPerluApproval(invoiceId: String): List<String> = repo.alasanPerluApproval(invoiceId)

    fun approveInvoice(id: String, onDone: () -> Unit) {
        if (!com.gudangku.admin.auth.FirebaseAuthManager.isOwner()) return // hanya Owner yang boleh memutuskan
        viewModelScope.launch {
            repo.approveInvoice(id)
            onDone()
        }
    }

    fun rejectInvoice(id: String, alasan: String?, onDone: () -> Unit) {
        if (!com.gudangku.admin.auth.FirebaseAuthManager.isOwner()) return // hanya Owner yang boleh memutuskan
        viewModelScope.launch {
            repo.rejectInvoice(id, alasan)
            onDone()
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun PendingApprovalsScreen(
    navController: NavController? = null,
    viewModel: PendingApprovalsViewModel = viewModel()
) {
    val context = LocalContext.current
    val isDark = MaterialTheme.colorScheme.background.red < 0.5f

    val bgPage = MaterialTheme.colorScheme.background
    val cardBg = if (isDark) CardDark else Color.White
    val subCardBg = if (isDark) CardDarkElevated else SurfaceContainerLow
    val borderCol = if (isDark) BorderDark else BorderLight
    val textPrimary = MaterialTheme.colorScheme.onBackground
    val textSecondary = if (isDark) TextSecondary else TextSecondaryLight

    val pendingCashflows by viewModel.pendingCashflows.collectAsState()
    val pendingInvoices by viewModel.pendingInvoices.collectAsState()
    val companyProfile by viewModel.companyProfile.collectAsState()

    val thresholdPengeluaran = companyProfile?.thresholdApprovalNominal ?: 1_000_000.0
    val thresholdDiskon = companyProfile?.thresholdApprovalDiskonPersen ?: 15.0
    val isOwner = remember { com.gudangku.admin.auth.FirebaseAuthManager.isOwner() }

    var selectedTab by remember { mutableIntStateOf(0) } // 0: Semua, 1: Pengeluaran Kas, 2: Invoice Diskon

    val totalPending = pendingCashflows.size + pendingInvoices.size

    // Reject Dialog State
    var showRejectDialog by remember { mutableStateOf(false) }
    var rejectItemType by remember { mutableStateOf("") } // "CASHFLOW" or "INVOICE"
    var rejectItemId by remember { mutableStateOf("") }
    var rejectItemTitle by remember { mutableStateOf("") }
    var rejectReason by remember { mutableStateOf("") }

    Scaffold(
        topBar = {
            TopAppBar(
                title = {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Text(
                            text = "Persetujuan Tertunda",
                            fontWeight = FontWeight.Bold,
                            fontSize = 17.sp,
                            color = textPrimary
                        )
                        if (totalPending > 0) {
                            Spacer(modifier = Modifier.width(8.dp))
                            Surface(
                                shape = RoundedCornerShape(12.dp),
                                color = ApexRed
                            ) {
                                Text(
                                    text = "$totalPending",
                                    fontSize = 11.sp,
                                    fontWeight = FontWeight.Bold,
                                    color = Color.White,
                                    modifier = Modifier.padding(horizontal = 7.dp, vertical = 2.dp)
                                )
                            }
                        }
                    }
                },
                navigationIcon = {
                    if (navController != null) {
                        IconButton(onClick = { navController.popBackStack() }) {
                            Icon(Icons.AutoMirrored.Filled.ArrowBack, contentDescription = "Kembali", tint = textPrimary)
                        }
                    }
                },
                colors = TopAppBarDefaults.topAppBarColors(containerColor = cardBg)
            )
        }
    ) { padding ->
        Column(
            modifier = Modifier
                .fillMaxSize()
                .background(bgPage)
                .padding(padding)
        ) {
            // Tab Selector Chips
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = 16.dp, vertical = 10.dp),
                horizontalArrangement = Arrangement.spacedBy(8.dp)
            ) {
                FilterChip(
                    selected = selectedTab == 0,
                    onClick = { selectedTab = 0 },
                    label = { Text("Semua ($totalPending)", fontSize = 11.sp, fontWeight = FontWeight.SemiBold) },
                    shape = RoundedCornerShape(8.dp),
                    colors = FilterChipDefaults.filterChipColors(
                        selectedContainerColor = ApexRed,
                        selectedLabelColor = Color.White
                    )
                )
                FilterChip(
                    selected = selectedTab == 1,
                    onClick = { selectedTab = 1 },
                    label = { Text("Pengeluaran Kas (${pendingCashflows.size})", fontSize = 11.sp, fontWeight = FontWeight.SemiBold) },
                    shape = RoundedCornerShape(8.dp),
                    colors = FilterChipDefaults.filterChipColors(
                        selectedContainerColor = ApexRed,
                        selectedLabelColor = Color.White
                    )
                )
                FilterChip(
                    selected = selectedTab == 2,
                    onClick = { selectedTab = 2 },
                    label = { Text("Invoice (${pendingInvoices.size})", fontSize = 11.sp, fontWeight = FontWeight.SemiBold) },
                    shape = RoundedCornerShape(8.dp),
                    colors = FilterChipDefaults.filterChipColors(
                        selectedContainerColor = ApexRed,
                        selectedLabelColor = Color.White
                    )
                )
            }

            // Information Policy Box
            Surface(
                color = subCardBg,
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = 16.dp, vertical = 4.dp),
                shape = RoundedCornerShape(10.dp),
                border = androidx.compose.foundation.BorderStroke(1.dp, borderCol)
            ) {
                Row(
                    modifier = Modifier.padding(10.dp),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Icon(Icons.Default.Info, contentDescription = null, tint = ApexRed, modifier = Modifier.size(16.dp))
                    Spacer(modifier = Modifier.width(8.dp))
                    Text(
                        text = (if (isOwner) "" else "Hanya Owner yang bisa menyetujui atau menolak. ") +
                            "Ambang batas: Pengeluaran >= ${Formatters.formatRupiah(thresholdPengeluaran)} • Diskon >= ${thresholdDiskon.toInt()}%. Transaksi belum disetujui tidak masuk laporan.",
                        fontSize = 11.sp,
                        color = textSecondary
                    )
                }
            }

            Spacer(modifier = Modifier.height(6.dp))

            // Main List
            val showCashflow = selectedTab == 0 || selectedTab == 1
            val showInvoices = selectedTab == 0 || selectedTab == 2

            val isEmpty = (showCashflow && pendingCashflows.isEmpty()) && (showInvoices && pendingInvoices.isEmpty()) ||
                    (!showCashflow && showInvoices && pendingInvoices.isEmpty()) ||
                    (showCashflow && !showInvoices && pendingCashflows.isEmpty())

            if (isEmpty) {
                Box(
                    modifier = Modifier
                        .fillMaxSize()
                        .padding(24.dp),
                    contentAlignment = Alignment.Center
                ) {
                    Card(
                        colors = CardDefaults.cardColors(containerColor = cardBg),
                        shape = RoundedCornerShape(14.dp),
                        border = androidx.compose.foundation.BorderStroke(1.dp, borderCol),
                        modifier = Modifier.fillMaxWidth()
                    ) {
                        Column(
                            modifier = Modifier
                                .fillMaxWidth()
                                .padding(30.dp),
                            horizontalAlignment = Alignment.CenterHorizontally
                        ) {
                            Box(
                                modifier = Modifier
                                    .size(52.dp)
                                    .background(Color(0xFFDCFCE7), CircleShape),
                                contentAlignment = Alignment.Center
                            ) {
                                Icon(Icons.Default.CheckCircle, contentDescription = null, tint = Color(0xFF16A34A), modifier = Modifier.size(30.dp))
                            }
                            Spacer(modifier = Modifier.height(14.dp))
                            Text(
                                text = "Semua Persetujuan Tuntas",
                                fontWeight = FontWeight.Bold,
                                fontSize = 15.sp,
                                color = textPrimary
                            )
                            Spacer(modifier = Modifier.height(4.dp))
                            Text(
                                text = "Tidak ada transaksi pengeluaran atau invoice diskon yang sedang menunggu persetujuan.",
                                fontSize = 11.sp,
                                color = textSecondary,
                                textAlign = androidx.compose.ui.text.style.TextAlign.Center
                            )
                        }
                    }
                }
            } else {
                LazyColumn(
                    modifier = Modifier
                        .fillMaxSize()
                        .padding(horizontal = 16.dp),
                    verticalArrangement = Arrangement.spacedBy(10.dp),
                    contentPadding = PaddingValues(top = 6.dp, bottom = 40.dp)
                ) {
                    if (showCashflow) {
                        items(pendingCashflows, key = { it.id }) { cf ->
                            Card(
                                colors = CardDefaults.cardColors(containerColor = cardBg),
                                shape = RoundedCornerShape(14.dp),
                                border = androidx.compose.foundation.BorderStroke(1.dp, borderCol),
                                modifier = Modifier.fillMaxWidth()
                            ) {
                                Column(modifier = Modifier.padding(14.dp)) {
                                    Row(
                                        modifier = Modifier.fillMaxWidth(),
                                        horizontalArrangement = Arrangement.SpaceBetween,
                                        verticalAlignment = Alignment.CenterVertically
                                    ) {
                                        Row(verticalAlignment = Alignment.CenterVertically) {
                                            Surface(
                                                shape = RoundedCornerShape(6.dp),
                                                color = ApexRedContainer
                                            ) {
                                                Text(
                                                    text = "PENGELUARAN KAS",
                                                    fontSize = 9.sp,
                                                    fontWeight = FontWeight.Bold,
                                                    color = ApexRedDark,
                                                    modifier = Modifier.padding(horizontal = 6.dp, vertical = 2.dp)
                                                )
                                            }
                                            Spacer(modifier = Modifier.width(6.dp))
                                            Text(cf.kategori, fontSize = 11.sp, fontWeight = FontWeight.Medium, color = textSecondary)
                                        }
                                        Text(cf.tanggal, fontSize = 10.sp, color = textSecondary)
                                    }

                                    Spacer(modifier = Modifier.height(8.dp))
                                    Text(
                                        text = cf.keterangan.ifBlank { "Pengeluaran Kas" },
                                        fontWeight = FontWeight.Bold,
                                        fontSize = 14.sp,
                                        color = textPrimary
                                    )
                                    Spacer(modifier = Modifier.height(2.dp))
                                    Text(
                                        text = Formatters.formatRupiah(cf.nominal),
                                        fontSize = 16.sp,
                                        fontWeight = FontWeight.Bold,
                                        color = ApexRed
                                    )

                                    // Reason banner
                                    Spacer(modifier = Modifier.height(8.dp))
                                    Surface(
                                        color = Color(0xFFFEF3C7),
                                        shape = RoundedCornerShape(8.dp),
                                        border = androidx.compose.foundation.BorderStroke(1.dp, Color(0xFFF59E0B)),
                                        modifier = Modifier.fillMaxWidth()
                                    ) {
                                        Row(
                                            modifier = Modifier.padding(8.dp),
                                            verticalAlignment = Alignment.CenterVertically
                                        ) {
                                            Icon(Icons.Default.Warning, contentDescription = null, tint = Color(0xFFB45309), modifier = Modifier.size(15.dp))
                                            Spacer(modifier = Modifier.width(6.dp))
                                            Text(
                                                text = "Nominal (${Formatters.formatRupiah(cf.nominal)}) >= Batas Pengeluaran (${Formatters.formatRupiah(thresholdPengeluaran)})",
                                                fontSize = 10.sp,
                                                color = Color(0xFF78350F),
                                                fontWeight = FontWeight.SemiBold
                                            )
                                        }
                                    }

                                    Spacer(modifier = Modifier.height(12.dp))

                                    // Action buttons
                                    Row(
                                        modifier = Modifier.fillMaxWidth(),
                                        horizontalArrangement = Arrangement.spacedBy(8.dp)
                                    ) {
                                        OutlinedButton(
                                            onClick = {
                                                rejectItemType = "CASHFLOW"
                                                rejectItemId = cf.id
                                                rejectItemTitle = "Pengeluaran ${Formatters.formatRupiah(cf.nominal)}"
                                                rejectReason = ""
                                                showRejectDialog = true
                                            },
                                            enabled = isOwner,
                                            modifier = Modifier.weight(1f),
                                            shape = RoundedCornerShape(8.dp),
                                            border = androidx.compose.foundation.BorderStroke(1.dp, Color(0xFFDC2626)),
                                            colors = ButtonDefaults.outlinedButtonColors(contentColor = Color(0xFFDC2626))
                                        ) {
                                            Icon(Icons.Default.Close, contentDescription = null, modifier = Modifier.size(14.dp))
                                            Spacer(modifier = Modifier.width(4.dp))
                                            Text("Tolak", fontSize = 11.sp, fontWeight = FontWeight.Bold)
                                        }

                                        Button(
                                            onClick = {
                                                viewModel.approveCashflow(cf.id) {
                                                    Toast.makeText(context, "Pengeluaran kas disetujui!", Toast.LENGTH_SHORT).show()
                                                }
                                            },
                                            enabled = isOwner,
                                            modifier = Modifier.weight(1f),
                                            shape = RoundedCornerShape(8.dp),
                                            colors = ButtonDefaults.buttonColors(containerColor = Color(0xFF16A34A))
                                        ) {
                                            Icon(Icons.Default.Check, contentDescription = null, modifier = Modifier.size(14.dp))
                                            Spacer(modifier = Modifier.width(4.dp))
                                            Text("Setujui", fontSize = 11.sp, fontWeight = FontWeight.Bold)
                                        }
                                    }
                                }
                            }
                        }
                    }

                    if (showInvoices) {
                        items(pendingInvoices, key = { it.id }) { inv ->
                            Card(
                                colors = CardDefaults.cardColors(containerColor = cardBg),
                                shape = RoundedCornerShape(14.dp),
                                border = androidx.compose.foundation.BorderStroke(1.dp, borderCol),
                                modifier = Modifier.fillMaxWidth()
                            ) {
                                Column(modifier = Modifier.padding(14.dp)) {
                                    Row(
                                        modifier = Modifier.fillMaxWidth(),
                                        horizontalArrangement = Arrangement.SpaceBetween,
                                        verticalAlignment = Alignment.CenterVertically
                                    ) {
                                        Row(verticalAlignment = Alignment.CenterVertically) {
                                            Surface(
                                                shape = RoundedCornerShape(6.dp),
                                                color = StitchTertiaryContainer
                                            ) {
                                                Text(
                                                    text = "INVOICE DISKON",
                                                    fontSize = 9.sp,
                                                    fontWeight = FontWeight.Bold,
                                                    color = StitchTertiary,
                                                    modifier = Modifier.padding(horizontal = 6.dp, vertical = 2.dp)
                                                )
                                            }
                                            Spacer(modifier = Modifier.width(6.dp))
                                            Text(inv.nomorInvoice, fontSize = 11.sp, fontWeight = FontWeight.Bold, color = textPrimary)
                                        }
                                        Text(inv.tanggal, fontSize = 10.sp, color = textSecondary)
                                    }

                                    Spacer(modifier = Modifier.height(8.dp))
                                    var alasanApproval by remember(inv.id) { mutableStateOf<List<String>>(emptyList()) }
                                    LaunchedEffect(inv.id) { alasanApproval = viewModel.alasanPerluApproval(inv.id) }
                                    Text(
                                        text = "Subtotal: ${Formatters.formatRupiah(inv.subtotal)}",
                                        fontSize = 12.sp,
                                        color = textSecondary
                                    )
                                    Row(
                                        modifier = Modifier.fillMaxWidth(),
                                        horizontalArrangement = Arrangement.SpaceBetween,
                                        verticalAlignment = Alignment.CenterVertically
                                    ) {
                                        Text(
                                            text = "Diskon: ${inv.diskonPersen}% (${Formatters.formatRupiah(inv.diskonNominal)})",
                                            fontSize = 12.sp,
                                            fontWeight = FontWeight.Bold,
                                            color = ApexRed
                                        )
                                        Text(
                                            text = "Total: ${Formatters.formatRupiah(inv.totalAkhir)}",
                                            fontSize = 15.sp,
                                            fontWeight = FontWeight.Bold,
                                            color = textPrimary
                                        )
                                    }

                                    // Reason banner
                                    Spacer(modifier = Modifier.height(8.dp))
                                    Surface(
                                        color = Color(0xFFFEF3C7),
                                        shape = RoundedCornerShape(8.dp),
                                        border = androidx.compose.foundation.BorderStroke(1.dp, Color(0xFFF59E0B)),
                                        modifier = Modifier.fillMaxWidth()
                                    ) {
                                        Row(
                                            modifier = Modifier.padding(8.dp),
                                            verticalAlignment = Alignment.CenterVertically
                                        ) {
                                            Icon(Icons.Default.Warning, contentDescription = null, tint = Color(0xFFB45309), modifier = Modifier.size(15.dp))
                                            Spacer(modifier = Modifier.width(6.dp))
                                            Text(
                                                text = alasanApproval.ifEmpty { listOf("Menunggu persetujuan Owner") }.joinToString("\n"),
                                                fontSize = 10.sp,
                                                color = Color(0xFF78350F),
                                                fontWeight = FontWeight.SemiBold
                                            )
                                        }
                                    }

                                    Spacer(modifier = Modifier.height(12.dp))

                                    // Action buttons
                                    Row(
                                        modifier = Modifier.fillMaxWidth(),
                                        horizontalArrangement = Arrangement.spacedBy(8.dp)
                                    ) {
                                        OutlinedButton(
                                            onClick = {
                                                rejectItemType = "INVOICE"
                                                rejectItemId = inv.id
                                                rejectItemTitle = "Invoice ${inv.nomorInvoice}"
                                                rejectReason = ""
                                                showRejectDialog = true
                                            },
                                            enabled = isOwner,
                                            modifier = Modifier.weight(1f),
                                            shape = RoundedCornerShape(8.dp),
                                            border = androidx.compose.foundation.BorderStroke(1.dp, Color(0xFFDC2626)),
                                            colors = ButtonDefaults.outlinedButtonColors(contentColor = Color(0xFFDC2626))
                                        ) {
                                            Icon(Icons.Default.Close, contentDescription = null, modifier = Modifier.size(14.dp))
                                            Spacer(modifier = Modifier.width(4.dp))
                                            Text("Tolak", fontSize = 11.sp, fontWeight = FontWeight.Bold)
                                        }

                                        Button(
                                            onClick = {
                                                viewModel.approveInvoice(inv.id) {
                                                    Toast.makeText(context, "Invoice ${inv.nomorInvoice} disetujui!", Toast.LENGTH_SHORT).show()
                                                }
                                            },
                                            enabled = isOwner,
                                            modifier = Modifier.weight(1f),
                                            shape = RoundedCornerShape(8.dp),
                                            colors = ButtonDefaults.buttonColors(containerColor = Color(0xFF16A34A))
                                        ) {
                                            Icon(Icons.Default.Check, contentDescription = null, modifier = Modifier.size(14.dp))
                                            Spacer(modifier = Modifier.width(4.dp))
                                            Text("Setujui", fontSize = 11.sp, fontWeight = FontWeight.Bold)
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    if (showRejectDialog) {
        AlertDialog(
            onDismissRequest = { showRejectDialog = false },
            title = {
                Text(
                    text = "Tolak Persetujuan",
                    fontWeight = FontWeight.Bold,
                    fontSize = 16.sp
                )
            },
            text = {
                Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    Text(
                        text = "Konfirmasi penolakan untuk $rejectItemTitle. Masukkan alasan penolakan (opsional, teks bebas):",
                        fontSize = 12.sp,
                        color = textSecondary
                    )
                    OutlinedTextField(
                        value = rejectReason,
                        onValueChange = { rejectReason = it },
                        placeholder = { Text("Contoh: Diskon terlalu besar tanpa instruksi owner") },
                        modifier = Modifier.fillMaxWidth(),
                        singleLine = false,
                        maxLines = 3
                    )
                }
            },
            confirmButton = {
                Button(
                    onClick = {
                        val alasan = rejectReason.trim().ifEmpty { null }
                        if (rejectItemType == "CASHFLOW") {
                            viewModel.rejectCashflow(rejectItemId, alasan) {
                                showRejectDialog = false
                                Toast.makeText(context, "Transaksi ditolak.", Toast.LENGTH_SHORT).show()
                            }
                        } else {
                            viewModel.rejectInvoice(rejectItemId, alasan) {
                                showRejectDialog = false
                                Toast.makeText(context, "Invoice ditolak.", Toast.LENGTH_SHORT).show()
                            }
                        }
                    },
                    colors = ButtonDefaults.buttonColors(containerColor = Color(0xFFDC2626))
                ) {
                    Text("Tolak")
                }
            },
            dismissButton = {
                TextButton(onClick = { showRejectDialog = false }) {
                    Text("Batal")
                }
            }
        )
    }
}
