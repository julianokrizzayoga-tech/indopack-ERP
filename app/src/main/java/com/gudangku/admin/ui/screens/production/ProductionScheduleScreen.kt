package com.gudangku.admin.ui.screens.production

import android.Manifest
import android.net.Uri
import android.os.Build
import android.widget.Toast
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.PickVisualMediaRequest
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.verticalScroll
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import androidx.lifecycle.viewmodel.compose.viewModel
import androidx.navigation.NavController
import coil.compose.AsyncImage
import coil.compose.SubcomposeAsyncImage
import kotlinx.coroutines.launch
import com.gudangku.admin.data.local.entities.ProductEntity
import com.gudangku.admin.data.local.entities.ProductionTaskEntity
import com.gudangku.admin.ui.navigation.Screen
import com.gudangku.admin.ui.theme.*
import com.gudangku.admin.utils.Formatters

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun ProductionScheduleScreen(
    navController: NavController,
    viewModel: ProductionViewModel = viewModel()
) {
    val context = LocalContext.current
    val isDark = MaterialTheme.colorScheme.background.red < 0.5f

    val bgPage = MaterialTheme.colorScheme.background
    val cardBg = if (isDark) CardDark else Color.White
    val subCardBg = if (isDark) CardDarkElevated else SurfaceContainerLow
    val borderCol = if (isDark) BorderDark else BorderLight
    val textPrimary = MaterialTheme.colorScheme.onBackground
    val textSecondary = if (isDark) TextSecondary else TextSecondaryLight
    val textTertiary = if (isDark) TextTertiary else TextTertiaryLight

    val allTasks by viewModel.allTasks.collectAsState()
    val runningTasks by viewModel.runningTasks.collectAsState()
    val completedTasksToday by viewModel.completedTasksToday.collectAsState()
    val filteredCompletedTasks by viewModel.filteredCompletedTasks.collectAsState()
    val completedTimeFilter by viewModel.completedTimeFilter.collectAsState()
    val completedOperatorFilter by viewModel.completedOperatorFilter.collectAsState()
    val completedOperators by viewModel.completedOperators.collectAsState()
    val searchQuery by viewModel.searchQuery.collectAsState()
    val statusFilter by viewModel.statusFilter.collectAsState()
    val urgencyFilter by viewModel.urgencyFilter.collectAsState()
    val hideCompleted by viewModel.hideCompleted.collectAsState()
    val companyProfile by viewModel.companyProfile.collectAsState()
    val products by viewModel.products.collectAsState()
    val maxCapacity = companyProfile?.kapasitasProduksiPerHari?.let { if (it > 100) 5 else it } ?: 5

    var showCreateDialog by remember { mutableStateOf(false) }
    var selectedTaskForDetail by remember { mutableStateOf<ProductionTaskEntity?>(null) }
    var taskToStart by remember { mutableStateOf<ProductionTaskEntity?>(null) }
    var taskToCompleteWithPhoto by remember { mutableStateOf<ProductionTaskEntity?>(null) }
    var previewFullPhotoUrl by remember { mutableStateOf<String?>(null) }

    // Warning confirmation dialog states (Exceeding Daily Capacity)
    var showCapacityWarningDialog by remember { mutableStateOf(false) }
    var warningDate by remember { mutableStateOf("") }
    var warningActiveCount by remember { mutableIntStateOf(0) }
    var pendingWarningAction by remember { mutableStateOf<(() -> Unit)?>(null) }
    var showKapasitasDialog by remember { mutableStateOf(false) }
    var taskToDelete by remember { mutableStateOf<ProductionTaskEntity?>(null) }

    val taskList = remember(allTasks, searchQuery, statusFilter, urgencyFilter, hideCompleted) {
        viewModel.getSortedAndFilteredTasks(allTasks)
    }

    Scaffold(
        topBar = {
            Surface(color = cardBg, shadowElevation = 0.dp) {
                Column {
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .padding(horizontal = 16.dp, vertical = 12.dp),
                        horizontalArrangement = Arrangement.SpaceBetween,
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Row(
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(10.dp)
                        ) {
                            Box(
                                modifier = Modifier
                                    .size(36.dp)
                                    .clip(RoundedCornerShape(10.dp))
                                    .background(ApexRed),
                                contentAlignment = Alignment.Center
                            ) {
                                Icon(
                                    imageVector = Icons.Default.PrecisionManufacturing,
                                    contentDescription = null,
                                    tint = Color.White,
                                    modifier = Modifier.size(20.dp)
                                )
                            }
                            Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
                                Text(
                                    text = "Jadwal Produksi",
                                    fontWeight = FontWeight.Bold,
                                    fontSize = 15.sp,
                                    color = textPrimary
                                )
                                Text(
                                    text = "Antrean Pengerjaan & Make-to-Order IndoPack",
                                    fontSize = 11.sp,
                                    color = textSecondary
                                )
                            }
                        }
                    }
                    HorizontalDivider(color = borderCol, thickness = 1.dp)
                }
            }
        },
        floatingActionButton = {
            FloatingActionButton(
                onClick = { showCreateDialog = true },
                containerColor = ApexRed,
                contentColor = Color.White,
                shape = RoundedCornerShape(16.dp)
            ) {
                Row(modifier = Modifier.padding(horizontal = 16.dp), verticalAlignment = Alignment.CenterVertically) {
                    Icon(Icons.Default.Add, contentDescription = null)
                    Spacer(modifier = Modifier.width(8.dp))
                    Text("Task Baru", fontWeight = FontWeight.SemiBold, fontSize = 13.sp)
                }
            }
        }
    ) { padding ->
        LazyColumn(
            modifier = Modifier
                .fillMaxSize()
                .background(bgPage)
                .padding(padding)
                .padding(horizontal = 16.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp),
            contentPadding = PaddingValues(top = 12.dp, bottom = 80.dp)
        ) {

            // 1.2 ORDER SEDANG BERJALAN (Sederhana, Rapi & Tenang)
            if (runningTasks.isNotEmpty()) {
                item(key = "persistent_running_tasks_banner") {
                    Card(
                        colors = CardDefaults.cardColors(containerColor = subCardBg),
                        shape = RoundedCornerShape(12.dp),
                        border = androidx.compose.foundation.BorderStroke(1.dp, borderCol),
                        modifier = Modifier.fillMaxWidth()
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
                                Row(verticalAlignment = Alignment.CenterVertically) {
                                    Icon(
                                        imageVector = Icons.Default.PrecisionManufacturing,
                                        contentDescription = null,
                                        tint = ApexRed,
                                        modifier = Modifier.size(16.dp)
                                    )
                                    Spacer(modifier = Modifier.width(6.dp))
                                    Text(
                                        text = "Sedang Dikerjakan Operator",
                                        fontWeight = FontWeight.Bold,
                                        fontSize = 12.sp,
                                        color = textPrimary
                                    )
                                }
                                Surface(
                                    shape = RoundedCornerShape(6.dp),
                                    color = ApexRedContainer
                                ) {
                                    Text(
                                        text = "${runningTasks.size} Order Aktif",
                                        fontSize = 10.sp,
                                        fontWeight = FontWeight.Bold,
                                        color = ApexRedDark,
                                        modifier = Modifier.padding(horizontal = 8.dp, vertical = 3.dp)
                                    )
                                }
                            }

                            runningTasks.forEach { rTask ->
                                Surface(
                                    shape = RoundedCornerShape(8.dp),
                                    color = cardBg,
                                    border = androidx.compose.foundation.BorderStroke(0.8.dp, borderCol),
                                    modifier = Modifier.fillMaxWidth()
                                ) {
                                    Row(
                                        modifier = Modifier
                                            .fillMaxWidth()
                                            .padding(10.dp),
                                        horizontalArrangement = Arrangement.SpaceBetween,
                                        verticalAlignment = Alignment.CenterVertically
                                    ) {
                                        Column(modifier = Modifier.weight(1f).padding(end = 8.dp)) {
                                            Row(verticalAlignment = Alignment.CenterVertically) {
                                                Text(
                                                    text = rTask.nomorTask,
                                                    fontWeight = FontWeight.Bold,
                                                    fontSize = 11.sp,
                                                    color = ApexRed
                                                )
                                                Spacer(modifier = Modifier.width(6.dp))
                                                Text(
                                                    text = "(${Formatters.formatDuration(rTask.mulaiTimestamp)})",
                                                    fontSize = 10.sp,
                                                    color = textSecondary
                                                )
                                            }
                                            Spacer(modifier = Modifier.height(2.dp))
                                            Text(
                                                text = rTask.namaBarang,
                                                fontWeight = FontWeight.SemiBold,
                                                fontSize = 12.sp,
                                                color = textPrimary,
                                                maxLines = 1,
                                                overflow = TextOverflow.Ellipsis
                                            )
                                            Text(
                                                text = "Target: ${Formatters.formatNumber(rTask.qtyTarget)} PCS • Op: ${rTask.operator ?: "-"}",
                                                fontSize = 10.sp,
                                                color = textSecondary
                                            )
                                        }

                                        Button(
                                            onClick = { taskToCompleteWithPhoto = rTask },
                                            colors = ButtonDefaults.buttonColors(containerColor = StitchTertiary),
                                            shape = RoundedCornerShape(8.dp),
                                            contentPadding = PaddingValues(horizontal = 12.dp, vertical = 0.dp),
                                            modifier = Modifier.height(34.dp)
                                        ) {
                                            Icon(Icons.Default.CheckCircle, contentDescription = null, modifier = Modifier.size(13.dp))
                                            Spacer(modifier = Modifier.width(4.dp))
                                            Text("Selesai", fontSize = 11.sp, fontWeight = FontWeight.Bold)
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // 1.5 Kapasitas Harian Produksi (Batas Slot Harian - Simetris & Anti-Dempet)
            item {
                val todayStr = Formatters.getCurrentDateStr()
                val todayActiveCount = viewModel.getActiveTaskCountForDate(todayStr)
                val capacityRatio = (todayActiveCount.toFloat() / maxCapacity.toFloat()).coerceIn(0f, 1f)
                val isNearFull: Boolean = todayActiveCount >= (maxCapacity - 1).coerceAtLeast(1)
                val isFull: Boolean = todayActiveCount >= maxCapacity
                val sisaSlot = (maxCapacity - todayActiveCount).coerceAtLeast(0)

                Card(
                    colors = CardDefaults.cardColors(containerColor = cardBg),
                    shape = RoundedCornerShape(12.dp),
                    border = androidx.compose.foundation.BorderStroke(1.dp, if (isNearFull) ApexRed.copy(alpha = 0.6f) else borderCol),
                    modifier = Modifier.fillMaxWidth()
                ) {
                    Column(modifier = Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            horizontalArrangement = Arrangement.SpaceBetween,
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Row(
                                verticalAlignment = Alignment.CenterVertically,
                                modifier = Modifier
                                    .weight(1f)
                                    .padding(end = 8.dp)
                            ) {
                                Box(
                                    modifier = Modifier
                                        .size(32.dp)
                                        .clip(RoundedCornerShape(8.dp))
                                        .background(if (isNearFull) ApexRedContainer else StitchTertiaryContainer),
                                    contentAlignment = Alignment.Center
                                ) {
                                    Icon(
                                        Icons.Default.PrecisionManufacturing,
                                        contentDescription = null,
                                        tint = if (isNearFull) ApexRedDark else StitchTertiaryDark,
                                        modifier = Modifier.size(16.dp)
                                    )
                                }
                                Spacer(modifier = Modifier.width(10.dp))
                                Column {
                                    Text(
                                        text = "Kapasitas Produksi Harian",
                                        fontSize = 12.sp,
                                        fontWeight = FontWeight.Bold,
                                        color = textPrimary,
                                        maxLines = 1,
                                        overflow = TextOverflow.Ellipsis
                                    )
                                    Text(
                                        text = if (isFull) "Kuota hari ini penuh" else "$sisaSlot slot tersisa hari ini",
                                        fontSize = 10.sp,
                                        color = if (isFull) ApexRedDark else textSecondary,
                                        maxLines = 1
                                    )
                                }
                            }

                            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                                Surface(
                                    shape = RoundedCornerShape(8.dp),
                                    color = if (isNearFull) ApexRedContainer else StitchTertiaryContainer,
                                    modifier = Modifier.height(28.dp)
                                ) {
                                    Box(
                                        modifier = Modifier.padding(horizontal = 8.dp),
                                        contentAlignment = Alignment.Center
                                    ) {
                                        Text(
                                            text = if (isFull) "PENUH ($todayActiveCount/$maxCapacity)" else "$todayActiveCount / $maxCapacity Slot",
                                            fontSize = 10.sp,
                                            fontWeight = FontWeight.Bold,
                                            color = if (isNearFull) ApexRedDark else StitchTertiaryDark,
                                            maxLines = 1
                                        )
                                    }
                                }

                                Surface(
                                    shape = RoundedCornerShape(8.dp),
                                    color = subCardBg,
                                    border = androidx.compose.foundation.BorderStroke(1.dp, borderCol),
                                    modifier = Modifier
                                        .height(28.dp)
                                        .clickable { showKapasitasDialog = true }
                                ) {
                                    Row(
                                        modifier = Modifier.padding(horizontal = 8.dp),
                                        verticalAlignment = Alignment.CenterVertically
                                    ) {
                                        Icon(Icons.Default.Tune, contentDescription = null, tint = ApexRed, modifier = Modifier.size(12.dp))
                                        Spacer(modifier = Modifier.width(4.dp))
                                        Text("Atur", fontSize = 10.sp, fontWeight = FontWeight.Bold, color = ApexRed, maxLines = 1)
                                    }
                                }
                            }
                        }

                        LinearProgressIndicator(
                            progress = { capacityRatio },
                            modifier = Modifier
                                .fillMaxWidth()
                                .height(6.dp)
                                .clip(CircleShape),
                            color = if (isNearFull) ApexRed else StitchTertiary,
                            trackColor = subCardBg
                        )
                    }
                }
            }

            // 2. Search Bar
            item {
                OutlinedTextField(
                    value = searchQuery,
                    onValueChange = { viewModel.setSearchQuery(it) },
                    modifier = Modifier.fillMaxWidth(),
                    placeholder = { Text("Cari task produksi, SKU, atau no. PO...", fontSize = 13.sp, color = textSecondary) },
                    leadingIcon = { Icon(Icons.Default.Search, contentDescription = null, tint = textSecondary) },
                    trailingIcon = {
                        if (searchQuery.isNotEmpty()) {
                            IconButton(onClick = { viewModel.setSearchQuery("") }) {
                                Icon(Icons.Default.Close, contentDescription = "Clear")
                            }
                        }
                    },
                    shape = RoundedCornerShape(12.dp),
                    colors = OutlinedTextFieldDefaults.colors(
                        focusedBorderColor = ApexRed,
                        unfocusedBorderColor = borderCol,
                        focusedContainerColor = cardBg,
                        unfocusedContainerColor = cardBg
                    ),
                    singleLine = true
                )
            }

            // 3. Status Filter Segmented & Urgency Chips
            item {
                Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    // Status Horizontal Scroll
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .horizontalScroll(rememberScrollState()),
                        horizontalArrangement = Arrangement.spacedBy(6.dp)
                    ) {
                        listOf("Semua", "Menunggu", "Proses", "Terkendala", "Selesai").forEach { st ->
                            val isSel = statusFilter == st
                            FilterChip(
                                selected = isSel,
                                onClick = { viewModel.setStatusFilter(st) },
                                label = { Text(st, fontSize = 11.sp) },
                                shape = RoundedCornerShape(8.dp),
                                colors = FilterChipDefaults.filterChipColors(
                                    selectedContainerColor = ApexRed,
                                    selectedLabelColor = Color.White
                                )
                            )
                        }
                    }

                    // Urgency Filter Chips
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .horizontalScroll(rememberScrollState()),
                        horizontalArrangement = Arrangement.spacedBy(6.dp),
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Text("Urgensi:", fontSize = 11.sp, fontWeight = FontWeight.Bold, color = textSecondary)
                        listOf("Urgent" to Color(0xFFBA1A1A), "Tinggi" to Color(0xFFFC6451), "Sedang" to Color(0xFF58413F), "Rendah" to Color(0xFF005321)).forEach { (urg, col) ->
                            val isSel = urgencyFilter == urg
                            FilterChip(
                                selected = isSel,
                                onClick = { viewModel.setUrgencyFilter(if (isSel) null else urg) },
                                label = {
                                    Row(verticalAlignment = Alignment.CenterVertically) {
                                        Box(modifier = Modifier.size(6.dp).background(col, CircleShape))
                                        Spacer(modifier = Modifier.width(4.dp))
                                        Text(urg, fontSize = 11.sp)
                                    }
                                },
                                shape = RoundedCornerShape(8.dp)
                            )
                        }
                    }
                }
            }

            // 4. List Tasks Grouped by Deadline Date
            if (taskList.isEmpty()) {
                item {
                    Card(
                        colors = CardDefaults.cardColors(containerColor = cardBg),
                        shape = RoundedCornerShape(12.dp),
                        modifier = Modifier
                            .fillMaxWidth()
                            .padding(vertical = 30.dp)
                    ) {
                        Column(
                            modifier = Modifier
                                .fillMaxWidth()
                                .padding(24.dp),
                            horizontalAlignment = Alignment.CenterHorizontally
                        ) {
                            Icon(Icons.Default.PrecisionManufacturing, contentDescription = null, tint = textSecondary, modifier = Modifier.size(44.dp))
                            Spacer(modifier = Modifier.height(10.dp))
                            Text("Tidak ada antrean task produksi", fontWeight = FontWeight.Bold, fontSize = 14.sp, color = textPrimary)
                            Text("Task akan muncul otomatis dari defisit invoice atau input manual", fontSize = 11.sp, color = textSecondary)
                        }
                    }
                }
            } else {
                val groupedTasks = taskList.groupBy { viewModel.normalizeDate(it.deadlineTanggal).ifBlank { "Tanpa Deadline" } }
                groupedTasks.forEach { (tanggal, tasksInDate) ->
                    val activeInDate = viewModel.getActiveTaskCountForDate(tanggal)
                    val isFull = activeInDate >= maxCapacity

                    item(key = "header_$tanggal") {
                        Surface(
                            color = subCardBg,
                            shape = RoundedCornerShape(10.dp),
                            border = androidx.compose.foundation.BorderStroke(1.dp, if (isFull) ApexRed.copy(alpha = 0.5f) else borderCol),
                            modifier = Modifier
                                .fillMaxWidth()
                                .padding(top = 8.dp, bottom = 4.dp)
                        ) {
                            Row(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .padding(horizontal = 12.dp, vertical = 8.dp),
                                horizontalArrangement = Arrangement.SpaceBetween,
                                verticalAlignment = Alignment.CenterVertically
                            ) {
                                Row(verticalAlignment = Alignment.CenterVertically) {
                                    Icon(
                                        imageVector = Icons.Default.DateRange,
                                        contentDescription = null,
                                        tint = if (isFull) ApexRed else StitchTertiaryDark,
                                        modifier = Modifier.size(15.dp)
                                    )
                                    Spacer(modifier = Modifier.width(8.dp))
                                    val displayDate = if (tanggal != "Tanpa Deadline") Formatters.formatDateIndo(tanggal) else "Tanpa Tanggal Target"
                                    Text(
                                        text = "Deadline: $displayDate",
                                        fontWeight = FontWeight.Bold,
                                        fontSize = 13.sp,
                                        color = textPrimary
                                    )
                                }

                                Row(
                                    verticalAlignment = Alignment.CenterVertically,
                                    horizontalArrangement = Arrangement.spacedBy(6.dp)
                                ) {
                                    Surface(
                                        shape = RoundedCornerShape(6.dp),
                                        color = if (isFull) ApexRedContainer else Color(0xFFDCFCE7)
                                    ) {
                                        Text(
                                            text = "$activeInDate / $maxCapacity slot",
                                            fontSize = 11.sp,
                                            fontWeight = FontWeight.Bold,
                                            color = if (isFull) ApexRedDark else Color(0xFF065F46),
                                            modifier = Modifier.padding(horizontal = 8.dp, vertical = 2.dp)
                                        )
                                    }

                                    if (isFull) {
                                        Surface(
                                            shape = RoundedCornerShape(6.dp),
                                            color = ApexRed
                                        ) {
                                            Row(
                                                modifier = Modifier.padding(horizontal = 6.dp, vertical = 2.dp),
                                                verticalAlignment = Alignment.CenterVertically
                                            ) {
                                                Icon(Icons.Default.Warning, contentDescription = null, tint = Color.White, modifier = Modifier.size(10.dp))
                                                Spacer(modifier = Modifier.width(3.dp))
                                                Text(
                                                    text = "PENUH",
                                                    fontSize = 10.sp,
                                                    fontWeight = FontWeight.Bold,
                                                    color = Color.White
                                                )
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    val sortedTasksInDate = if (tasksInDate.any { it.orderIndex > 0 }) {
                        tasksInDate.sortedBy { it.orderIndex }
                    } else {
                        tasksInDate
                    }

                    itemsIndexed(sortedTasksInDate, key = { _, it -> it.id }) { idx, task ->
                        ProductionTaskCard(
                            task = task,
                            cardBg = cardBg,
                            subCardBg = subCardBg,
                            borderCol = borderCol,
                            textPrimary = textPrimary,
                            textSecondary = textSecondary,
                            canMoveUp = idx > 0,
                            canMoveDown = idx < sortedTasksInDate.size - 1,
                            onCardClick = { selectedTaskForDetail = task },
                            onMoveUp = {
                                if (idx > 0) {
                                    val currentList = sortedTasksInDate.toMutableList()
                                    val temp = currentList[idx]
                                    currentList[idx] = currentList[idx - 1]
                                    currentList[idx - 1] = temp
                                    viewModel.reorderTasks(currentList)
                                }
                            },
                            onMoveDown = {
                                if (idx < sortedTasksInDate.size - 1) {
                                    val currentList = sortedTasksInDate.toMutableList()
                                    val temp = currentList[idx]
                                    currentList[idx] = currentList[idx + 1]
                                    currentList[idx + 1] = temp
                                    viewModel.reorderTasks(currentList)
                                }
                            },
                            onStatusChange = { newSt, alasan -> viewModel.updateTaskStatus(task.id, newSt, alasan) },
                            onUrgencyChange = { newUrg -> viewModel.updateTaskUrgency(task.id, newUrg) },
                            onReschedule = { newDate, newTime ->
                                val countInTarget = viewModel.getActiveTaskCountForDate(newDate)
                                if (newDate != task.deadlineTanggal && countInTarget >= maxCapacity) {
                                    warningDate = newDate
                                    warningActiveCount = countInTarget
                                    pendingWarningAction = {
                                        viewModel.updateTaskDeadline(task.id, newDate, newTime)
                                        Toast.makeText(context, "Jadwal task berhasil diubah ke $newDate", Toast.LENGTH_SHORT).show()
                                    }
                                    showCapacityWarningDialog = true
                                } else {
                                    viewModel.updateTaskDeadline(task.id, newDate, newTime)
                                    Toast.makeText(context, "Jadwal task berhasil diubah ke $newDate", Toast.LENGTH_SHORT).show()
                                }
                            },
                            onNavigateInvoice = { invId ->
                                try {
                                    navController.navigate(Screen.OrderDetail.createRoute(invId))
                                } catch (e: Exception) {
                                    Toast.makeText(context, "Gagal membuka faktur: ${e.message}", Toast.LENGTH_SHORT).show()
                                }
                            },
                            onRequestCompleteWithPhoto = { taskToCompleteWithPhoto = it },
                            onPreviewPhoto = { previewFullPhotoUrl = it },
                            onStartTask = { taskToStart = it },
                            onDeleteTask = { taskToDelete = task }
                        )
                    }
                }
            }

            // 5. RIWAYAT TASK SELESAI DENGAN FILTER PERIODE & OPERATOR
            item(key = "header_riwayat_selesai") {
                Spacer(modifier = Modifier.height(18.dp))
                Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.SpaceBetween,
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Surface(
                                shape = CircleShape,
                                color = Color(0xFFDCFCE7),
                                modifier = Modifier.size(26.dp)
                            ) {
                                Box(contentAlignment = Alignment.Center) {
                                    Icon(
                                        imageVector = Icons.Default.CheckCircle,
                                        contentDescription = null,
                                        tint = Color(0xFF059669),
                                        modifier = Modifier.size(16.dp)
                                    )
                                }
                            }
                            Spacer(modifier = Modifier.width(8.dp))
                            Column {
                                Text(
                                    text = "Riwayat Produksi Selesai",
                                    fontWeight = FontWeight.Bold,
                                    fontSize = 14.sp,
                                    color = textPrimary
                                )
                                Text(
                                    text = "Arsip & kinerja pengerjaan operator",
                                    fontSize = 10.sp,
                                    color = textSecondary
                                )
                            }
                        }

                        Surface(
                            shape = RoundedCornerShape(12.dp),
                            color = Color(0xFFDCFCE7)
                        ) {
                            Text(
                                text = "${filteredCompletedTasks.size} Selesai",
                                fontSize = 11.sp,
                                fontWeight = FontWeight.Bold,
                                color = Color(0xFF065F46),
                                modifier = Modifier.padding(horizontal = 8.dp, vertical = 3.dp)
                            )
                        }
                    }

                    // Filter Waktu Riwayat Selesai
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .horizontalScroll(rememberScrollState()),
                        horizontalArrangement = Arrangement.spacedBy(6.dp)
                    ) {
                        listOf("Hari Ini", "7 Hari Terakhir", "Bulan Ini", "Semua").forEach { tf ->
                            val isSel = completedTimeFilter == tf
                            FilterChip(
                                selected = isSel,
                                onClick = { viewModel.setCompletedTimeFilter(tf) },
                                label = { Text(tf, fontSize = 11.sp) },
                                shape = RoundedCornerShape(8.dp),
                                colors = FilterChipDefaults.filterChipColors(
                                    selectedContainerColor = Color(0xFF059669),
                                    selectedLabelColor = Color.White
                                )
                            )
                        }
                    }

                    // Filter Operator (Jika ada operator yang terdaftar)
                    if (completedOperators.isNotEmpty()) {
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .horizontalScroll(rememberScrollState()),
                            horizontalArrangement = Arrangement.spacedBy(6.dp),
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Text("Operator:", fontSize = 11.sp, fontWeight = FontWeight.Bold, color = textSecondary)
                            FilterChip(
                                selected = completedOperatorFilter == null,
                                onClick = { viewModel.setCompletedOperatorFilter(null) },
                                label = { Text("Semua", fontSize = 10.sp) },
                                shape = RoundedCornerShape(8.dp),
                                colors = FilterChipDefaults.filterChipColors(
                                    selectedContainerColor = StitchTertiaryDark,
                                    selectedLabelColor = Color.White
                                )
                            )
                            completedOperators.forEach { opName ->
                                val isSel = completedOperatorFilter == opName
                                FilterChip(
                                    selected = isSel,
                                    onClick = { viewModel.setCompletedOperatorFilter(if (isSel) null else opName) },
                                    label = { Text(opName, fontSize = 10.sp) },
                                    shape = RoundedCornerShape(8.dp),
                                    colors = FilterChipDefaults.filterChipColors(
                                        selectedContainerColor = StitchTertiaryDark,
                                        selectedLabelColor = Color.White
                                    )
                                )
                            }
                        }
                    }
                }
            }

            if (filteredCompletedTasks.isEmpty()) {
                item(key = "empty_completed_tasks") {
                    Card(
                        colors = CardDefaults.cardColors(containerColor = cardBg),
                        shape = RoundedCornerShape(12.dp),
                        border = androidx.compose.foundation.BorderStroke(1.dp, borderCol),
                        modifier = Modifier.fillMaxWidth()
                    ) {
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .padding(16.dp),
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.Center
                        ) {
                            Icon(Icons.Default.Schedule, contentDescription = null, tint = textSecondary, modifier = Modifier.size(16.dp))
                            Spacer(modifier = Modifier.width(8.dp))
                            val opLabel = if (completedOperatorFilter != null) " oleh ${completedOperatorFilter}" else ""
                            Text(
                                text = "Tidak ada riwayat produksi selesai ($completedTimeFilter$opLabel)",
                                fontSize = 11.sp,
                                color = textSecondary
                            )
                        }
                    }
                }
            } else {
                item(key = "summary_completed_tasks") {
                    val totalPcs = filteredCompletedTasks.sumOf { it.qtyTarget }
                    Surface(
                        shape = RoundedCornerShape(10.dp),
                        color = Color(0xFFDCFCE7).copy(alpha = 0.5f),
                        border = androidx.compose.foundation.BorderStroke(1.dp, Color(0xFF86EFAC)),
                        modifier = Modifier.fillMaxWidth()
                    ) {
                        Row(
                            modifier = Modifier.padding(horizontal = 12.dp, vertical = 8.dp),
                            horizontalArrangement = Arrangement.SpaceBetween,
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            val opLabel = if (completedOperatorFilter != null) " (${completedOperatorFilter})" else ""
                            Text(
                                text = "Total Output Sablon [$completedTimeFilter$opLabel]:",
                                fontSize = 11.sp,
                                fontWeight = FontWeight.Medium,
                                color = Color(0xFF065F46)
                            )
                            Text(
                                text = "${Formatters.formatNumber(totalPcs)} PCS",
                                fontSize = 12.sp,
                                fontWeight = FontWeight.Bold,
                                color = Color(0xFF047857)
                            )
                        }
                    }
                }

                items(filteredCompletedTasks, key = { "completed_${it.id}" }) { compTask ->
                    CompletedTaskTodayCard(
                        task = compTask,
                        cardBg = cardBg,
                        subCardBg = subCardBg,
                        borderCol = borderCol,
                        textPrimary = textPrimary,
                        textSecondary = textSecondary,
                        onPreviewPhoto = { previewFullPhotoUrl = it },
                        onCardClick = { selectedTaskForDetail = compTask }
                    )
                }
            }
        }
    }

    if (showCreateDialog) {
        CreateManualTaskDialog(
            products = products,
            onDismiss = { showCreateDialog = false },
            onSave = { kode, nama, qty, tgl, jam, urg, cat, op ->
                showCreateDialog = false
                viewModel.createManualTask(
                    kodeBarang = kode,
                    namaBarang = nama,
                    qty = qty,
                    deadlineTanggal = tgl,
                    deadlineJam = jam,
                    urgency = urg,
                    catatan = cat,
                    operator = op,
                    onSuccess = {
                        viewModel.setSearchQuery("")
                        viewModel.setStatusFilter("Semua")
                        viewModel.setUrgencyFilter(null)
                        val activeInDate = viewModel.getActiveTaskCountForDate(tgl)
                        if (activeInDate > maxCapacity) {
                            Toast.makeText(context, "Task berhasil disimpan! (Perhatian: melebihi kapasitas $maxCapacity slot)", Toast.LENGTH_LONG).show()
                        } else {
                            Toast.makeText(context, "Task Produksi Berhasil Ditambahkan!", Toast.LENGTH_SHORT).show()
                        }
                        com.gudangku.admin.utils.IndopackAlertWorker.triggerImmediateCheck(context)
                    },
                    onError = { err ->
                        Toast.makeText(context, "Gagal simpan task: $err", Toast.LENGTH_LONG).show()
                    }
                )
            }
        )
    }

    if (selectedTaskForDetail != null) {
        TaskDetailDialog(
            task = selectedTaskForDetail!!,
            onDismiss = { selectedTaskForDetail = null },
            onStatusChange = { newSt, catatan ->
                viewModel.updateTaskStatus(selectedTaskForDetail!!.id, newSt, catatan)
                selectedTaskForDetail = null
            },
            onDelete = {
                viewModel.deleteTask(selectedTaskForDetail!!.id)
                selectedTaskForDetail = null
            },
            onNavigateToInvoice = { invId ->
                selectedTaskForDetail = null
                try {
                    navController.navigate(Screen.OrderDetail.createRoute(invId))
                } catch (e: Exception) {
                    Toast.makeText(context, "Gagal membuka faktur: ${e.message}", Toast.LENGTH_SHORT).show()
                }
            },
            onRequestCompleteWithPhoto = {
                taskToCompleteWithPhoto = it
                selectedTaskForDetail = null
            },
            onPreviewPhoto = {
                previewFullPhotoUrl = it
            }
        )
    }

    if (taskToStart != null) {
        val startTask = taskToStart!!
        var operatorInput by remember(startTask) { mutableStateOf(startTask.operator ?: "") }

        Dialog(
            onDismissRequest = { taskToStart = null },
            properties = androidx.compose.ui.window.DialogProperties(usePlatformDefaultWidth = false)
        ) {
            Surface(
                shape = RoundedCornerShape(20.dp),
                color = cardBg,
                border = androidx.compose.foundation.BorderStroke(1.dp, borderCol),
                modifier = Modifier
                    .fillMaxWidth(0.92f)
                    .wrapContentHeight(),
                shadowElevation = 8.dp
            ) {
                Column(
                    modifier = Modifier.padding(20.dp),
                    verticalArrangement = Arrangement.spacedBy(14.dp)
                ) {
                    // Header Row
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.SpaceBetween,
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Surface(
                                shape = RoundedCornerShape(12.dp),
                                color = ApexRedContainer,
                                modifier = Modifier.size(40.dp)
                            ) {
                                Box(contentAlignment = Alignment.Center) {
                                    Icon(
                                        imageVector = Icons.Default.PlayArrow,
                                        contentDescription = null,
                                        tint = ApexRed,
                                        modifier = Modifier.size(24.dp)
                                    )
                                }
                            }
                            Spacer(modifier = Modifier.width(12.dp))
                            Column {
                                Text(
                                    text = "Mulai Pengerjaan",
                                    fontWeight = FontWeight.Bold,
                                    fontSize = 16.sp,
                                    color = textPrimary
                                )
                                Text(
                                    text = "Aktifkan order & catat operator",
                                    fontSize = 11.sp,
                                    color = textSecondary
                                )
                            }
                        }

                        IconButton(
                            onClick = { taskToStart = null },
                            modifier = Modifier.size(32.dp)
                        ) {
                            Icon(Icons.Default.Close, contentDescription = "Tutup", tint = textSecondary)
                        }
                    }

                    HorizontalDivider(color = borderCol.copy(alpha = 0.6f))

                    // Detail Order Box
                    Surface(
                        shape = RoundedCornerShape(12.dp),
                        color = subCardBg,
                        border = androidx.compose.foundation.BorderStroke(1.dp, borderCol)
                    ) {
                        Column(
                            modifier = Modifier
                                .fillMaxWidth()
                                .padding(12.dp),
                            verticalArrangement = Arrangement.spacedBy(4.dp)
                        ) {
                            Text(
                                text = startTask.namaBarang,
                                fontWeight = FontWeight.Bold,
                                fontSize = 14.sp,
                                color = textPrimary
                            )
                            Row(
                                modifier = Modifier.fillMaxWidth(),
                                horizontalArrangement = Arrangement.SpaceBetween,
                                verticalAlignment = Alignment.CenterVertically
                            ) {
                                Surface(
                                    shape = RoundedCornerShape(6.dp),
                                    color = ApexRedContainer
                                ) {
                                    Text(
                                        text = "Target: ${Formatters.formatNumber(startTask.qtyTarget)} PCS",
                                        fontSize = 11.sp,
                                        fontWeight = FontWeight.Bold,
                                        color = ApexRedDark,
                                        modifier = Modifier.padding(horizontal = 8.dp, vertical = 2.dp)
                                    )
                                }
                                Text(
                                    text = "No. ${startTask.nomorTask}",
                                    fontSize = 11.sp,
                                    color = textSecondary
                                )
                            }
                        }
                    }

                    // Input Operator
                    Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                        Text(
                            text = "Penanggung Jawab / Operator:",
                            fontSize = 12.sp,
                            fontWeight = FontWeight.SemiBold,
                            color = textPrimary
                        )
                        OutlinedTextField(
                            value = operatorInput,
                            onValueChange = { operatorInput = it },
                            placeholder = { Text("Nama operator (contoh: Budi / Tim Mesin 1)", fontSize = 12.sp, color = textSecondary) },
                            leadingIcon = {
                                Icon(Icons.Default.Person, contentDescription = null, tint = ApexRed, modifier = Modifier.size(18.dp))
                            },
                            modifier = Modifier.fillMaxWidth(),
                            singleLine = true,
                            shape = RoundedCornerShape(10.dp),
                            colors = OutlinedTextFieldDefaults.colors(
                                focusedBorderColor = ApexRed,
                                unfocusedBorderColor = borderCol,
                                focusedContainerColor = subCardBg,
                                unfocusedContainerColor = subCardBg
                            )
                        )

                        // Quick Suggestion Chips
                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            horizontalArrangement = Arrangement.spacedBy(6.dp)
                        ) {
                            listOf("Operator 1", "Operator 2", "Tim Sablon").forEach { chipName ->
                                Surface(
                                    shape = RoundedCornerShape(6.dp),
                                    color = subCardBg,
                                    border = androidx.compose.foundation.BorderStroke(1.dp, borderCol),
                                    modifier = Modifier.clickable { operatorInput = chipName }
                                ) {
                                    Text(
                                        text = chipName,
                                        fontSize = 10.sp,
                                        color = textSecondary,
                                        modifier = Modifier.padding(horizontal = 8.dp, vertical = 4.dp)
                                    )
                                }
                            }
                        }
                    }

                    Spacer(modifier = Modifier.height(2.dp))

                    // Action Buttons (Simetris & Ergonomis)
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.spacedBy(8.dp)
                    ) {
                        OutlinedButton(
                            onClick = { taskToStart = null },
                            shape = RoundedCornerShape(10.dp),
                            modifier = Modifier
                                .weight(1f)
                                .height(42.dp)
                        ) {
                            Text("Batal", fontSize = 12.sp, color = textPrimary)
                        }

                        Button(
                            onClick = {
                                val opName = operatorInput.trim().ifBlank { "Operator" }
                                viewModel.startTask(startTask.id, opName)
                                com.gudangku.admin.utils.IndopackAlertWorker.notifyTaskStarted(
                                    context,
                                    startTask.namaBarang,
                                    opName,
                                    startTask.qtyTarget
                                )
                                Toast.makeText(context, "Pesanan ${startTask.nomorTask} dalam progres pengerjaan!", Toast.LENGTH_LONG).show()
                                taskToStart = null
                            },
                            colors = ButtonDefaults.buttonColors(containerColor = ApexRed),
                            shape = RoundedCornerShape(10.dp),
                            modifier = Modifier
                                .weight(1.3f)
                                .height(42.dp)
                        ) {
                            Icon(Icons.Default.PlayArrow, contentDescription = null, modifier = Modifier.size(18.dp))
                            Spacer(modifier = Modifier.width(4.dp))
                            Text("Mulai Sekarang", fontWeight = FontWeight.Bold, fontSize = 12.sp)
                        }
                    }
                }
            }
        }
    }

    if (taskToCompleteWithPhoto != null) {
        CompleteTaskPhotoDialog(
            task = taskToCompleteWithPhoto!!,
            onDismiss = { taskToCompleteWithPhoto = null },
            onConfirm = { photoUrl, qtyReject, hasilQc ->
                val currentTask = taskToCompleteWithPhoto!!
                viewModel.updateTaskStatus(currentTask.id, "Selesai", null, photoUrl, qtyReject, hasilQc)
                com.gudangku.admin.utils.IndopackAlertWorker.notifyTaskCompleted(context, currentTask.namaBarang, currentTask.qtyTarget)
                Toast.makeText(context, "Task selesai & bukti terverifikasi!", Toast.LENGTH_SHORT).show()
                taskToCompleteWithPhoto = null
            }
        )
    }

    if (previewFullPhotoUrl != null) {
        Dialog(
            onDismissRequest = { previewFullPhotoUrl = null },
            properties = androidx.compose.ui.window.DialogProperties(usePlatformDefaultWidth = false)
        ) {
            Box(
                modifier = Modifier
                    .fillMaxSize()
                    .background(Color.Black.copy(alpha = 0.94f))
            ) {
                Column(
                    modifier = Modifier
                        .fillMaxSize()
                        .padding(16.dp)
                ) {
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .padding(top = 16.dp),
                        horizontalArrangement = Arrangement.SpaceBetween,
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Icon(Icons.Default.Verified, contentDescription = null, tint = StitchTertiaryDark, modifier = Modifier.size(20.dp))
                            Spacer(modifier = Modifier.width(8.dp))
                            Text("Bukti Hasil Produksi", color = Color.White, fontWeight = FontWeight.Bold, fontSize = 16.sp)
                        }
                        IconButton(onClick = { previewFullPhotoUrl = null }) {
                            Icon(Icons.Default.Close, contentDescription = "Tutup", tint = Color.White)
                        }
                    }
                    Box(
                        modifier = Modifier
                            .weight(1f)
                            .fillMaxWidth(),
                        contentAlignment = Alignment.Center
                    ) {
                        val resolvedModel = remember(previewFullPhotoUrl) { com.gudangku.admin.ui.components.resolveImageModel(previewFullPhotoUrl) }
                        SubcomposeAsyncImage(
                            model = resolvedModel,
                            contentDescription = "Bukti Foto Selesai",
                            modifier = Modifier
                                .fillMaxWidth()
                                .clip(RoundedCornerShape(12.dp)),
                            contentScale = ContentScale.Fit,
                            loading = {
                                Box(modifier = Modifier.fillMaxWidth().height(250.dp), contentAlignment = Alignment.Center) {
                                    CircularProgressIndicator(color = Color.White)
                                }
                            },
                            error = {
                                Column(
                                    modifier = Modifier
                                        .fillMaxWidth()
                                        .padding(24.dp),
                                    horizontalAlignment = Alignment.CenterHorizontally,
                                    verticalArrangement = Arrangement.Center
                                ) {
                                    Icon(Icons.Default.BrokenImage, contentDescription = null, tint = Color.LightGray, modifier = Modifier.size(48.dp))
                                    Spacer(modifier = Modifier.height(10.dp))
                                    Text("Gambar tidak dapat dimuat", color = Color.White, fontWeight = FontWeight.Bold, fontSize = 14.sp)
                                    Spacer(modifier = Modifier.height(4.dp))
                                    Text("File gambar lokal tidak ditemukan (mungkin terhapus saat instal ulang atau ganti perangkat).", color = Color.LightGray, fontSize = 12.sp, textAlign = androidx.compose.ui.text.style.TextAlign.Center)
                                }
                            }
                        )
                    }
                }
            }
        }
    }

    if (showCapacityWarningDialog) {
        AlertDialog(
            onDismissRequest = {
                showCapacityWarningDialog = false
                pendingWarningAction = null
            },
            icon = { Icon(Icons.Default.Warning, contentDescription = null, tint = ApexRed, modifier = Modifier.size(28.dp)) },
            title = { Text("Peringatan Kapasitas Harian", fontWeight = FontWeight.Bold, fontSize = 16.sp) },
            text = {
                Text(
                    text = "Tanggal $warningDate sudah $warningActiveCount/$maxCapacity slot terisi. Tambah task ke tanggal ini akan melebihi kapasitas harian. Lanjutkan?",
                    fontSize = 13.sp,
                    color = MaterialTheme.colorScheme.onSurface
                )
            },
            confirmButton = {
                Button(
                    onClick = {
                        showCapacityWarningDialog = false
                        pendingWarningAction?.invoke()
                        pendingWarningAction = null
                    },
                    colors = ButtonDefaults.buttonColors(containerColor = ApexRed)
                ) {
                    Text("Tetap Lanjutkan", fontWeight = FontWeight.Bold)
                }
            },
            dismissButton = {
                OutlinedButton(
                    onClick = {
                        showCapacityWarningDialog = false
                        pendingWarningAction = null
                        showCreateDialog = true
                    }
                ) {
                    Text("Pilih Tanggal Lain")
                }
            }
        )
    }

    if (taskToDelete != null) {
        val targetTask = taskToDelete!!
        Dialog(
            onDismissRequest = { taskToDelete = null },
            properties = androidx.compose.ui.window.DialogProperties(usePlatformDefaultWidth = false)
        ) {
            Card(
                modifier = Modifier
                    .fillMaxWidth(0.90f)
                    .padding(16.dp),
                shape = RoundedCornerShape(16.dp),
                colors = CardDefaults.cardColors(containerColor = cardBg),
                border = androidx.compose.foundation.BorderStroke(1.dp, borderCol),
                elevation = CardDefaults.cardElevation(defaultElevation = 6.dp)
            ) {
                Column(
                    modifier = Modifier.padding(20.dp),
                    horizontalAlignment = Alignment.CenterHorizontally
                ) {
                    Box(
                        modifier = Modifier
                            .size(48.dp)
                            .clip(CircleShape)
                            .background(Color(0xFFFFDAD6)),
                        contentAlignment = Alignment.Center
                    ) {
                        Icon(
                            imageVector = Icons.Default.DeleteOutline,
                            contentDescription = null,
                            tint = ApexRed,
                            modifier = Modifier.size(26.dp)
                        )
                    }
                    Spacer(modifier = Modifier.height(14.dp))
                    Text(
                        text = "Hapus Antrean Produksi?",
                        fontSize = 17.sp,
                        fontWeight = FontWeight.Bold,
                        color = textPrimary,
                        textAlign = androidx.compose.ui.text.style.TextAlign.Center
                    )
                    Spacer(modifier = Modifier.height(6.dp))
                    Text(
                        text = "Apakah Anda yakin ingin menghapus SPK ini dari antrean jadwal pabrik? Tindakan ini tidak dapat dibatalkan.",
                        fontSize = 12.sp,
                        color = textSecondary,
                        textAlign = androidx.compose.ui.text.style.TextAlign.Center,
                        lineHeight = 16.sp
                    )

                    Spacer(modifier = Modifier.height(16.dp))

                    Surface(
                        modifier = Modifier.fillMaxWidth(),
                        shape = RoundedCornerShape(10.dp),
                        color = subCardBg,
                        border = androidx.compose.foundation.BorderStroke(1.dp, borderCol)
                    ) {
                        Column(modifier = Modifier.padding(12.dp)) {
                            Row(
                                modifier = Modifier.fillMaxWidth(),
                                horizontalArrangement = Arrangement.SpaceBetween
                            ) {
                                Text(
                                    text = targetTask.nomorTask,
                                    fontSize = 11.sp,
                                    fontWeight = FontWeight.Bold,
                                    color = textTertiary
                                )
                                Text(
                                    text = targetTask.status,
                                    fontSize = 11.sp,
                                    fontWeight = FontWeight.Bold,
                                    color = when (targetTask.status.lowercase()) {
                                        "selesai" -> Color(0xFF065F46)
                                        "proses" -> Color(0xFF0284C7)
                                        "terkendala" -> Color(0xFFD97706)
                                        else -> Color(0xFF4B5563)
                                    }
                                )
                            }
                            Spacer(modifier = Modifier.height(4.dp))
                            Text(
                                text = targetTask.namaBarang,
                                fontSize = 13.sp,
                                fontWeight = FontWeight.Bold,
                                color = textPrimary
                            )
                            Spacer(modifier = Modifier.height(2.dp))
                            Text(
                                text = "Target: ${Formatters.formatNumber(targetTask.qtyTarget)} PCS  •  Operator: ${targetTask.operator ?: "Belum Ditugaskan"}",
                                fontSize = 11.sp,
                                color = textSecondary
                            )
                        }
                    }

                    Spacer(modifier = Modifier.height(20.dp))

                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.spacedBy(10.dp)
                    ) {
                        OutlinedButton(
                            onClick = { taskToDelete = null },
                            modifier = Modifier
                                .weight(1f)
                                .height(42.dp),
                            shape = RoundedCornerShape(10.dp),
                            border = androidx.compose.foundation.BorderStroke(1.dp, borderCol)
                        ) {
                            Text("Batal", fontSize = 13.sp, color = textPrimary, fontWeight = FontWeight.SemiBold)
                        }

                        Button(
                            onClick = {
                                val id = targetTask.id
                                taskToDelete = null
                                viewModel.deleteTask(id)
                                Toast.makeText(context, "Task ${targetTask.nomorTask} berhasil dihapus", Toast.LENGTH_SHORT).show()
                            },
                            modifier = Modifier
                                .weight(1.2f)
                                .height(42.dp),
                            colors = ButtonDefaults.buttonColors(containerColor = ApexRed),
                            shape = RoundedCornerShape(10.dp)
                        ) {
                            Icon(Icons.Default.Delete, contentDescription = null, modifier = Modifier.size(16.dp))
                            Spacer(modifier = Modifier.width(6.dp))
                            Text("Ya, Hapus", fontSize = 13.sp, fontWeight = FontWeight.Bold, color = Color.White)
                        }
                    }
                }
            }
        }
    }

    if (showKapasitasDialog) {
        var kapasitasCount by remember { mutableIntStateOf(maxCapacity) }
        AlertDialog(
            onDismissRequest = { showKapasitasDialog = false },
            icon = { Icon(Icons.Default.PrecisionManufacturing, contentDescription = null, tint = ApexRed, modifier = Modifier.size(28.dp)) },
            title = {
                Text("Atur Kapasitas Harian", fontWeight = FontWeight.Bold, fontSize = 17.sp)
            },
            text = {
                Column(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalAlignment = Alignment.CenterHorizontally,
                    verticalArrangement = Arrangement.spacedBy(14.dp)
                ) {
                    Text(
                        text = "Tentukan batas kuota slot pengerjaan sablon & make-to-order per hari untuk memantau kapasitas antrean.",
                        fontSize = 12.sp,
                        color = textSecondary,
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
                                Icon(Icons.Default.Remove, contentDescription = "Kurang", tint = if (kapasitasCount > 1) textPrimary else textSecondary.copy(alpha = 0.3f))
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
                                Text("Slot / Hari", fontSize = 11.sp, color = textSecondary)
                            }

                            IconButton(
                                onClick = { if (kapasitasCount < 100) kapasitasCount++ }
                            ) {
                                Icon(Icons.Default.Add, contentDescription = "Tambah", tint = textPrimary)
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
                                    color = if (isSel) Color.White else textPrimary,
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
                        viewModel.updateDailyCapacity(kapasitasCount) {
                            showKapasitasDialog = false
                            Toast.makeText(context, "Kapasitas harian diubah menjadi $kapasitasCount slot", Toast.LENGTH_SHORT).show()
                        }
                    },
                    colors = ButtonDefaults.buttonColors(containerColor = ApexRed)
                ) {
                    Text("Simpan", fontWeight = FontWeight.Bold)
                }
            },
            dismissButton = {
                TextButton(onClick = { showKapasitasDialog = false }) {
                    Text("Batal")
                }
            }
        )
    }
}

