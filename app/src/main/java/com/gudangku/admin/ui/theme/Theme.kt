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
    primary = ApexRed,                     // #B91C1C Industrial Crimson
    onPrimary = Color.White,
    primaryContainer = ApexRedContainer,   // #FEE2E2
    onPrimaryContainer = ApexRedDark,      // #7F1D1D
    secondary = StitchSecondary,           // #0F172A Slate 900
    onSecondary = Color.White,
    secondaryContainer = SurfaceContainerLow,
    onSecondaryContainer = StitchSecondary,
    tertiary = StitchTertiary,             // #059669 Emerald 600
    onTertiary = Color.White,
    tertiaryContainer = StitchTertiaryContainer,
    onTertiaryContainer = StitchTertiaryDark,
    background = StitchNeutralBg,          // #F1F5F9 Slate 100
    onBackground = TextPrimaryLight,       // #0F172A Slate 900
    surface = StitchSurface,               // #FFFFFF Pure White
    onSurface = TextPrimaryLight,
    surfaceVariant = SurfaceContainerLow,  // #F8FAFC Slate 50
    onSurfaceVariant = TextSecondaryLight, // #475569 Slate 600
    outline = BorderLight,                 // #E2E8F0 Slate 200
    outlineVariant = BorderSubtle,         // #F1F5F9 Slate 100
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
    primaryContainer = CardDarkElevated,   // #1E293B
    onPrimaryContainer = TextPrimary,
    secondary = AccentEmerald,             // #10B981
    onSecondary = Color.White,
    secondaryContainer = CardDark,
    onSecondaryContainer = TextPrimary,
    tertiary = StitchTertiaryLight,
    onTertiary = Color(0xFF064E3B),
    background = BgDark,                   // #090D16
    onBackground = TextPrimary,
    surface = CardDark,                    // #111827
    onSurface = TextPrimary,
    surfaceVariant = CardDarkElevated,     // #1E293B
    onSurfaceVariant = TextSecondary,      // #94A3B8
    outline = BorderDark,                  // #1E293B
    outlineVariant = Color(0xFF1E293B),
    surfaceTint = Color.Transparent,
    error = AccentRed,
    onError = Color.White
)

// =========================================================================
// STITCH DESIGN TOKENS — Single Source of Truth for all UI Components
// =========================================================================
object StitchTokens {
    // Spacing scale (Strict 4dp / 8dp grid rhythm)
    object Spacing {
        val xxs: Dp = 4.dp                 // Micro gap (icon-to-label, tight vertical stack)
        val xs: Dp = 8.dp                  // Small gap (chip spacing, sub-card internal gap)
        val sm: Dp = 12.dp                 // Medium-small (compact card padding, grid item gap)
        val md: Dp = 16.dp                 // Base rhythm (screen horizontal margin, standard card padding)
        val lg: Dp = 20.dp                 // Section separation
        val xl: Dp = 24.dp                 // Major block separation
        val xxl: Dp = 32.dp                // Page bottom breathing room

        val screenHorizontal: Dp = 16.dp
        val sectionGap: Dp = 16.dp
        val cardPadding: Dp = 16.dp
        val cardPaddingCompact: Dp = 12.dp
        val gridGap: Dp = 10.dp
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