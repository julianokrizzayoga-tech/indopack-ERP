package com.gudangku.admin.ui.screens.onboarding

import android.content.Context
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.pager.HorizontalPager
import androidx.compose.foundation.pager.rememberPagerState
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.automirrored.filled.ArrowForward
import androidx.compose.material.icons.filled.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.gudangku.admin.R
import com.gudangku.admin.ui.theme.*
import kotlinx.coroutines.launch

object OnboardingPreferences {
    private const val PREF_NAME = "cupprint_prefs"
    private const val KEY_ONBOARDING_COMPLETED = "onboarding_completed"

    fun isOnboardingCompleted(context: Context): Boolean {
        val prefs = context.getSharedPreferences(PREF_NAME, Context.MODE_PRIVATE)
        return prefs.getBoolean(KEY_ONBOARDING_COMPLETED, false)
    }

    fun setOnboardingCompleted(context: Context, completed: Boolean = true) {
        val prefs = context.getSharedPreferences(PREF_NAME, Context.MODE_PRIVATE)
        prefs.edit().putBoolean(KEY_ONBOARDING_COMPLETED, completed).apply()
    }
}

@Composable
fun OnboardingScreen(
    onFinish: () -> Unit
) {
    val context = LocalContext.current
    val coroutineScope = rememberCoroutineScope()
    val pagerState = rememberPagerState(pageCount = { 3 })

    val finishAction = {
        OnboardingPreferences.setOnboardingCompleted(context, true)
        onFinish()
    }

    Scaffold(
        containerColor = MaterialTheme.colorScheme.background
    ) { padding ->
        HorizontalPager(
            state = pagerState,
            modifier = Modifier
                .fillMaxSize()
                .padding(padding)
        ) { page ->
            Column(
                modifier = Modifier
                    .fillMaxSize()
                    .verticalScroll(rememberScrollState())
                    .padding(horizontal = 16.dp, vertical = 12.dp),
                horizontalAlignment = Alignment.CenterHorizontally
            ) {
                when (page) {
                    0 -> OnboardingSlideOne(
                        onSkip = finishAction,
                        onNext = { coroutineScope.launch { pagerState.animateScrollToPage(1) } }
                    )
                    1 -> OnboardingSlideTwo(
                        onSkip = finishAction,
                        onPrev = { coroutineScope.launch { pagerState.animateScrollToPage(0) } },
                        onNext = { coroutineScope.launch { pagerState.animateScrollToPage(2) } }
                    )
                    2 -> OnboardingSlideThree(
                        onFinish = finishAction
                    )
                }
            }
        }
    }
}