@Composable
fun ProductionTaskCard(
    task: ProductionTaskEntity,
    cardBg: Color,
    subCardBg: Color,
    borderCol: Color,
    textPrimary: Color,
    textSecondary: Color,
    canMoveUp: Boolean = false,
    canMoveDown: Boolean = false,
    onCardClick: () -> Unit = {},
    onMoveUp: () -> Unit = {},
    onMoveDown: () -> Unit = {},
    onStatusChange: (status: String, alasanKendala: String?) -> Unit,
    onUrgencyChange: (String) -> Unit,
    onReschedule: (newDate: String, newTime: String) -> Unit,
    onNavigateInvoice: (String) -> Unit,
    onRequestCompleteWithPhoto: (ProductionTaskEntity) -> Unit = {},
    onPreviewPhoto: (String) -> Unit = {},
    onStartTask: (ProductionTaskEntity) -> Unit = {},
    onDeleteTask: () -> Unit = {}
) {
    var expandedMenu by remember { mutableStateOf(false) }
    var urgencyMenuExpanded by remember { mutableStateOf(false) }
    var showKendalaDialog by remember { mutableStateOf(false) }
    var alasanInput by remember { mutableStateOf(task.alasanKendala ?: "") }
    var showRescheduleDialog by remember { mutableStateOf(false) }
    var isReasonExpanded by remember { mutableStateOf(false) }

    val isTerkendala = task.status.equals("Terkendala", ignoreCase = true)
    val urgencyColor = when (task.urgency.lowercase()) {
        "urgent" -> Color(0xFFBA1A1A)
        "tinggi" -> Color(0xFFFC6451)
        "sedang" -> Color(0xFF64748B)
        else -> Color(0xFF005321)
    }

    val statusColor = when {
        isTerkendala -> Color(0xFFB45309) // Amber 700
        task.status.equals("Proses", ignoreCase = true) -> Color(0xFF075985)
        task.status.equals("Selesai", ignoreCase = true) -> Color(0xFF065F46)
        else -> Color(0xFF92400E)
    }

    val statusBg = when {
        isTerkendala -> Color(0xFFFEF3C7) // Amber 100
        task.status.equals("Proses", ignoreCase = true) -> Color(0xFFE0F2FE)
        task.status.equals("Selesai", ignoreCase = true) -> Color(0xFFDCFCE7)
        else -> Color(0xFFFEF3C7)
    }

    Card(
        colors = CardDefaults.cardColors(containerColor = cardBg),
        shape = RoundedCornerShape(14.dp),
        border = CardDefaults.outlinedCardBorder().copy(brush = androidx.compose.ui.graphics.SolidColor(if (isTerkendala) Color(0xFFF59E0B) else borderCol)),
        modifier = Modifier.fillMaxWidth().clickable { onCardClick() }
    ) {
        Column(modifier = Modifier.padding(14.dp)) {
            // Badges row (Tinggi Seragam 28.dp Kiri & Kanan)
            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.SpaceBetween,
                verticalAlignment = Alignment.CenterVertically
            ) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    // Priority / Urgency Badge with Override Dropdown
                    Box {
                        Surface(
                            color = urgencyColor.copy(alpha = 0.15f),
                            shape = RoundedCornerShape(8.dp),
                            border = androidx.compose.foundation.BorderStroke(1.dp, urgencyColor.copy(alpha = 0.25f)),
                            modifier = Modifier
                                .height(28.dp)
                                .clickable { urgencyMenuExpanded = true }
                        ) {
                            Row(
                                modifier = Modifier.padding(horizontal = 10.dp),
                                verticalAlignment = Alignment.CenterVertically
                            ) {
                                Box(modifier = Modifier.size(6.dp).background(urgencyColor, CircleShape))
                                Spacer(modifier = Modifier.width(5.dp))
                                Text(task.urgency.uppercase(), color = urgencyColor, fontWeight = FontWeight.Bold, fontSize = 10.sp)
                                Spacer(modifier = Modifier.width(2.dp))
                                Icon(Icons.Default.ArrowDropDown, contentDescription = null, tint = urgencyColor, modifier = Modifier.size(14.dp))
                            }
                        }

                        DropdownMenu(
                            expanded = urgencyMenuExpanded,
                            onDismissRequest = { urgencyMenuExpanded = false }
                        ) {
                            listOf("Rendah", "Sedang", "Tinggi", "Urgent").forEach { urg ->
                                DropdownMenuItem(
                                    text = { Text("Prioritas: $urg") },
                                    onClick = {
                                        onUrgencyChange(urg)
                                        urgencyMenuExpanded = false
                                    }
                                )
                            }
                        }
                    }
                }

                // Status Dropdown Picker (Tinggi Seragam 28.dp di Kanan Atas, Bebas Dempet)
                Box {
                    Surface(
                        shape = RoundedCornerShape(8.dp),
                        color = statusBg,
                        border = androidx.compose.foundation.BorderStroke(1.dp, if (isTerkendala) Color(0xFFF59E0B) else statusColor.copy(alpha = 0.25f)),
                        modifier = Modifier
                            .height(28.dp)
                            .clickable { expandedMenu = true }
                    ) {
                        Row(
                            modifier = Modifier.padding(horizontal = 10.dp),
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            if (isTerkendala) {
                                Icon(Icons.Default.Warning, contentDescription = null, tint = statusColor, modifier = Modifier.size(13.dp))
                                Spacer(modifier = Modifier.width(4.dp))
                            }
                            Text(task.status, fontSize = 11.sp, fontWeight = FontWeight.Bold, color = statusColor)
                            Spacer(modifier = Modifier.width(4.dp))
                            Icon(Icons.Default.ExpandMore, contentDescription = null, tint = statusColor, modifier = Modifier.size(15.dp))
                        }
                    }

                    DropdownMenu(expanded = expandedMenu, onDismissRequest = { expandedMenu = false }) {
                        listOf("Menunggu", "Proses", "Terkendala", "Selesai").forEach { st ->
                            DropdownMenuItem(
                                text = {
                                    Row(verticalAlignment = Alignment.CenterVertically) {
                                        if (st == "Terkendala") {
                                            Icon(Icons.Default.Warning, contentDescription = null, tint = Color(0xFFD97706), modifier = Modifier.size(15.dp))
                                            Spacer(modifier = Modifier.width(6.dp))
                                            Text("Tandai Terkendala...", fontWeight = FontWeight.Bold, color = Color(0xFFB45309))
                                        } else if (st == "Selesai") {
                                            Icon(Icons.Default.CheckCircle, contentDescription = null, tint = StitchTertiaryDark, modifier = Modifier.size(15.dp))
                                            Spacer(modifier = Modifier.width(6.dp))
                                            Text("Selesai (Upload Bukti)...", fontWeight = FontWeight.Bold, color = StitchTertiaryDark)
                                        } else {
                                            Text(st)
                                        }
                                    }
                                },
                                onClick = {
                                    expandedMenu = false
                                    if (st == "Terkendala") {
                                        alasanInput = task.alasanKendala ?: ""
                                        showKendalaDialog = true
                                    } else if (st == "Selesai") {
                                        onRequestCompleteWithPhoto(task)
                                    } else if (st == "Proses") {
                                        onStartTask(task)
                                    } else {
                                        onStatusChange(st, null)
                                    }
                                }
                            )
                        }
                    }
                }
            }

            Spacer(modifier = Modifier.height(10.dp))

            // Title & Qty
            Text(
                text = task.namaBarang,
                fontWeight = FontWeight.Bold,
                fontSize = 15.sp,
                color = textPrimary
            )
            Spacer(modifier = Modifier.height(2.dp))
            Text(
                text = "Target Cetak: ${Formatters.formatNumber(task.qtyTarget)} PCS (${task.kodeBarang})",
                fontSize = 12.sp,
                color = textSecondary
            )

            // Status Terkendala Banner
            if (isTerkendala) {
                Spacer(modifier = Modifier.height(10.dp))
                Surface(
                    color = Color(0xFFFEF3C7),
                    shape = RoundedCornerShape(10.dp),
                    border = androidx.compose.foundation.BorderStroke(1.dp, Color(0xFFF59E0B)),
                    modifier = Modifier
                        .fillMaxWidth()
                        .clickable { isReasonExpanded = !isReasonExpanded }
                ) {
                    Column(modifier = Modifier.padding(10.dp)) {
                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            horizontalArrangement = Arrangement.SpaceBetween,
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Row(verticalAlignment = Alignment.CenterVertically) {
                                Icon(
                                    imageVector = Icons.Default.Warning,
                                    contentDescription = null,
                                    tint = Color(0xFFB45309),
                                    modifier = Modifier.size(16.dp)
                                )
                                Spacer(modifier = Modifier.width(6.dp))
                                Text(
                                    text = "STATUS TERKENDALA",
                                    fontWeight = FontWeight.Bold,
                                    fontSize = 11.sp,
                                    color = Color(0xFF92400E)
                                )
                            }
                            Row(verticalAlignment = Alignment.CenterVertically) {
                                Text(
                                    text = if (isReasonExpanded) "Tutup" else "Detail",
                                    fontSize = 10.sp,
                                    color = Color(0xFFB45309),
                                    fontWeight = FontWeight.Bold
                                )
                                Icon(
                                    imageVector = if (isReasonExpanded) Icons.Default.ExpandLess else Icons.Default.ExpandMore,
                                    contentDescription = null,
                                    tint = Color(0xFFB45309),
                                    modifier = Modifier.size(14.dp)
                                )
                            }
                        }
                        Spacer(modifier = Modifier.height(4.dp))
                        Text(
                            text = task.alasanKendala?.ifBlank { "Belum ada catatan kendala" } ?: "Belum ada catatan kendala",
                            fontSize = 11.sp,
                            color = Color(0xFF78350F),
                            maxLines = if (isReasonExpanded) Int.MAX_VALUE else 2,
                            overflow = TextOverflow.Ellipsis
                        )
                        if (isReasonExpanded) {
                            Spacer(modifier = Modifier.height(6.dp))
                            TextButton(
                                onClick = { showKendalaDialog = true },
                                contentPadding = PaddingValues(0.dp),
                                modifier = Modifier.height(24.dp)
                            ) {
                                Icon(Icons.Default.Edit, contentDescription = null, tint = Color(0xFFB45309), modifier = Modifier.size(12.dp))
                                Spacer(modifier = Modifier.width(4.dp))
                                Text("Edit Alasan Kendala", fontSize = 10.sp, color = Color(0xFFB45309), fontWeight = FontWeight.Bold)
                            }
                        }
                    }
                }
            }

            // Lampiran Desain Sablon (Spesifikasi Operator)
            if (!task.desainPath.isNullOrBlank()) {
                Spacer(modifier = Modifier.height(8.dp))
                Surface(
                    color = ApexRedContainer.copy(alpha = 0.5f),
                    shape = RoundedCornerShape(8.dp),
                    border = androidx.compose.foundation.BorderStroke(1.dp, ApexRed.copy(alpha = 0.35f)),
                    modifier = Modifier
                        .fillMaxWidth()
                        .clickable { onPreviewPhoto(task.desainPath) }
                ) {
                    Row(
                        modifier = Modifier.padding(horizontal = 10.dp, vertical = 6.dp),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.SpaceBetween
                    ) {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Icon(Icons.Default.Palette, contentDescription = null, tint = ApexRed, modifier = Modifier.size(15.dp))
                            Spacer(modifier = Modifier.width(6.dp))
                            Text("Desain Sablon Terlampir", fontSize = 11.sp, fontWeight = FontWeight.Bold, color = ApexRed)
                        }
                        Text("Lihat Desain ➔", fontSize = 11.sp, fontWeight = FontWeight.Bold, color = ApexRed)
                    }
                }
            }

            // Bukti Foto Hasil Produksi Strip jika sudah ada
            if (!task.buktiFotoSelesai.isNullOrBlank()) {
                Spacer(modifier = Modifier.height(8.dp))
                Surface(
                    color = Color(0xFFDCFCE7).copy(alpha = 0.7f),
                    shape = RoundedCornerShape(8.dp),
                    border = androidx.compose.foundation.BorderStroke(1.dp, Color(0xFF86EFAC)),
                    modifier = Modifier
                        .fillMaxWidth()
                        .clickable { onPreviewPhoto(task.buktiFotoSelesai) }
                ) {
                    Row(
                        modifier = Modifier.padding(horizontal = 10.dp, vertical = 6.dp),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.SpaceBetween
                    ) {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Icon(Icons.Default.PhotoCamera, contentDescription = null, tint = Color(0xFF15803D), modifier = Modifier.size(15.dp))
                            Spacer(modifier = Modifier.width(6.dp))
                            Text("Bukti Foto Tersedia", fontSize = 11.sp, fontWeight = FontWeight.Bold, color = Color(0xFF166534))
                        }
                        Text("Lihat ➔", fontSize = 11.sp, fontWeight = FontWeight.Bold, color = Color(0xFF15803D))
                    }
                }
            }

            Spacer(modifier = Modifier.height(10.dp))

            // Footer Deadline & Operator
            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.SpaceBetween,
                verticalAlignment = Alignment.CenterVertically
            ) {
                Row(
                    modifier = Modifier
                        .clip(RoundedCornerShape(6.dp))
                        .clickable { showRescheduleDialog = true }
                        .padding(horizontal = 4.dp, vertical = 2.dp),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Icon(Icons.Default.Schedule, contentDescription = null, tint = textSecondary, modifier = Modifier.size(13.dp))
                    Spacer(modifier = Modifier.width(4.dp))
                    Text(
                        text = "Target: ${task.deadlineTanggal} ${task.deadlineJam} WIB",
                        fontSize = 11.sp,
                        color = textSecondary
                    )
                    Spacer(modifier = Modifier.width(4.dp))
                    Icon(Icons.Default.Edit, contentDescription = "Reschedule", tint = textSecondary, modifier = Modifier.size(12.dp))
                }

                if (!task.operator.isNullOrBlank()) {
                    Text("Op: ${task.operator}", fontSize = 11.sp, color = textSecondary)
                }
            }

            Spacer(modifier = Modifier.height(12.dp))

            // Baris Kontrol Bawah: Rotasi Antrean (Naik/Turun) di Kiri + Tombol Aksi di Kanan (Lega & Simetris)
            Row(
                modifier = Modifier.fillMaxWidth(),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(8.dp)
            ) {
                // Kontrol Rotasi Antrean (Reorder Naik / Turun)
                Surface(
                    shape = RoundedCornerShape(10.dp),
                    color = subCardBg,
                    border = androidx.compose.foundation.BorderStroke(1.dp, borderCol),
                    modifier = Modifier.height(38.dp)
                ) {
                    Row(
                        verticalAlignment = Alignment.CenterVertically,
                        modifier = Modifier.padding(horizontal = 2.dp)
                    ) {
                        IconButton(
                            onClick = onMoveUp,
                            enabled = canMoveUp,
                            modifier = Modifier.size(34.dp)
                        ) {
                            Icon(
                                imageVector = Icons.Default.KeyboardArrowUp,
                                contentDescription = "Naikkan Antrean",
                                tint = if (canMoveUp) textPrimary else textSecondary.copy(alpha = 0.3f),
                                modifier = Modifier.size(20.dp)
                            )
                        }
                        Box(
                            modifier = Modifier
                                .width(1.dp)
                                .height(20.dp)
                                .background(borderCol)
                        )
                        IconButton(
                            onClick = onMoveDown,
                            enabled = canMoveDown,
                            modifier = Modifier.size(34.dp)
                        ) {
                            Icon(
                                imageVector = Icons.Default.KeyboardArrowDown,
                                contentDescription = "Turunkan Antrean",
                                tint = if (canMoveDown) textPrimary else textSecondary.copy(alpha = 0.3f),
                                modifier = Modifier.size(20.dp)
                            )
                        }
                    }
                }

                // Tombol Aksi Utama Pengerjaan
                if (task.status.equals("Menunggu", ignoreCase = true)) {
                    Button(
                        onClick = { onStartTask(task) },
                        colors = ButtonDefaults.buttonColors(containerColor = ApexRed),
                        shape = RoundedCornerShape(10.dp),
                        modifier = Modifier
                            .weight(1f)
                            .height(38.dp)
                    ) {
                        Icon(Icons.Default.PlayArrow, contentDescription = null, modifier = Modifier.size(16.dp))
                        Spacer(modifier = Modifier.width(6.dp))
                        Text("Kerjakan", fontWeight = FontWeight.Bold, fontSize = 12.sp)
                    }
                } else if (task.status.equals("Proses", ignoreCase = true)) {
                    Button(
                        onClick = { onRequestCompleteWithPhoto(task) },
                        colors = ButtonDefaults.buttonColors(containerColor = Color(0xFF059669)),
                        shape = RoundedCornerShape(10.dp),
                        modifier = Modifier
                            .weight(1f)
                            .height(38.dp)
                    ) {
                        Icon(Icons.Default.CheckCircle, contentDescription = null, modifier = Modifier.size(16.dp))
                        Spacer(modifier = Modifier.width(6.dp))
                        Text("Selesaikan", fontWeight = FontWeight.Bold, fontSize = 12.sp)
                    }
                } else if (task.status.equals("Terkendala", ignoreCase = true)) {
                    OutlinedButton(
                        onClick = { onStartTask(task) },
                        colors = ButtonDefaults.outlinedButtonColors(contentColor = Color(0xFFB45309)),
                        border = androidx.compose.foundation.BorderStroke(1.dp, Color(0xFFF59E0B)),
                        shape = RoundedCornerShape(10.dp),
                        modifier = Modifier
                            .weight(1f)
                            .height(38.dp)
                    ) {
                        Icon(Icons.Default.PlayArrow, contentDescription = null, modifier = Modifier.size(16.dp))
                        Spacer(modifier = Modifier.width(6.dp))
                        Text("Lanjutkan", fontWeight = FontWeight.Bold, fontSize = 12.sp)
                    }
                } else {
                    Surface(
                        shape = RoundedCornerShape(10.dp),
                        color = Color(0xFFDCFCE7),
                        modifier = Modifier
                            .weight(1f)
                            .height(38.dp)
                    ) {
                        Box(contentAlignment = Alignment.Center) {
                            Text("✓ Produksi Selesai", color = Color(0xFF065F46), fontWeight = FontWeight.Bold, fontSize = 12.sp)
                        }
                    }
                }

                // Tombol Hapus Task
                Surface(
                    shape = RoundedCornerShape(10.dp),
                    color = Color(0xFFFFDAD6),
                    modifier = Modifier
                        .size(38.dp)
                        .clickable { onDeleteTask() }
                ) {
                    Box(contentAlignment = Alignment.Center) {
                        Icon(
                            imageVector = Icons.Default.DeleteOutline,
                            contentDescription = "Hapus Task",
                            tint = ApexRed,
                            modifier = Modifier.size(18.dp)
                        )
                    }
                }
            }
        }
    }

    if (showKendalaDialog) {
        AlertDialog(
            onDismissRequest = { showKendalaDialog = false },
            icon = { Icon(Icons.Default.Warning, contentDescription = null, tint = Color(0xFFD97706), modifier = Modifier.size(24.dp)) },
            title = { Text("Tandai Task Terkendala", fontWeight = FontWeight.Bold, fontSize = 16.sp) },
            text = {
                Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    Text(
                        "Masukkan alasan atau penyebab kendala produksi (misal: Mati listrik, Tinta merah habis, Plat sablon pecah):",
                        fontSize = 12.sp,
                        color = textSecondary
                    )
                    OutlinedTextField(
                        value = alasanInput,
                        onValueChange = { alasanInput = it },
                        placeholder = { Text("Alasan kendala...") },
                        modifier = Modifier.fillMaxWidth(),
                        singleLine = false,
                        maxLines = 3
                    )
                }
            },
            confirmButton = {
                Button(
                    onClick = {
                        if (alasanInput.isNotBlank()) {
                            onStatusChange("Terkendala", alasanInput.trim())
                            showKendalaDialog = false
                        }
                    },
                    enabled = alasanInput.isNotBlank(),
                    colors = ButtonDefaults.buttonColors(containerColor = Color(0xFFD97706))
                ) {
                    Text("Simpan Kendala")
                }
            },
            dismissButton = {
                TextButton(onClick = { showKendalaDialog = false }) {
                    Text("Batal")
                }
            }
        )
    }

    if (showRescheduleDialog) {
        val context = LocalContext.current
        var newDateInput by remember { mutableStateOf(task.deadlineTanggal) }
        var newTimeInput by remember { mutableStateOf(task.deadlineJam) }

        AlertDialog(
            onDismissRequest = { showRescheduleDialog = false },
            title = { Text("Ubah Deadline / Reschedule", fontWeight = FontWeight.Bold, fontSize = 16.sp) },
            text = {
                Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    val rescheduleCalendar = remember { java.util.Calendar.getInstance() }
                    val rescheduleDatePickerDialog = remember {
                        android.app.DatePickerDialog(
                            context,
                            { _, year, month, dayOfMonth ->
                                val cal = java.util.Calendar.getInstance().apply { set(year, month, dayOfMonth) }
                                val sdf = java.text.SimpleDateFormat("yyyy-MM-dd", java.util.Locale.getDefault())
                                newDateInput = sdf.format(cal.time)
                            },
                            rescheduleCalendar.get(java.util.Calendar.YEAR),
                            rescheduleCalendar.get(java.util.Calendar.MONTH),
                            rescheduleCalendar.get(java.util.Calendar.DAY_OF_MONTH)
                        )
                    }
                    Box(modifier = Modifier.fillMaxWidth()) {
                        OutlinedTextField(
                            value = newDateInput,
                            onValueChange = {},
                            readOnly = true,
                            label = { Text("Tanggal Target") },
                            leadingIcon = { Icon(Icons.Default.CalendarToday, contentDescription = null, tint = ApexRed, modifier = Modifier.size(16.dp)) },
                            trailingIcon = {
                                IconButton(onClick = { rescheduleDatePickerDialog.show() }) {
                                    Icon(Icons.Default.DateRange, contentDescription = "Pilih Tanggal", tint = ApexRed)
                                }
                            },
                            modifier = Modifier.fillMaxWidth(),
                            singleLine = true
                        )
                        Box(
                            modifier = Modifier
                                .matchParentSize()
                                .clickable { rescheduleDatePickerDialog.show() }
                        )
                    }
                    com.gudangku.admin.ui.components.DigitalTimePickerSlider(
                        timeString = newTimeInput,
                        onTimeChange = { newTimeInput = it },
                        label = "Jam Target Deadline"
                    )
                }
            },
            confirmButton = {
                Button(
                    onClick = {
                        showRescheduleDialog = false
                        onReschedule(newDateInput.trim(), newTimeInput.trim())
                    },
                    colors = ButtonDefaults.buttonColors(containerColor = ApexRed)
                ) {
                    Text("Simpan Jadwal")
                }
            },
            dismissButton = {
                TextButton(onClick = { showRescheduleDialog = false }) {
                    Text("Batal")
                }
            }
        )
    }
}

