package com.gudangku.admin.ui.navigation

import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.consumeWindowInsets
import androidx.compose.foundation.layout.isImeVisible
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ReceiptLong
import androidx.compose.material.icons.filled.*
import androidx.compose.material3.*
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.setValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.navigation.NavGraph.Companion.findStartDestination
import androidx.navigation.NavHostController
import androidx.navigation.NavType
import androidx.navigation.compose.*
import androidx.navigation.navArgument
import com.gudangku.admin.ui.screens.activity.ActivityLogScreen
import com.gudangku.admin.ui.screens.masterlist.MasterListBomScreen
import com.gudangku.admin.ui.screens.cashflow.CashflowScreen
import com.gudangku.admin.ui.screens.dashboard.DashboardScreen
import com.gudangku.admin.ui.screens.invoices.CreateInvoiceScreen
import com.gudangku.admin.ui.screens.invoices.InvoicesScreen
import com.gudangku.admin.ui.screens.orders.OrderDetailScreen
import com.gudangku.admin.ui.screens.production.ProductionScheduleScreen
import com.gudangku.admin.ui.screens.reports.ExportReportsScreen
import com.gudangku.admin.ui.screens.approvals.PendingApprovalsScreen
import com.gudangku.admin.ui.screens.settings.SettingsScreen
import com.gudangku.admin.ui.screens.settings.InvoiceSettingsScreen
import com.gudangku.admin.ui.screens.stock.ProductDetailScreen
import com.gudangku.admin.ui.screens.stock.ProductListScreen
import com.gudangku.admin.ui.screens.stock.RestockScreen
import com.gudangku.admin.ui.screens.stock.ScanSuratJalanScreen
import com.gudangku.admin.ui.screens.suratjalan.CreateSuratJalanScreen
import com.gudangku.admin.ui.screens.suratjalan.SuratJalanScreen
import com.gudangku.admin.ui.theme.*

data class BottomNavItem(
    val route: String,
    val title: String,
    val icon: ImageVector
)

val bottomNavItems = listOf(
    BottomNavItem(Screen.Dashboard.route, "Beranda", Icons.Default.Dashboard),
    BottomNavItem(Screen.Stock.route, "Stok", Icons.Default.Inventory2),
    BottomNavItem(Screen.Production.route, "Produksi", Icons.Default.PrecisionManufacturing),
    BottomNavItem(Screen.Invoices.route, "Invoices", Icons.AutoMirrored.Filled.ReceiptLong),
    BottomNavItem(Screen.Cashflow.route, "Cashflow", Icons.Default.Payments)
)