@Composable
private fun OnboardingSlideOne(
    onSkip: () -> Unit,
    onNext: () -> Unit
) {
    val isDark = MaterialTheme.colorScheme.background == BgDark
    val cardBg = if (isDark) CardDark else SurfaceContainerLowest
    val subCardBg = if (isDark) CardDarkElevated else SurfaceContainerLow
    val borderCol = if (isDark) BorderDark else BorderLight

    Row(
        modifier = Modifier
            .fillMaxWidth()
            .padding(top = 4.dp, bottom = 12.dp),
        horizontalArrangement = Arrangement.SpaceBetween,
        verticalAlignment = Alignment.CenterVertically
    ) {
        Surface(
            shape = RoundedCornerShape(20.dp),
            color = if (isDark) CardDarkElevated else SurfaceContainer,
            modifier = Modifier.height(28.dp)
        ) {
            Row(
                verticalAlignment = Alignment.CenterVertically,
                modifier = Modifier.padding(horizontal = 10.dp)
            ) {
                Box(
                    modifier = Modifier
                        .size(8.dp)
                        .clip(CircleShape)
                        .background(StitchTertiary)
                )
                Spacer(modifier = Modifier.width(6.dp))
                Text(
                    text = "MODUL GUDANG AKTIF",
                    fontSize = 10.sp,
                    fontWeight = FontWeight.Bold,
                    color = StitchTertiary,
                    letterSpacing = 0.5.sp
                )
            }
        }

        TextButton(onClick = onSkip, contentPadding = PaddingValues(horizontal = 8.dp)) {
            Text(
                text = "Lewati",
                color = if (isDark) TextSecondary else TextSecondaryLight,
                fontWeight = FontWeight.Medium,
                fontSize = 14.sp
            )
        }
    }

    Box(
        modifier = Modifier
            .size(64.dp)
            .shadow(4.dp, RoundedCornerShape(16.dp))
            .clip(RoundedCornerShape(16.dp))
            .background(cardBg),
        contentAlignment = Alignment.Center
    ) {
        Image(
            painter = painterResource(id = R.drawable.logo_cupprint),
            contentDescription = "Logo IndoPack",
            modifier = Modifier.size(48.dp),
            contentScale = ContentScale.Fit
        )
        Box(
            modifier = Modifier
                .align(Alignment.BottomEnd)
                .offset(x = 2.dp, y = 2.dp)
                .size(18.dp)
                .clip(CircleShape)
                .background(ApexRed),
            contentAlignment = Alignment.Center
        ) {
            Icon(
                imageVector = Icons.Default.Inventory2,
                contentDescription = null,
                tint = Color.White,
                modifier = Modifier.size(11.dp)
            )
        }
    }

    Spacer(modifier = Modifier.height(8.dp))
    Text(
        text = "IndoPack Lestari",
        style = MaterialTheme.typography.titleMedium.copy(
            fontWeight = FontWeight.Bold,
            color = MaterialTheme.colorScheme.onBackground
        )
    )
    Text(
        text = "Sistem Manajemen Gudang & Kas Pabrik Kemasan",
        style = MaterialTheme.typography.bodySmall.copy(
            color = if (isDark) TextSecondary else TextSecondaryLight,
            textAlign = TextAlign.Center
        )
    )

    Spacer(modifier = Modifier.height(16.dp))

    Card(
        modifier = Modifier.fillMaxWidth(),
        shape = RoundedCornerShape(16.dp),
        colors = CardDefaults.cardColors(containerColor = subCardBg),
        border = androidx.compose.foundation.BorderStroke(1.dp, borderCol)
    ) {
        Column(modifier = Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.SpaceBetween,
                verticalAlignment = Alignment.CenterVertically
            ) {
                Surface(
                    shape = RoundedCornerShape(20.dp),
                    color = cardBg,
                    shadowElevation = 1.dp
                ) {
                    Row(
                        modifier = Modifier.padding(horizontal = 10.dp, vertical = 4.dp),
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Icon(
                            imageVector = Icons.Default.OfflinePin,
                            contentDescription = null,
                            tint = ApexRed,
                            modifier = Modifier.size(14.dp)
                        )
                        Spacer(modifier = Modifier.width(6.dp))
                        Text(
                            text = "100% Siap Dipakai Offline Tanpa Kuota",
                            fontSize = 10.sp,
                            fontWeight = FontWeight.SemiBold,
                            color = MaterialTheme.colorScheme.onBackground
                        )
                    }
                }
                Box(
                    modifier = Modifier
                        .size(8.dp)
                        .clip(CircleShape)
                        .background(ApexRed)
                )
            }

            Card(
                modifier = Modifier.fillMaxWidth(),
                shape = RoundedCornerShape(12.dp),
                colors = CardDefaults.cardColors(containerColor = cardBg)
            ) {
                Column(modifier = Modifier.padding(12.dp)) {
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.SpaceBetween,
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Text(
                            text = "Kapasitas Stok Tersedia",
                            fontSize = 12.sp,
                            color = if (isDark) TextSecondary else TextSecondaryLight
                        )
                        Surface(
                            shape = RoundedCornerShape(4.dp),
                            color = ApexRedContainer
                        ) {
                            Text(
                                text = "AUDIT OK",
                                color = ApexRedDark,
                                fontSize = 10.sp,
                                fontWeight = FontWeight.Bold,
                                modifier = Modifier.padding(horizontal = 6.dp, vertical = 2.dp)
                            )
                        }
                    }
                    Spacer(modifier = Modifier.height(4.dp))
                    Row(
                        verticalAlignment = Alignment.Bottom,
                        modifier = Modifier.fillMaxWidth()
                    ) {
                        Text(
                            text = "148.500",
                            fontSize = 24.sp,
                            fontWeight = FontWeight.Bold,
                            color = MaterialTheme.colorScheme.onBackground
                        )
                        Text(
                            text = " pcs",
                            fontSize = 13.sp,
                            color = if (isDark) TextSecondary else TextSecondaryLight,
                            modifier = Modifier.padding(bottom = 2.dp, start = 4.dp)
                        )
                        Spacer(modifier = Modifier.weight(1f))
                        Surface(
                            shape = RoundedCornerShape(20.dp),
                            color = StitchTertiaryContainer
                        ) {
                            Text(
                                text = "124 SKU Aktif",
                                color = Color(0xFF121C2A),
                                fontSize = 11.sp,
                                fontWeight = FontWeight.SemiBold,
                                modifier = Modifier.padding(horizontal = 8.dp, vertical = 3.dp)
                            )
                        }
                    }
                }
            }

            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.spacedBy(8.dp)
            ) {
                Card(
                    modifier = Modifier.weight(1f),
                    shape = RoundedCornerShape(10.dp),
                    colors = CardDefaults.cardColors(containerColor = cardBg)
                ) {
                    Column(modifier = Modifier.padding(10.dp)) {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Text("🗑️", fontSize = 13.sp)
                            Spacer(modifier = Modifier.width(4.dp))
                            Text(
                                "Body Cup (PP)",
                                fontSize = 11.sp,
                                fontWeight = FontWeight.SemiBold,
                                color = MaterialTheme.colorScheme.onBackground
                            )
                        }
                        Spacer(modifier = Modifier.height(4.dp))
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Text(
                                "Stok Fisik ",
                                fontSize = 10.sp,
                                color = if (isDark) TextSecondary else TextSecondaryLight
                            )
                            Text(
                                "86.200",
                                fontSize = 12.sp,
                                fontWeight = FontWeight.Bold,
                                color = MaterialTheme.colorScheme.onBackground
                            )
                        }
                        Spacer(modifier = Modifier.height(6.dp))
                        LinearProgressIndicator(
                            progress = { 0.75f },
                            modifier = Modifier
                                .fillMaxWidth()
                                .height(4.dp)
                                .clip(CircleShape),
                            color = ApexRed,
                            trackColor = if (isDark) CardDarkElevated else SurfaceContainer
                        )
                    }
                }

                Card(
                    modifier = Modifier.weight(1f),
                    shape = RoundedCornerShape(10.dp),
                    colors = CardDefaults.cardColors(containerColor = cardBg)
                ) {
                    Column(modifier = Modifier.padding(10.dp)) {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Text("⭕", fontSize = 13.sp)
                            Spacer(modifier = Modifier.width(4.dp))
                            Text(
                                "Tutup (Lid) PP",
                                fontSize = 11.sp,
                                fontWeight = FontWeight.SemiBold,
                                color = MaterialTheme.colorScheme.onBackground
                            )
                        }
                        Spacer(modifier = Modifier.height(4.dp))
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Text(
                                "Stok Fisik ",
                                fontSize = 10.sp,
                                color = if (isDark) TextSecondary else TextSecondaryLight
                            )
                            Text(
                                "62.300",
                                fontSize = 12.sp,
                                fontWeight = FontWeight.Bold,
                                color = MaterialTheme.colorScheme.onBackground
                            )
                        }
                        Spacer(modifier = Modifier.height(6.dp))
                        LinearProgressIndicator(
                            progress = { 0.60f },
                            modifier = Modifier
                                .fillMaxWidth()
                                .height(4.dp)
                                .clip(CircleShape),
                            color = StitchTertiary,
                            trackColor = if (isDark) CardDarkElevated else SurfaceContainer
                        )
                    }
                }
            }

            Surface(
                shape = RoundedCornerShape(8.dp),
                color = if (isDark) CardDarkElevated else SurfaceContainer,
                modifier = Modifier.fillMaxWidth()
            ) {
                Row(
                    modifier = Modifier.padding(vertical = 6.dp, horizontal = 10.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.Center
                ) {
                    Icon(
                        imageVector = Icons.Default.CompareArrows,
                        contentDescription = null,
                        tint = ApexRed,
                        modifier = Modifier.size(16.dp)
                    )
                    Spacer(modifier = Modifier.width(6.dp))
                    Text(
                        text = "Body Cup (PP) & Tutup (Lid) Terdata Terpisah",
                        fontSize = 11.sp,
                        fontWeight = FontWeight.Medium,
                        color = MaterialTheme.colorScheme.onBackground
                    )
                }
            }

            Card(
                modifier = Modifier.fillMaxWidth(),
                shape = RoundedCornerShape(10.dp),
                colors = CardDefaults.cardColors(containerColor = cardBg)
            ) {
                Row(
                    modifier = Modifier.padding(10.dp),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Box(
                        modifier = Modifier
                            .size(34.dp)
                            .clip(CircleShape)
                            .background(ApexRedContainer),
                        contentAlignment = Alignment.Center
                    ) {
                        Icon(
                            imageVector = Icons.Default.Tune,
                            contentDescription = null,
                            tint = ApexRedDark,
                            modifier = Modifier.size(18.dp)
                        )
                    }
                    Spacer(modifier = Modifier.width(10.dp))
                    Column(modifier = Modifier.weight(1f)) {
                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            horizontalArrangement = Arrangement.SpaceBetween
                        ) {
                            Text(
                                text = "Multi-SKU Precision & Mutasi",
                                fontSize = 12.sp,
                                fontWeight = FontWeight.Bold,
                                color = MaterialTheme.colorScheme.onBackground
                            )
                            Surface(
                                shape = RoundedCornerShape(4.dp),
                                color = ApexRedContainer
                            ) {
                                Text(
                                    text = "Limit 1.000 pcs",
                                    fontSize = 9.sp,
                                    fontWeight = FontWeight.Bold,
                                    color = ApexRedDark,
                                    modifier = Modifier.padding(horizontal = 4.dp, vertical = 1.dp)
                                )
                            }
                        }
                        Text(
                            text = "Riwayat mutasi kartu stok digital otomatis & deteksi dini batas aman minimum order tanpa selisih.",
                            fontSize = 10.sp,
                            color = if (isDark) TextSecondary else TextSecondaryLight,
                            maxLines = 2,
                            overflow = TextOverflow.Ellipsis
                        )
                    }
                }
            }
        }
    }

    Spacer(modifier = Modifier.height(20.dp))

    Text(
        text = "Kelola Stok Kemasan Tanpa Selisih",
        style = MaterialTheme.typography.titleLarge.copy(
            fontWeight = FontWeight.Bold,
            color = MaterialTheme.colorScheme.onBackground,
            textAlign = TextAlign.Center
        )
    )
    Spacer(modifier = Modifier.height(6.dp))
    Text(
        text = "Pantau stok cup plastik, lid, dan toples secara real-time. Tiap pergerakan tercatat di kartu stok audit trail otomatis.",
        style = MaterialTheme.typography.bodyMedium.copy(
            color = if (isDark) TextSecondary else TextSecondaryLight,
            textAlign = TextAlign.Center,
            lineHeight = 20.sp
        ),
        modifier = Modifier.padding(horizontal = 12.dp)
    )

    Spacer(modifier = Modifier.height(18.dp))

    Row(
        horizontalArrangement = Arrangement.Center,
        verticalAlignment = Alignment.CenterVertically
    ) {
        Box(
            modifier = Modifier
                .width(24.dp)
                .height(6.dp)
                .clip(CircleShape)
                .background(ApexRed)
        )
        Spacer(modifier = Modifier.width(6.dp))
        Box(
            modifier = Modifier
                .size(6.dp)
                .clip(CircleShape)
                .background(if (isDark) CardDarkElevated else SurfaceContainerHigh)
        )
        Spacer(modifier = Modifier.width(6.dp))
        Box(
            modifier = Modifier
                .size(6.dp)
                .clip(CircleShape)
                .background(if (isDark) CardDarkElevated else SurfaceContainerHigh)
        )
    }

    Spacer(modifier = Modifier.height(18.dp))

    Button(
        onClick = onNext,
        modifier = Modifier
            .fillMaxWidth()
            .height(48.dp),
        shape = RoundedCornerShape(10.dp),
        colors = ButtonDefaults.buttonColors(containerColor = ApexRed)
    ) {
        Text("Lanjut", fontWeight = FontWeight.Bold, fontSize = 15.sp, color = Color.White)
        Spacer(modifier = Modifier.width(6.dp))
        Icon(
            imageVector = Icons.AutoMirrored.Filled.ArrowForward,
            contentDescription = null,
            tint = Color.White,
            modifier = Modifier.size(18.dp)
        )
    }

    Spacer(modifier = Modifier.height(10.dp))
    Text(
        text = "V1.0 • Standar Sistem Pergudangan & Pabrik",
        fontSize = 11.sp,
        color = if (isDark) TextTertiary else TextTertiaryLight
    )
    Spacer(modifier = Modifier.height(10.dp))
}