@Composable
fun CompleteTaskPhotoDialog(
    task: ProductionTaskEntity,
    onDismiss: () -> Unit,
    onConfirm: (photoPath: String?, qtyReject: Int, hasilQc: String) -> Unit
) {
    // Quality check sablon (Odoo Quality): semua poin harus dicentang sebelum task bisa diselesaikan
    val poinQc = listOf("Warna sesuai pesanan", "Posisi & ukuran logo sesuai desain", "Cetakan tidak luntur / belang", "Jumlah sesuai target")
    val qcCentang = remember { mutableStateListOf<String>() }
    val qcLulus = qcCentang.size == poinQc.size
    val hasilQc = "QC lulus (${poinQc.size}/${poinQc.size})"
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var selectedImageUri by remember { mutableStateOf<Uri?>(null) }
    var rejectStr by remember { mutableStateOf("") }
    val qtyReject = rejectStr.toIntOrNull() ?: 0
    var isUploading by remember { mutableStateOf(false) }

    val photoPickerLauncher = rememberLauncherForActivityResult(
        contract = ActivityResultContracts.PickVisualMedia()
    ) { uri: Uri? ->
        if (uri != null) {
            selectedImageUri = uri
        }
    }

    Dialog(
        onDismissRequest = { if (!isUploading) onDismiss() },
        properties = androidx.compose.ui.window.DialogProperties(usePlatformDefaultWidth = false)
    ) {
        Surface(
            shape = RoundedCornerShape(20.dp),
            color = MaterialTheme.colorScheme.surface,
            border = androidx.compose.foundation.BorderStroke(1.dp, MaterialTheme.colorScheme.outlineVariant),
            modifier = Modifier
                .fillMaxWidth(0.92f)
                .wrapContentHeight(),
            shadowElevation = 8.dp
        ) {
            Column(
                modifier = Modifier.padding(20.dp),
                verticalArrangement = Arrangement.spacedBy(14.dp)
            ) {
                // Header Row
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.SpaceBetween,
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Surface(
                            shape = RoundedCornerShape(12.dp),
                            color = Color(0xFFDCFCE7),
                            modifier = Modifier.size(40.dp)
                        ) {
                            Box(contentAlignment = Alignment.Center) {
                                Icon(
                                    Icons.Default.CheckCircle,
                                    contentDescription = null,
                                    tint = Color(0xFF059669),
                                    modifier = Modifier.size(24.dp)
                                )
                            }
                        }
                        Spacer(modifier = Modifier.width(12.dp))
                        Column {
                            Text(
                                text = "Selesaikan Produksi",
                                fontWeight = FontWeight.Bold,
                                fontSize = 16.sp,
                                color = MaterialTheme.colorScheme.onSurface
                            )
                            Text(
                                text = "Unggah bukti foto hasil fisik produk",
                                fontSize = 11.sp,
                                color = MaterialTheme.colorScheme.onSurfaceVariant
                            )
                        }
                    }

                    if (!isUploading) {
                        IconButton(onClick = onDismiss, modifier = Modifier.size(32.dp)) {
                            Icon(Icons.Default.Close, contentDescription = "Tutup", tint = MaterialTheme.colorScheme.onSurfaceVariant)
                        }
                    }
                }

                HorizontalDivider(color = MaterialTheme.colorScheme.outlineVariant.copy(alpha = 0.6f))

                // Task Summary Box
                Surface(
                    shape = RoundedCornerShape(12.dp),
                    color = MaterialTheme.colorScheme.surfaceVariant.copy(alpha = 0.5f),
                    border = androidx.compose.foundation.BorderStroke(1.dp, MaterialTheme.colorScheme.outlineVariant.copy(alpha = 0.5f))
                ) {
                    Column(
                        modifier = Modifier
                            .fillMaxWidth()
                            .padding(12.dp),
                        verticalArrangement = Arrangement.spacedBy(4.dp)
                    ) {
                        Text(
                            text = task.namaBarang,
                            fontWeight = FontWeight.Bold,
                            fontSize = 14.sp,
                            color = MaterialTheme.colorScheme.onSurface
                        )
                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            horizontalArrangement = Arrangement.SpaceBetween,
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Surface(
                                shape = RoundedCornerShape(6.dp),
                                color = Color(0xFFDCFCE7)
                            ) {
                                Text(
                                    text = "Target: ${Formatters.formatNumber(task.qtyTarget)} PCS",
                                    fontSize = 11.sp,
                                    fontWeight = FontWeight.Bold,
                                    color = Color(0xFF065F46),
                                    modifier = Modifier.padding(horizontal = 8.dp, vertical = 2.dp)
                                )
                            }
                            Text(
                                text = "SKU: ${task.kodeBarang}",
                                fontSize = 11.sp,
                                color = MaterialTheme.colorScheme.onSurfaceVariant
                            )
                        }
                    }
                }

                // Dropzone / Image Preview Area
                if (selectedImageUri != null) {
                    Box(
                        modifier = Modifier
                            .fillMaxWidth()
                            .height(190.dp)
                            .clip(RoundedCornerShape(14.dp))
                            .border(1.5.dp, Color(0xFF059669), RoundedCornerShape(14.dp))
                    ) {
                        AsyncImage(
                            model = selectedImageUri,
                            contentDescription = "Bukti Foto",
                            modifier = Modifier.fillMaxSize(),
                            contentScale = ContentScale.Crop
                        )
                        // Pill Status Foto
                        Surface(
                            shape = RoundedCornerShape(6.dp),
                            color = Color(0xFF059669),
                            modifier = Modifier
                                .align(Alignment.TopStart)
                                .padding(8.dp)
                        ) {
                            Text(
                                text = "✓ Foto Siap Dikirim",
                                fontSize = 10.sp,
                                fontWeight = FontWeight.Bold,
                                color = Color.White,
                                modifier = Modifier.padding(horizontal = 6.dp, vertical = 3.dp)
                            )
                        }
                        // Ganti / Hapus Button
                        Row(
                            modifier = Modifier
                                .align(Alignment.TopEnd)
                                .padding(8.dp),
                            horizontalArrangement = Arrangement.spacedBy(6.dp)
                        ) {
                            Surface(
                                shape = CircleShape,
                                color = Color.Black.copy(alpha = 0.65f),
                                modifier = Modifier
                                    .size(32.dp)
                                    .clickable {
                                        photoPickerLauncher.launch(
                                            PickVisualMediaRequest(ActivityResultContracts.PickVisualMedia.ImageOnly)
                                        )
                                    }
                            ) {
                                Box(contentAlignment = Alignment.Center) {
                                    Icon(Icons.Default.PhotoCamera, contentDescription = "Ganti Foto", tint = Color.White, modifier = Modifier.size(16.dp))
                                }
                            }
                            Surface(
                                shape = CircleShape,
                                color = Color.Black.copy(alpha = 0.65f),
                                modifier = Modifier
                                    .size(32.dp)
                                    .clickable { selectedImageUri = null }
                            ) {
                                Box(contentAlignment = Alignment.Center) {
                                    Icon(Icons.Default.Close, contentDescription = "Hapus", tint = Color.White, modifier = Modifier.size(16.dp))
                                }
                            }
                        }
                    }
                } else {
                    Surface(
                        shape = RoundedCornerShape(14.dp),
                        color = MaterialTheme.colorScheme.surfaceVariant.copy(alpha = 0.35f),
                        border = androidx.compose.foundation.BorderStroke(1.2.dp, MaterialTheme.colorScheme.outlineVariant),
                        modifier = Modifier
                            .fillMaxWidth()
                            .clickable {
                                photoPickerLauncher.launch(
                                    PickVisualMediaRequest(ActivityResultContracts.PickVisualMedia.ImageOnly)
                                )
                            }
                    ) {
                        Column(
                            modifier = Modifier
                                .fillMaxWidth()
                                .padding(vertical = 24.dp, horizontal = 16.dp),
                            horizontalAlignment = Alignment.CenterHorizontally,
                            verticalArrangement = Arrangement.spacedBy(8.dp)
                        ) {
                            Surface(
                                shape = CircleShape,
                                color = Color(0xFFFFDAD6),
                                modifier = Modifier.size(46.dp)
                            ) {
                                Box(contentAlignment = Alignment.Center) {
                                    Icon(
                                        Icons.Default.AddAPhoto,
                                        contentDescription = null,
                                        tint = ApexRed,
                                        modifier = Modifier.size(24.dp)
                                    )
                                }
                            }
                            Text(
                                text = "Ambil / Pilih Foto Hasil Cetak",
                                fontWeight = FontWeight.Bold,
                                fontSize = 13.sp,
                                color = MaterialTheme.colorScheme.onSurface
                            )
                            Text(
                                text = "Lampirkan bukti foto tumpukan cup / produk jadi untuk verifikasi fisik Admin & QC",
                                fontSize = 11.sp,
                                color = MaterialTheme.colorScheme.onSurfaceVariant,
                                textAlign = androidx.compose.ui.text.style.TextAlign.Center
                            )
                        }
                    }
                }

                Text("Cek kualitas (wajib)", fontWeight = FontWeight.Bold, fontSize = 12.sp)
                poinQc.forEach { poin ->
                    Row(
                        verticalAlignment = Alignment.CenterVertically,
                        modifier = Modifier
                            .fillMaxWidth()
                            .heightIn(min = 40.dp)
                            .clickable { if (poin in qcCentang) qcCentang.remove(poin) else qcCentang.add(poin) }
                    ) {
                        Checkbox(checked = poin in qcCentang, onCheckedChange = { if (it) qcCentang.add(poin) else qcCentang.remove(poin) })
                        Text(poin, fontSize = 12.sp)
                    }
                }
                if (!qcLulus) {
                    Text("Cup yang gagal QC dicatat di kolom reject, lalu cetak ulang sampai semua poin lulus.", fontSize = 10.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                }

                // Cup salah cetak: cup polos tambahan terpakai untuk cetak ulang -> stok dipotong & dicatat kerugian
                OutlinedTextField(
                    value = rejectStr,
                    onValueChange = { v -> rejectStr = v.filter { it.isDigit() }.take(7) },
                    label = { Text("Reject / salah cetak (pcs)", fontSize = 12.sp) },
                    supportingText = { Text("Kosongkan kalau tidak ada. Stok cup dipotong sebanyak ini & dicatat sebagai kerugian.", fontSize = 10.sp) },
                    singleLine = true,
                    keyboardOptions = androidx.compose.foundation.text.KeyboardOptions(keyboardType = androidx.compose.ui.text.input.KeyboardType.Number),
                    modifier = Modifier.fillMaxWidth()
                )

                Spacer(modifier = Modifier.height(2.dp))

                // Action Buttons Simetris (50:50 / Ergonomis)
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.spacedBy(8.dp)
                ) {
                    OutlinedButton(
                        onClick = { onDismiss() },
                        enabled = !isUploading,
                        shape = RoundedCornerShape(10.dp),
                        modifier = Modifier
                            .weight(1f)
                            .height(42.dp)
                    ) {
                        Text("Batal", fontSize = 12.sp)
                    }

                    Button(
                        onClick = {
                            if (selectedImageUri != null) {
                                isUploading = true
                                scope.launch {
                                    val uploadedPath = com.gudangku.admin.utils.StorageHelper.saveAndUploadImage(
                                        context,
                                        selectedImageUri!!,
                                        "production",
                                        "proof_${task.id.takeLast(6)}"
                                    )
                                    isUploading = false
                                    onConfirm(uploadedPath, qtyReject, hasilQc)
                                }
                            } else {
                                onConfirm(null, qtyReject, hasilQc)
                            }
                        },
                        enabled = !isUploading && qcLulus,
                        colors = ButtonDefaults.buttonColors(containerColor = Color(0xFF059669)),
                        shape = RoundedCornerShape(10.dp),
                        modifier = Modifier
                            .weight(1.3f)
                            .height(42.dp)
                    ) {
                        if (isUploading) {
                            CircularProgressIndicator(modifier = Modifier.size(18.dp), color = Color.White, strokeWidth = 2.dp)
                            Spacer(modifier = Modifier.width(6.dp))
                            Text("Mengunggah...", fontWeight = FontWeight.Bold, fontSize = 12.sp)
                        } else {
                            Icon(Icons.Default.CheckCircle, contentDescription = null, modifier = Modifier.size(16.dp))
                            Spacer(modifier = Modifier.width(6.dp))
                            Text(
                                text = if (selectedImageUri != null) "Selesai & Bukti" else "Tandai Selesai",
                                fontWeight = FontWeight.Bold,
                                fontSize = 12.sp
                            )
                        }
                    }
                }
            }
        }
    }
}