@OptIn(ExperimentalLayoutApi::class)
@Composable
fun AppNavigation(
    navController: NavHostController = rememberNavController()
) {
    val context = androidx.compose.ui.platform.LocalContext.current
    val navBackStackEntry by navController.currentBackStackEntryAsState()
    val currentRoute = navBackStackEntry?.destination?.route

    val currentRole = com.gudangku.admin.auth.FirebaseAuthManager.getCurrentRole(context)
    val defaultHome = if (currentRole == com.gudangku.admin.auth.UserRole.OPERATOR) Screen.Production.route else Screen.Dashboard.route

    val activeNavItems = remember(currentRole) {
        when (currentRole) {
            com.gudangku.admin.auth.UserRole.OPERATOR -> listOf(
                BottomNavItem(Screen.Stock.route, "Stok", Icons.Default.Inventory2),
                BottomNavItem(Screen.Production.route, "Produksi", Icons.Default.PrecisionManufacturing),
                BottomNavItem(Screen.Invoices.route, "Invoices", Icons.AutoMirrored.Filled.ReceiptLong)
            )
            com.gudangku.admin.auth.UserRole.AKUNTAN -> listOf(
                BottomNavItem(Screen.Dashboard.route, "Beranda", Icons.Default.Dashboard),
                BottomNavItem(Screen.Stock.route, "Stok", Icons.Default.Inventory2),
                BottomNavItem(Screen.Cashflow.route, "Cashflow", Icons.Default.Payments),
                BottomNavItem(Screen.Invoices.route, "Invoices", Icons.AutoMirrored.Filled.ReceiptLong),
                BottomNavItem(Screen.SuratJalan.route, "Surat Jalan", Icons.Default.LocalShipping)
            )
            com.gudangku.admin.auth.UserRole.SUPER_ADMIN -> listOf(
                BottomNavItem(Screen.Dashboard.route, "Beranda", Icons.Default.Dashboard),
                BottomNavItem(Screen.Stock.route, "Stok", Icons.Default.Inventory2),
                BottomNavItem(Screen.Production.route, "Produksi", Icons.Default.PrecisionManufacturing),
                BottomNavItem(Screen.Invoices.route, "Invoices", Icons.AutoMirrored.Filled.ReceiptLong),
                BottomNavItem(Screen.Cashflow.route, "Cashflow", Icons.Default.Payments)
            )
        }
    }

    val isTopLevelScreen = activeNavItems.any { it.route == currentRoute }

    val startDestination = remember(currentRole) {
        if (!com.gudangku.admin.auth.FirebaseAuthManager.isLoggedIn()) {
            Screen.Login.route
        } else if (currentRole == com.gudangku.admin.auth.UserRole.OPERATOR) {
            Screen.Production.route
        } else if (com.gudangku.admin.ui.screens.onboarding.OnboardingPreferences.isOnboardingCompleted(context)) {
            Screen.Dashboard.route
        } else {
            Screen.Onboarding.route
        }
    }

    val isDark = MaterialTheme.colorScheme.background.red < 0.5f

    // Tombol Back pada tab utama otomatis kembali ke defaultHome (Produksi untuk Operator, Beranda untuk Admin)
    androidx.activity.compose.BackHandler(enabled = isTopLevelScreen && currentRoute != defaultHome) {
        navController.navigate(defaultHome) {
            popUpTo(defaultHome) {
                inclusive = false
            }
            launchSingleTop = true
        }
    }

    val isImeVisible = WindowInsets.isImeVisible
    var showQuickAdd by androidx.compose.runtime.saveable.rememberSaveable { androidx.compose.runtime.mutableStateOf(false) }
    if (showQuickAdd) {
        // Tombol + (desain GudangKu v2): pintasan bikin dokumen sesuai hak akses
        val gk = com.gudangku.admin.ui.components.GK
        val go: (String) -> Unit = { route -> navController.navigate(route) }
        val semua = listOf(
            com.gudangku.admin.ui.components.QuickAction(Icons.AutoMirrored.Filled.ReceiptLong, "Invoice", "Jual ke customer", gk.redGradient, gk.brand) { go(Screen.CreateInvoice.createRoute()) },
            com.gudangku.admin.ui.components.QuickAction(Icons.Default.AddShoppingCart, "Restock", "PO & barang masuk", gk.greenGradient, gk.success) { go(Screen.Restock.route) },
            com.gudangku.admin.ui.components.QuickAction(Icons.Default.PrecisionManufacturing, "Produksi", "Jadwal & task sablon", gk.amberGradient, gk.amberMid) { go(Screen.Production.route) },
            com.gudangku.admin.ui.components.QuickAction(Icons.Default.Payments, "Catat kas", "Uang masuk / keluar", gk.inkGradient, gk.ink) { go(Screen.Cashflow.route) }
        )
        com.gudangku.admin.ui.components.QuickAddSheet(
            actions = when (currentRole) {
                com.gudangku.admin.auth.UserRole.OPERATOR -> semua.filter { it.title != "Catat kas" }
                com.gudangku.admin.auth.UserRole.AKUNTAN -> semua.filter { it.title != "Produksi" }
                else -> semua
            },
            onDismiss = { showQuickAdd = false }
        )
    }

    Scaffold(
        containerColor = MaterialTheme.colorScheme.background,
        contentWindowInsets = WindowInsets(0, 0, 0, 0),
        bottomBar = {
            if (isTopLevelScreen && !isImeVisible) {
                com.gudangku.admin.ui.components.NotchedNav(
                    items = activeNavItems.map { com.gudangku.admin.ui.components.GkNavItem(it.route, it.title, it.icon) },
                    current = currentRoute,
                    onTap = { item ->
                        if (currentRoute != item.route) {
                            navController.navigate(item.route) {
                                if (item.route == defaultHome) {
                                    popUpTo(defaultHome) { inclusive = false }
                                } else {
                                    popUpTo(defaultHome) { saveState = true }
                                }
                                launchSingleTop = true
                                restoreState = (item.route != defaultHome)
                            }
                        }
                    },
                    onAdd = { showQuickAdd = true }
                )
            }
        }
    ) { padding ->
        NavHost(
            navController = navController,
            startDestination = startDestination,
            modifier = Modifier
                .fillMaxSize()
                .padding(padding)
                .consumeWindowInsets(padding)
        ) {
            composable(Screen.Login.route) {
                com.gudangku.admin.ui.screens.auth.LoginScreen(
                    onLoginSuccess = {
                        val target = if (com.gudangku.admin.ui.screens.onboarding.OnboardingPreferences.isOnboardingCompleted(context)) {
                            Screen.Dashboard.route
                        } else {
                            Screen.Onboarding.route
                        }
                        navController.navigate(target) {
                            popUpTo(Screen.Login.route) { inclusive = true }
                        }
                    }
                )
            }

            composable(Screen.Onboarding.route) {
                com.gudangku.admin.ui.screens.onboarding.OnboardingScreen(
                    onFinish = {
                        navController.navigate(Screen.Dashboard.route) {
                            popUpTo(Screen.Onboarding.route) { inclusive = true }
                        }
                    }
                )
            }

            composable(Screen.Dashboard.route) {
                if (currentRole == com.gudangku.admin.auth.UserRole.OPERATOR) {
                    androidx.compose.runtime.LaunchedEffect(Unit) {
                        navController.navigate(Screen.Production.route) {
                            popUpTo(Screen.Dashboard.route) { inclusive = true }
                        }
                    }
                } else {
                    DashboardScreen(navController = navController)
                }
            }

            composable(Screen.Stock.route) {
                ProductListScreen(navController = navController)
            }

            composable(
                route = Screen.ProductDetail.route,
                arguments = listOf(navArgument("kode") { type = NavType.StringType })
            ) { backStackEntry ->
                val kode = backStackEntry.arguments?.getString("kode") ?: ""
                ProductDetailScreen(kodeBarang = kode, navController = navController)
            }

            composable(Screen.Restock.route) {
                RestockScreen(navController = navController)
            }

            composable(Screen.Invoices.route) {
                InvoicesScreen(navController = navController)
            }

            composable(
                route = Screen.CreateInvoice.route,
                arguments = listOf(
                    navArgument("reorderFrom") {
                        type = NavType.StringType
                        nullable = true
                        defaultValue = null
                    },
                    navArgument("customerId") {
                        type = NavType.StringType
                        nullable = true
                        defaultValue = null
                    }
                )
            ) { backStackEntry ->
                val reorderFrom = backStackEntry.arguments?.getString("reorderFrom")?.takeIf { it.isNotBlank() && it != "{reorderFrom}" }
                val customerId = backStackEntry.arguments?.getString("customerId")?.takeIf { it.isNotBlank() && it != "{customerId}" }
                CreateInvoiceScreen(
                    navController = navController,
                    reorderFromInvoiceId = reorderFrom,
                    preselectedCustomerId = customerId
                )
            }

            composable(
                route = Screen.OrderDetail.route,
                arguments = listOf(navArgument("invoiceId") { type = NavType.StringType })
            ) { backStackEntry ->
                val rawInvoiceId = backStackEntry.arguments?.getString("invoiceId") ?: ""
                val invoiceId = try {
                    java.net.URLDecoder.decode(rawInvoiceId, "UTF-8")
                } catch (_: Exception) {
                    rawInvoiceId
                }
                OrderDetailScreen(invoiceId = invoiceId, navController = navController)
            }

            composable(
                route = Screen.CustomerDetail.route,
                arguments = listOf(navArgument("customerId") { type = NavType.StringType })
            ) { backStackEntry ->
                val customerId = backStackEntry.arguments?.getString("customerId") ?: ""
                com.gudangku.admin.ui.screens.orders.CustomerDetailScreen(customerId = customerId, navController = navController)
            }

            composable(Screen.CocokPembelian.route) {
                com.gudangku.admin.ui.screens.stock.CocokPembelianScreen(navController = navController)
            }
            composable(Screen.StokLambat.route) {
                com.gudangku.admin.ui.screens.stock.StokLambatScreen(navController = navController)
            }
            composable(Screen.LaporanProduksi.route) {
                com.gudangku.admin.ui.screens.production.LaporanProduksiScreen(navController = navController)
            }
            composable(Screen.AnalisisCustomer.route) {
                com.gudangku.admin.ui.screens.reports.AnalisisCustomerScreen(navController = navController)
            }
            composable(
                route = Screen.HppCustomer.route,
                arguments = listOf(navArgument("customerId") { type = NavType.StringType; nullable = true; defaultValue = null })
            ) { backStackEntry ->
                com.gudangku.admin.ui.screens.masterlist.HppCustomerScreen(
                    navController = navController,
                    customerAwal = backStackEntry.arguments?.getString("customerId")?.takeIf { it.isNotBlank() && it != "{customerId}" }
                )
            }
            composable(Screen.RekonsiliasiBank.route) {
                com.gudangku.admin.ui.screens.cashflow.RekonsiliasiBankScreen(navController = navController)
            }
            composable(Screen.UmurPiutang.route) {
                com.gudangku.admin.ui.screens.cashflow.UmurPiutangScreen(navController = navController)
            }
            composable(Screen.Prospek.route) {
                com.gudangku.admin.ui.screens.orders.ProspekScreen(navController = navController)
            }
            composable(Screen.CustomerList.route) {
                com.gudangku.admin.ui.screens.orders.CustomerListScreen(
                    navController = navController,
                    onBackClick = { navController.popBackStack() }
                )
            }

            composable(Screen.SuratJalan.route) {
                SuratJalanScreen(navController = navController)
            }

            composable(Screen.ScanSuratJalan.route) {
                ScanSuratJalanScreen(navController = navController)
            }

            composable(
                route = Screen.CreateSuratJalan.route,
                arguments = listOf(navArgument("invoiceId") { type = NavType.StringType })
            ) { backStackEntry ->
                val rawInvoiceId = backStackEntry.arguments?.getString("invoiceId") ?: ""
                val invoiceId = try {
                    java.net.URLDecoder.decode(rawInvoiceId, "UTF-8")
                } catch (_: Exception) {
                    rawInvoiceId
                }
                CreateSuratJalanScreen(invoiceId = invoiceId, navController = navController)
            }

            composable(Screen.Production.route) {
                ProductionScheduleScreen(navController = navController)
            }

            composable(Screen.Cashflow.route) {
                if (currentRole == com.gudangku.admin.auth.UserRole.OPERATOR) {
                    androidx.compose.runtime.LaunchedEffect(Unit) {
                        navController.navigate(Screen.Production.route) {
                            popUpTo(Screen.Cashflow.route) { inclusive = true }
                        }
                    }
                } else {
                    CashflowScreen(navController = navController)
                }
            }

            composable(Screen.HutangPiutang.route) {
                if (currentRole == com.gudangku.admin.auth.UserRole.OPERATOR) {
                    androidx.compose.runtime.LaunchedEffect(Unit) {
                        navController.navigate(Screen.Production.route) {
                            popUpTo(Screen.HutangPiutang.route) { inclusive = true }
                        }
                    }
                } else {
                    val cashflowViewModel: com.gudangku.admin.ui.screens.cashflow.CashflowViewModel = androidx.lifecycle.viewmodel.compose.viewModel()
                    com.gudangku.admin.ui.screens.cashflow.HutangPiutangScreen(
                        viewModel = cashflowViewModel,
                        onBackClick = { navController.popBackStack() }
                    )
                }
            }

            composable(Screen.Reports.route) {
                if (currentRole == com.gudangku.admin.auth.UserRole.OPERATOR) {
                    androidx.compose.runtime.LaunchedEffect(Unit) {
                        navController.navigate(Screen.Production.route) {
                            popUpTo(Screen.Reports.route) { inclusive = true }
                        }
                    }
                } else {
                    ExportReportsScreen(navController = navController)
                }
            }

            composable(Screen.ActivityLog.route) {
                ActivityLogScreen(navController = navController)
            }

            composable(Screen.Settings.route) {
                SettingsScreen(navController = navController)
            }

            composable(Screen.InvoiceSettings.route) {
                InvoiceSettingsScreen(navController = navController)
            }

            composable(Screen.PendingApprovals.route) {
                PendingApprovalsScreen(navController = navController)
            }

            composable(Screen.MasterListBom.route) {
                MasterListBomScreen(
                    navController = navController,
                    onNavigateBack = { navController.popBackStack() },
                    onExportExcel = { navController.navigate(Screen.Reports.route) }
                )
            }

            composable(Screen.PrivacyPolicy.route) {
                com.gudangku.admin.ui.screens.settings.PrivacyPolicyScreen(navController = navController)
            }

            composable(Screen.TermsOfUse.route) {
                com.gudangku.admin.ui.screens.settings.TermsOfUseScreen(navController = navController)
            }
        }
    }
}