@Composable
private fun OnboardingSlideTwo(
    onSkip: () -> Unit,
    onPrev: () -> Unit,
    onNext: () -> Unit
) {
    val isDark = MaterialTheme.colorScheme.background == BgDark
    val cardBg = if (isDark) CardDark else SurfaceContainerLowest
    val subCardBg = if (isDark) CardDarkElevated else SurfaceContainerLow
    val borderCol = if (isDark) BorderDark else BorderLight

    Row(
        modifier = Modifier
            .fillMaxWidth()
            .padding(top = 4.dp, bottom = 12.dp),
        horizontalArrangement = Arrangement.SpaceBetween,
        verticalAlignment = Alignment.CenterVertically
    ) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Image(
                painter = painterResource(id = R.drawable.logo_cupprint),
                contentDescription = null,
                modifier = Modifier
                    .size(32.dp)
                    .clip(RoundedCornerShape(8.dp))
            )
            Spacer(modifier = Modifier.width(8.dp))
            Column {
                Text(
                    "IndoPack Lestari",
                    fontSize = 13.sp,
                    fontWeight = FontWeight.Bold,
                    color = MaterialTheme.colorScheme.onBackground
                )
                Text(
                    "B2B Manufacturing Suite",
                    fontSize = 10.sp,
                    color = if (isDark) TextSecondary else TextSecondaryLight
                )
            }
        }
        TextButton(onClick = onSkip, contentPadding = PaddingValues(horizontal = 8.dp)) {
            Text(
                "Lewati",
                color = if (isDark) TextSecondary else TextSecondaryLight,
                fontWeight = FontWeight.Medium,
                fontSize = 14.sp
            )
        }
    }

    Card(
        modifier = Modifier.fillMaxWidth(),
        shape = RoundedCornerShape(16.dp),
        colors = CardDefaults.cardColors(containerColor = cardBg),
        border = androidx.compose.foundation.BorderStroke(1.dp, borderCol)
    ) {
        Column(modifier = Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.SpaceBetween,
                verticalAlignment = Alignment.CenterVertically
            ) {
                Surface(
                    shape = RoundedCornerShape(20.dp),
                    color = ApexRedContainer
                ) {
                    Row(
                        modifier = Modifier.padding(horizontal = 8.dp, vertical = 3.dp),
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Box(
                            modifier = Modifier
                                .size(6.dp)
                                .clip(CircleShape)
                                .background(ApexRed)
                        )
                        Spacer(modifier = Modifier.width(5.dp))
                        Text(
                            "OTOMASI RELASI 1:1",
                            fontSize = 9.sp,
                            fontWeight = FontWeight.Bold,
                            color = ApexRedDark
                        )
                    }
                }
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Icon(
                        imageVector = Icons.Default.OfflinePin,
                        contentDescription = null,
                        tint = StitchTertiary,
                        modifier = Modifier.size(14.dp)
                    )
                    Spacer(modifier = Modifier.width(4.dp))
                    Text(
                        "Offline-Ready Sync",
                        fontSize = 10.sp,
                        fontWeight = FontWeight.SemiBold,
                        color = StitchTertiary
                    )
                }
            }

            Card(
                modifier = Modifier.fillMaxWidth(),
                shape = RoundedCornerShape(8.dp),
                colors = CardDefaults.cardColors(containerColor = subCardBg)
            ) {
                Column(modifier = Modifier.padding(10.dp)) {
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.SpaceBetween,
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Icon(
                                imageVector = Icons.Default.Receipt,
                                contentDescription = null,
                                tint = ApexRed,
                                modifier = Modifier.size(15.dp)
                            )
                            Spacer(modifier = Modifier.width(4.dp))
                            Text(
                                "INV/IPL/08/26/0491",
                                fontSize = 11.sp,
                                fontWeight = FontWeight.Bold,
                                color = MaterialTheme.colorScheme.onBackground
                            )
                        }
                        Surface(
                            shape = RoundedCornerShape(10.dp),
                            color = if (isDark) CardDark else SurfaceContainerLowest
                        ) {
                            Text(
                                "LUNAS",
                                fontSize = 9.sp,
                                fontWeight = FontWeight.Bold,
                                color = MaterialTheme.colorScheme.onBackground,
                                modifier = Modifier.padding(horizontal = 6.dp, vertical = 2.dp)
                            )
                        }
                    }
                    Spacer(modifier = Modifier.height(4.dp))
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.SpaceBetween
                    ) {
                        Text("Pelanggan B2B", fontSize = 10.sp, color = if (isDark) TextSecondary else TextSecondaryLight)
                        Text("PT Makmur Jaya Abadi", fontSize = 10.sp, fontWeight = FontWeight.SemiBold, color = MaterialTheme.colorScheme.onBackground)
                    }
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.SpaceBetween
                    ) {
                        Text("SKU Pesanan", fontSize = 10.sp, color = if (isDark) TextSecondary else TextSecondaryLight)
                        Text("Paper Cup 8oz Double Wall", fontSize = 10.sp, fontWeight = FontWeight.SemiBold, color = MaterialTheme.colorScheme.onBackground)
                    }
                }
            }

            Box(
                modifier = Modifier.fillMaxWidth(),
                contentAlignment = Alignment.Center
            ) {
                Box(
                    modifier = Modifier
                        .size(30.dp)
                        .clip(CircleShape)
                        .background(ApexRed),
                    contentAlignment = Alignment.Center
                ) {
                    Icon(
                        imageVector = Icons.Default.Autorenew,
                        contentDescription = null,
                        tint = Color.White,
                        modifier = Modifier.size(18.dp)
                    )
                }
            }

            Card(
                modifier = Modifier.fillMaxWidth(),
                shape = RoundedCornerShape(8.dp),
                colors = CardDefaults.cardColors(containerColor = subCardBg)
            ) {
                Column(modifier = Modifier.padding(10.dp)) {
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.SpaceBetween,
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Icon(
                                imageVector = Icons.Default.LocalShipping,
                                contentDescription = null,
                                tint = StitchTertiary,
                                modifier = Modifier.size(15.dp)
                            )
                            Spacer(modifier = Modifier.width(4.dp))
                            Text(
                                "OUT/IPL/08/26/00142",
                                fontSize = 11.sp,
                                fontWeight = FontWeight.Bold,
                                color = MaterialTheme.colorScheme.onBackground
                            )
                        }
                        Surface(
                            shape = RoundedCornerShape(10.dp),
                            color = ApexRedContainer
                        ) {
                            Text(
                                "Auto-Generated",
                                fontSize = 9.sp,
                                fontWeight = FontWeight.Bold,
                                color = ApexRedDark,
                                modifier = Modifier.padding(horizontal = 6.dp, vertical = 2.dp)
                            )
                        }
                    }
                    Spacer(modifier = Modifier.height(4.dp))
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.SpaceBetween
                    ) {
                        Text("Tujuan Ekspedisi", fontSize = 10.sp, color = if (isDark) TextSecondary else TextSecondaryLight)
                        Text("Gudang Distribusi Utama", fontSize = 10.sp, fontWeight = FontWeight.SemiBold, color = MaterialTheme.colorScheme.onBackground)
                    }
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.SpaceBetween
                    ) {
                        Text("Alokasi Stok Fisik", fontSize = 10.sp, color = if (isDark) TextSecondary else TextSecondaryLight)
                        Text("Langsung Terpotong Gudang", fontSize = 10.sp, fontWeight = FontWeight.Bold, color = ApexRed)
                    }
                }
            }

            Card(
                modifier = Modifier.fillMaxWidth(),
                shape = RoundedCornerShape(8.dp),
                colors = CardDefaults.cardColors(containerColor = subCardBg)
            ) {
                Row(modifier = Modifier.padding(8.dp), verticalAlignment = Alignment.CenterVertically) {
                    Box(
                        modifier = Modifier
                            .size(28.dp)
                            .clip(RoundedCornerShape(6.dp))
                            .background(ApexRedContainer),
                        contentAlignment = Alignment.Center
                    ) {
                        Icon(Icons.Default.Palette, contentDescription = null, tint = ApexRedDark, modifier = Modifier.size(16.dp))
                    }
                    Spacer(modifier = Modifier.width(8.dp))
                    Column {
                        Text("Cetak Sablon Custom (Pantone 186C Solid Red)", fontSize = 10.sp, fontWeight = FontWeight.Bold, color = MaterialTheme.colorScheme.onBackground)
                        Text("Validasi MOQ 1.000 pcs terkunci presisi sesuai toleransi mesin", fontSize = 9.sp, color = if (isDark) TextSecondary else TextSecondaryLight)
                    }
                }
            }

            Card(
                modifier = Modifier.fillMaxWidth(),
                shape = RoundedCornerShape(8.dp),
                colors = CardDefaults.cardColors(containerColor = subCardBg)
            ) {
                Row(modifier = Modifier.padding(8.dp), verticalAlignment = Alignment.CenterVertically) {
                    Box(
                        modifier = Modifier
                            .size(28.dp)
                            .clip(RoundedCornerShape(6.dp))
                            .background(StitchTertiaryContainer),
                        contentAlignment = Alignment.Center
                    ) {
                        Icon(Icons.Default.PictureAsPdf, contentDescription = null, tint = Color(0xFF121C2A), modifier = Modifier.size(16.dp))
                    }
                    Spacer(modifier = Modifier.width(8.dp))
                    Column {
                        Text("Format Standar Dokumen Resmi Pabrik", fontSize = 10.sp, fontWeight = FontWeight.Bold, color = MaterialTheme.colorScheme.onBackground)
                        Text("Mendukung 4 Tanda Tangan Logistik & Verifikasi Surat Jalan", fontSize = 9.sp, color = if (isDark) TextSecondary else TextSecondaryLight)
                    }
                }
            }
        }
    }

    Spacer(modifier = Modifier.height(14.dp))

    Surface(
        shape = RoundedCornerShape(4.dp),
        color = if (isDark) CardDarkElevated else SurfaceContainer
    ) {
        Text(
            text = "LANGKAH 2 DARI 3",
            fontSize = 9.sp,
            fontWeight = FontWeight.Bold,
            color = if (isDark) TextSecondary else TextSecondaryLight,
            modifier = Modifier.padding(horizontal = 6.dp, vertical = 2.dp)
        )
    }

    Spacer(modifier = Modifier.height(6.dp))

    Text(
        text = "Faktur Kilat, Surat Jalan Seketika",
        style = MaterialTheme.typography.titleLarge.copy(
            fontWeight = FontWeight.Bold,
            color = MaterialTheme.colorScheme.onBackground,
            textAlign = TextAlign.Center
        )
    )
    Spacer(modifier = Modifier.height(6.dp))
    Text(
        text = "Buat pesanan B2B langsung memotong stok gudang. Terbitkan Surat Jalan relasi 1:1 dan cetak PDF resmi langsung ke printer Bluetooth atau dokumen kantor.",
        style = MaterialTheme.typography.bodyMedium.copy(
            color = if (isDark) TextSecondary else TextSecondaryLight,
            textAlign = TextAlign.Center,
            lineHeight = 20.sp
        ),
        modifier = Modifier.padding(horizontal = 12.dp)
    )

    Spacer(modifier = Modifier.height(12.dp))

    Surface(
        shape = RoundedCornerShape(8.dp),
        color = subCardBg,
        modifier = Modifier.fillMaxWidth()
    ) {
        Row(
            modifier = Modifier.padding(vertical = 6.dp, horizontal = 10.dp),
            verticalAlignment = Alignment.CenterVertically
        ) {
            Icon(Icons.Default.Print, contentDescription = null, tint = ApexRed, modifier = Modifier.size(16.dp))
            Spacer(modifier = Modifier.width(8.dp))
            Column(modifier = Modifier.weight(1f)) {
                Text("Printer Termal & Dokumen A4", fontSize = 10.sp, fontWeight = FontWeight.Bold, color = MaterialTheme.colorScheme.onBackground)
                Text("Cetak via Bluetooth ESC/POS tanpa kuota internet", fontSize = 9.sp, color = if (isDark) TextSecondary else TextSecondaryLight)
            }
            Icon(Icons.Default.CheckCircle, contentDescription = null, tint = StitchTertiary, modifier = Modifier.size(14.dp))
        }
    }

    Spacer(modifier = Modifier.height(14.dp))

    Row(
        horizontalArrangement = Arrangement.Center,
        verticalAlignment = Alignment.CenterVertically
    ) {
        Box(modifier = Modifier.size(6.dp).clip(CircleShape).background(if (isDark) CardDarkElevated else SurfaceContainerHigh))
        Spacer(modifier = Modifier.width(6.dp))
        Box(modifier = Modifier.width(24.dp).height(6.dp).clip(CircleShape).background(ApexRed))
        Spacer(modifier = Modifier.width(6.dp))
        Box(modifier = Modifier.size(6.dp).clip(CircleShape).background(if (isDark) CardDarkElevated else SurfaceContainerHigh))
    }

    Spacer(modifier = Modifier.height(16.dp))

    Row(
        modifier = Modifier.fillMaxWidth(),
        horizontalArrangement = Arrangement.spacedBy(10.dp)
    ) {
        OutlinedButton(
            onClick = onPrev,
            shape = RoundedCornerShape(10.dp),
            modifier = Modifier.weight(1f).height(48.dp),
            border = androidx.compose.foundation.BorderStroke(1.dp, borderCol)
        ) {
            Icon(Icons.AutoMirrored.Filled.ArrowBack, contentDescription = null, modifier = Modifier.size(16.dp))
            Spacer(modifier = Modifier.width(4.dp))
            Text("Kembali", fontSize = 14.sp, fontWeight = FontWeight.SemiBold)
        }

        Button(
            onClick = onNext,
            shape = RoundedCornerShape(10.dp),
            modifier = Modifier.weight(1.5f).height(48.dp),
            colors = ButtonDefaults.buttonColors(containerColor = ApexRed)
        ) {
            Text("Lanjut", fontWeight = FontWeight.Bold, fontSize = 15.sp, color = Color.White)
            Spacer(modifier = Modifier.width(6.dp))
            Icon(Icons.AutoMirrored.Filled.ArrowForward, contentDescription = null, tint = Color.White, modifier = Modifier.size(16.dp))
        }
    }
}

