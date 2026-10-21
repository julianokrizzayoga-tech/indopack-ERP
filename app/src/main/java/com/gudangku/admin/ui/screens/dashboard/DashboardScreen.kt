package com.gudangku.admin.ui.screens.dashboard

import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.lifecycle.viewmodel.compose.viewModel
import androidx.navigation.NavController

/** Beranda GudangKu v2 (desain DartPad owner); isi tampilan ada di [BerandaIsi]. */
@Composable
fun DashboardScreen(
    navController: NavController,
    viewModel: DashboardViewModel = viewModel()
) {
    val metrics by viewModel.metrics.collectAsState()
    val tindakan by viewModel.tindakan.collectAsState()
    val pending by viewModel.pendingApprovalsCount.collectAsState()
    val jadwal by viewModel.jadwal.collectAsState()
    val dikerjakan by viewModel.runningProductionTasks.collectAsState()
    val stokMenipis by viewModel.stokMenipis.collectAsState()

    LaunchedEffect(Unit) { viewModel.loadData() }

    val tanggal = remember {
        java.time.LocalDate.now().format(java.time.format.DateTimeFormatter.ofPattern("EEEE, d MMMM yyyy", java.util.Locale("id", "ID")))
    }
    BerandaIsi(
        BerandaData(tanggal, metrics, tindakan, pending, jadwal, dikerjakan, stokMenipis),
        onNavigate = { navController.navigate(it) }
    )
}