@Composable
fun CompletedTaskTodayCard(
    task: ProductionTaskEntity,
    cardBg: Color,
    subCardBg: Color,
    borderCol: Color,
    textPrimary: Color,
    textSecondary: Color,
    onPreviewPhoto: (String) -> Unit = {},
    onCardClick: () -> Unit = {}
) {
    Card(
        colors = CardDefaults.cardColors(containerColor = cardBg),
        shape = RoundedCornerShape(12.dp),
        border = androidx.compose.foundation.BorderStroke(1.dp, borderCol),
        modifier = Modifier
            .fillMaxWidth()
            .clickable { onCardClick() }
    ) {
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(12.dp),
            horizontalArrangement = Arrangement.SpaceBetween,
            verticalAlignment = Alignment.CenterVertically
        ) {
            Column(modifier = Modifier.weight(1f)) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Surface(
                        shape = RoundedCornerShape(6.dp),
                        color = Color(0xFFDCFCE7)
                    ) {
                        Row(
                            modifier = Modifier.padding(horizontal = 6.dp, vertical = 2.dp),
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Icon(Icons.Default.CheckCircle, contentDescription = null, tint = Color(0xFF059669), modifier = Modifier.size(11.dp))
                            Spacer(modifier = Modifier.width(4.dp))
                            Text("SELESAI", fontSize = 10.sp, fontWeight = FontWeight.Bold, color = Color(0xFF065F46))
                        }
                    }
                    Spacer(modifier = Modifier.width(8.dp))
                    Text(
                        text = task.nomorTask,
                        fontSize = 11.sp,
                        fontWeight = FontWeight.Bold,
                        color = textSecondary
                    )
                }

                Spacer(modifier = Modifier.height(4.dp))
                Text(
                    text = task.namaBarang,
                    fontWeight = FontWeight.Bold,
                    fontSize = 13.sp,
                    color = textPrimary,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis
                )
                Text(
                    text = "${Formatters.formatNumber(task.qtyTarget)} PCS (${task.kodeBarang})",
                    fontSize = 11.sp,
                    color = textSecondary
                )

                Spacer(modifier = Modifier.height(4.dp))
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(10.dp)
                ) {
                    Text(
                        text = "Jam: ${Formatters.formatTime(task.selesaiTimestamp)} WIB",
                        fontSize = 10.sp,
                        color = textSecondary
                    )
                    if (task.mulaiTimestamp != null && task.mulaiTimestamp > 0) {
                        Text(
                            text = "Durasi: ${Formatters.formatDuration(task.mulaiTimestamp, task.selesaiTimestamp)}",
                            fontSize = 10.sp,
                            fontWeight = FontWeight.SemiBold,
                            color = Color(0xFF0369A1)
                        )
                    }
                    if (!task.operator.isNullOrBlank()) {
                        Text(
                            text = "Op: ${task.operator}",
                            fontSize = 10.sp,
                            fontWeight = FontWeight.Medium,
                            color = textSecondary
                        )
                    }
                }
            }

            // Thumbnail foto bukti jika ada
            if (!task.buktiFotoSelesai.isNullOrBlank()) {
                Spacer(modifier = Modifier.width(10.dp))
                Box(
                    modifier = Modifier
                        .size(48.dp)
                        .clip(RoundedCornerShape(8.dp))
                        .border(1.dp, Color(0xFF059669).copy(alpha = 0.5f), RoundedCornerShape(8.dp))
                        .clickable { onPreviewPhoto(task.buktiFotoSelesai) },
                    contentAlignment = Alignment.Center
                ) {
                    val resolvedModel = remember(task.buktiFotoSelesai) {
                        com.gudangku.admin.ui.components.resolveImageModel(task.buktiFotoSelesai)
                    }
                    SubcomposeAsyncImage(
                        model = resolvedModel,
                        contentDescription = "Bukti Foto Selesai",
                        modifier = Modifier.fillMaxSize(),
                        contentScale = ContentScale.Crop,
                        loading = {
                            CircularProgressIndicator(strokeWidth = 2.dp, modifier = Modifier.size(16.dp))
                        },
                        error = {
                            Icon(Icons.Default.PhotoCamera, contentDescription = null, tint = Color(0xFF059669), modifier = Modifier.size(20.dp))
                        }
                    )
                }
            }
        }
    }
}
