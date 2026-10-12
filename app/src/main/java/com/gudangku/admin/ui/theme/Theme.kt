package com.gudangku.admin.ui.theme

import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp

// =========================================================================
// STITCH "CupPrint Admin & Inventory Manager" LIGHT COLOR SCHEME
// =========================================================================
private val LightColorScheme = lightColorScheme(
    primary = StitchPrimary,               // #EF4444 Signal Red
    onPrimary = Color.White,
    primaryContainer = StitchPrimaryContainer,
    onPrimaryContainer = Color(0xFF7F1D1D),
    secondary = StitchSecondary,           // #1F2937 Cool Gray 800
    onSecondary = Color.White,
    secondaryContainer = SurfaceContainerLow,
    onSecondaryContainer = StitchSecondary,
    tertiary = StitchTertiary,             // #FCA5A5
    onTertiary = Color(0xFF450A0A),
    background = StitchNeutralBg,          // #F9FAFB
    onBackground = TextPrimaryLight,       // #1F2937
    surface = StitchSurface,               // #FFFFFF
    onSurface = TextPrimaryLight,
    surfaceVariant = SurfaceContainerLow,  // #F3F4F6
    onSurfaceVariant = TextSecondaryLight, // #6B7280
    outline = BorderLight,                 // #E5E7EB
    outlineVariant = BorderSubtle,         // #F3F4F6
    surfaceTint = Color.Transparent,       // Mencegah warna merah pudar pada elevasi Material 3
    error = Color(0xFFDC2626),
    onError = Color.White
)

// =========================================================================
// STITCH DARK COLOR SCHEME
// =========================================================================
private val DarkColorScheme = darkColorScheme(
    primary = ApexRedLight,                // #EF4444
    onPrimary = Color.White,
    primaryContainer = CardDarkElevated,   // #334155
    onPrimaryContainer = TextPrimary,
    secondary = AccentEmerald,             // #10B981
    onSecondary = Color.White,
    secondaryContainer = CardDark,
    onSecondaryContainer = TextPrimary,
    background = BgDark,                   // #0F172A
    onBackground = TextPrimary,
    surface = CardDark,                    // #1E293B
    onSurface = TextPrimary,
    surfaceVariant = CardDarkElevated,
    onSurfaceVariant = TextSecondary,      // #94A3B8
    outline = BorderDark,                  // #334155
    outlineVariant = Color(0xFF1E293B),
    error = AccentRed,
    onError = Color.White
)

// =========================================================================
// STITCH DESIGN TOKENS — Single Source of Truth for all UI Components
// =========================================================================
object StitchTokens {
    // Spacing scale (8px base rhythm)
    object Spacing {
        val xxs: Dp = 4.dp
        val xs: Dp = 8.dp
        val sm: Dp = 12.dp                 // inline-padding-sm: 0.75rem
        val md: Dp = 16.dp                 // default gap
        val lg: Dp = 20.dp                 // inline-padding-md: 1.25rem
        val xl: Dp = 24.dp                 // stack-gap: 1.5rem
        val xxl: Dp = 32.dp                // container-padding: 2rem
    }

    // Shapes
    val shapes = StitchShapes

    // Typography helper
    val typography = StitchTypography
}

@Composable
fun GudangKuAdminTheme(
    content: @Composable () -> Unit
) {
    val themeMode by ThemeManager.themeMode.collectAsState()
    val isSystemDark = isSystemInDarkTheme()

    val darkTheme = when (themeMode) {
        AppThemeMode.LIGHT -> false
        AppThemeMode.DARK -> true
        AppThemeMode.SYSTEM -> isSystemDark
    }

    val colorScheme = if (darkTheme) DarkColorScheme else LightColorScheme

    MaterialTheme(
        colorScheme = colorScheme,
        typography = Typography,
        shapes = Shapes,
        content = content
    )
}