@Composable
private fun OnboardingSlideThree(
    onFinish: () -> Unit
) {
    val isDark = MaterialTheme.colorScheme.background == BgDark
    val cardBg = if (isDark) CardDark else SurfaceContainerLowest
    val subCardBg = if (isDark) CardDarkElevated else SurfaceContainerLow
    val borderCol = if (isDark) BorderDark else BorderLight

    Row(
        modifier = Modifier
            .fillMaxWidth()
            .padding(top = 4.dp, bottom = 12.dp),
        horizontalArrangement = Arrangement.Center,
        verticalAlignment = Alignment.CenterVertically
    ) {
        Image(
            painter = painterResource(id = R.drawable.logo_cupprint),
            contentDescription = null,
            modifier = Modifier.size(30.dp).clip(RoundedCornerShape(8.dp))
        )
        Spacer(modifier = Modifier.width(8.dp))
        Column(horizontalAlignment = Alignment.Start) {
            Row {
                Text("IndoPack ", fontSize = 15.sp, fontWeight = FontWeight.Bold, color = MaterialTheme.colorScheme.onBackground)
                Text("Lestari", fontSize = 15.sp, fontWeight = FontWeight.Bold, color = ApexRed)
            }
            Text("SISTEM PERGUDANGAN & KASIR MANDIRI", fontSize = 9.sp, fontWeight = FontWeight.SemiBold, color = if (isDark) TextSecondary else TextSecondaryLight, letterSpacing = 0.5.sp)
        }
    }

    Card(
        modifier = Modifier.fillMaxWidth(),
        shape = RoundedCornerShape(16.dp),
        colors = CardDefaults.cardColors(containerColor = cardBg),
        border = androidx.compose.foundation.BorderStroke(1.dp, borderCol)
    ) {
        Column(modifier = Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.SpaceBetween,
                verticalAlignment = Alignment.CenterVertically
            ) {
                Column {
                    Text(
                        "SALDO KAS RIIL TERVERIFIKASI",
                        fontSize = 10.sp,
                        fontWeight = FontWeight.Bold,
                        color = if (isDark) TextSecondary else TextSecondaryLight,
                        letterSpacing = 0.5.sp
                    )
                    Spacer(modifier = Modifier.height(2.dp))
                    Text(
                        "Rp 42.850.000",
                        fontSize = 24.sp,
                        fontWeight = FontWeight.Bold,
                        color = MaterialTheme.colorScheme.onBackground
                    )
                }
                Surface(
                    shape = RoundedCornerShape(20.dp),
                    color = StitchTertiaryContainer
                ) {
                    Row(
                        modifier = Modifier.padding(horizontal = 8.dp, vertical = 4.dp),
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Icon(Icons.Default.CheckCircle, contentDescription = null, tint = StitchTertiary, modifier = Modifier.size(13.dp))
                        Spacer(modifier = Modifier.width(4.dp))
                        Text("Fisik Cocok", fontSize = 10.sp, fontWeight = FontWeight.Bold, color = Color(0xFF121C2A))
                    }
                }
            }

            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.spacedBy(8.dp)
            ) {
                Card(
                    modifier = Modifier.weight(1f),
                    shape = RoundedCornerShape(8.dp),
                    colors = CardDefaults.cardColors(containerColor = subCardBg)
                ) {
                    Column(modifier = Modifier.padding(10.dp)) {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Icon(Icons.Default.ArrowDownward, contentDescription = null, tint = StitchTertiary, modifier = Modifier.size(14.dp))
                            Spacer(modifier = Modifier.width(4.dp))
                            Text("Kas Masuk", fontSize = 10.sp, fontWeight = FontWeight.SemiBold, color = StitchTertiary)
                        }
                        Spacer(modifier = Modifier.height(4.dp))
                        Text("+Rp 18.500.000", fontSize = 13.sp, fontWeight = FontWeight.Bold, color = MaterialTheme.colorScheme.onBackground)
                        Text("DP & Pelunasan Nota", fontSize = 9.sp, color = if (isDark) TextSecondary else TextSecondaryLight)
                    }
                }

                Card(
                    modifier = Modifier.weight(1f),
                    shape = RoundedCornerShape(8.dp),
                    colors = CardDefaults.cardColors(containerColor = subCardBg)
                ) {
                    Column(modifier = Modifier.padding(10.dp)) {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Icon(Icons.Default.ArrowUpward, contentDescription = null, tint = ApexRed, modifier = Modifier.size(14.dp))
                            Spacer(modifier = Modifier.width(4.dp))
                            Text("Kas Keluar", fontSize = 10.sp, fontWeight = FontWeight.SemiBold, color = ApexRed)
                        }
                        Spacer(modifier = Modifier.height(4.dp))
                        Text("-Rp 5.650.000", fontSize = 13.sp, fontWeight = FontWeight.Bold, color = MaterialTheme.colorScheme.onBackground)
                        Text("Bahan, BBM & Upah", fontSize = 9.sp, color = if (isDark) TextSecondary else TextSecondaryLight)
                    }
                }
            }

            Surface(
                shape = RoundedCornerShape(8.dp),
                color = if (isDark) CardDarkElevated else SurfaceContainer,
                modifier = Modifier.fillMaxWidth()
            ) {
                Row(
                    modifier = Modifier.padding(10.dp),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Box(
                        modifier = Modifier
                            .size(36.dp)
                            .clip(RoundedCornerShape(8.dp))
                            .background(StitchTertiary),
                        contentAlignment = Alignment.Center
                    ) {
                        Icon(Icons.Default.TableView, contentDescription = null, tint = Color.White, modifier = Modifier.size(20.dp))
                    }
                    Spacer(modifier = Modifier.width(10.dp))
                    Column(modifier = Modifier.weight(1f)) {
                        Text("Ekspor Standar Excel (.xlsx)", fontSize = 11.sp, fontWeight = FontWeight.Bold, color = MaterialTheme.colorScheme.onBackground)
                        Text("Data Master, Rekap Mutasi & Kartu Stok", fontSize = 9.sp, color = if (isDark) TextSecondary else TextSecondaryLight)
                    }
                    Icon(Icons.Default.FileDownloadDone, contentDescription = null, tint = ApexRed, modifier = Modifier.size(18.dp))
                }
            }

            Surface(
                shape = RoundedCornerShape(8.dp),
                color = subCardBg,
                modifier = Modifier.fillMaxWidth()
            ) {
                Row(
                    modifier = Modifier.padding(horizontal = 10.dp, vertical = 6.dp),
                    horizontalArrangement = Arrangement.SpaceBetween,
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Icon(Icons.Default.VerifiedUser, contentDescription = null, tint = ApexRed, modifier = Modifier.size(13.dp))
                        Spacer(modifier = Modifier.width(4.dp))
                        Text("Data Tersimpan Aman", fontSize = 9.sp, fontWeight = FontWeight.Medium, color = MaterialTheme.colorScheme.onBackground)
                    }
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Icon(Icons.Default.WifiOff, contentDescription = null, tint = if (isDark) TextSecondary else TextSecondaryLight, modifier = Modifier.size(13.dp))
                        Spacer(modifier = Modifier.width(4.dp))
                        Text("Tanpa Kuota", fontSize = 9.sp, color = if (isDark) TextSecondary else TextSecondaryLight)
                    }
                }
            }
        }
    }

    Spacer(modifier = Modifier.height(18.dp))

    Text(
        text = "Transparansi Arus Kas & Laporan Siap Audit",
        style = MaterialTheme.typography.titleLarge.copy(
            fontWeight = FontWeight.Bold,
            color = MaterialTheme.colorScheme.onBackground,
            textAlign = TextAlign.Center
        )
    )
    Spacer(modifier = Modifier.height(6.dp))
    Text(
        text = "Pantau saldo kas fisik riil, catat pengeluaran operasional per kategori, dan ekspor laporan pembukuan resmi format Excel kapan saja.",
        style = MaterialTheme.typography.bodyMedium.copy(
            color = if (isDark) TextSecondary else TextSecondaryLight,
            textAlign = TextAlign.Center,
            lineHeight = 20.sp
        ),
        modifier = Modifier.padding(horizontal = 12.dp)
    )

    Spacer(modifier = Modifier.height(14.dp))

    Row(
        horizontalArrangement = Arrangement.Center,
        verticalAlignment = Alignment.CenterVertically
    ) {
        Box(modifier = Modifier.size(6.dp).clip(CircleShape).background(if (isDark) CardDarkElevated else SurfaceContainerHigh))
        Spacer(modifier = Modifier.width(6.dp))
        Box(modifier = Modifier.size(6.dp).clip(CircleShape).background(if (isDark) CardDarkElevated else SurfaceContainerHigh))
        Spacer(modifier = Modifier.width(6.dp))
        Box(modifier = Modifier.width(24.dp).height(6.dp).clip(CircleShape).background(ApexRed))
    }

    Spacer(modifier = Modifier.height(16.dp))

    Button(
        onClick = onFinish,
        modifier = Modifier
            .fillMaxWidth()
            .height(48.dp),
        shape = RoundedCornerShape(10.dp),
        colors = ButtonDefaults.buttonColors(containerColor = ApexRed)
    ) {
        Text("Mulai Kelola Gudang", fontWeight = FontWeight.Bold, fontSize = 15.sp, color = Color.White)
        Spacer(modifier = Modifier.width(6.dp))
        Icon(Icons.Default.Login, contentDescription = null, tint = Color.White, modifier = Modifier.size(18.dp))
    }

    Spacer(modifier = Modifier.height(12.dp))

    Row(
        modifier = Modifier
            .clickable { onFinish() }
            .padding(4.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Icon(Icons.Default.UploadFile, contentDescription = null, tint = ApexRed, modifier = Modifier.size(15.dp))
        Spacer(modifier = Modifier.width(4.dp))
        Text(
            "Impor Data Awal dari Excel (.xlsx)",
            fontSize = 11.sp,
            fontWeight = FontWeight.SemiBold,
            color = ApexRed
        )
    }

    Spacer(modifier = Modifier.height(8.dp))
    Text(
        text = "• Offline Engine • Privasi Data Terjamin",
        fontSize = 10.sp,
        color = if (isDark) TextTertiary else TextTertiaryLight
    )
    Spacer(modifier = Modifier.height(10.dp))
}