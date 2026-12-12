package com.owlorchard.hexchess

import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.ColorScheme
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Shapes
import androidx.compose.material3.Typography
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.lerp
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.em
import androidx.compose.ui.unit.sp

/// The app's look on Android: Material 3 in the chosen `AppTheme`'s colours, light and dark with
/// the phone (PORTING.md §4). No dynamic colour: the app's themes are its identity.
///
/// It wraps `ChosenTheme`, so everything inside reads `LocalAppTheme.current` for the board's
/// colours and `MaterialTheme.colorScheme` for the chrome round it, and a new choice in Settings
/// redraws both at once. What the scheme's roles hold:
///
/// - `primary` is the theme's accent: a page's one filled button, a switch that is on, the icons in
///   the top bar. `onPrimary` is what the iPhone cuts a filled button's words from: white, or in
///   dark mode the page's own colour.
/// - `secondary` is the accent's words (`AppTheme.words(dark:)`): the accent darkened to read on the
///   page in light mode, the accent itself in dark. **Words in the accent's colour on the page are
///   `secondary`, not `primary`**, which is too faint to read there in light mode.
/// - `primaryContainer` and `secondaryContainer` are the accent thinned over the page: a tonal
///   button, the chosen tab's pill, a picker's chosen option.
/// - `background` and `surface` are the menu's page (`MenuBackground`): white, or in dark mode
///   Android's very dark grey. The `surfaceContainer…` steps stand off it a little, with a breath of
///   the accent, for bars and sheets. What the iPhone draws on a system colour (a grouped card's
///   grey, a separator) is drawn on the same one here: `SystemColors`.
@Composable
fun HexChessTheme(content: @Composable () -> Unit) {
  ChosenTheme {
    val theme = LocalAppTheme.current
    val isDark = isSystemInDarkTheme()
    val colors = remember(theme, isDark) { HexChessColors.scheme(theme, isDark) }
    MaterialTheme(colorScheme = colors, typography = HexChessTypography, shapes = HexChessShapes, content = content)
  }
}

/// The Material colours of a theme. Everything is worked out from the theme's own accent and its
/// words, so a new `AppTheme` needs nothing here.
object HexChessColors {
  /// The page everything stands on, the same in every theme, and the window's own colour before
  /// the first frame (`res/values/colors.xml`, `window_background`).
  // White, as the iPhone's (`MenuBackground.color` there). In dark mode the iPhone's page is the
  // system's black; Android's own dark pages are a very dark grey, which is what its users are
  // used to, so that here (Sawyer, December 2026: it need not match the iPhone where Android
  // users expect otherwise).
  fun page(isDark: Boolean): Color = if (isDark) Color(0xFF121212) else Color.White

  /// What is written on the page, and written quietly on it: the iPhone's `.primary` and
  /// `.secondary`, the second as it comes out over the page.
  fun ink(isDark: Boolean): Color = if (isDark) Color.White else Color.Black
  fun quietInk(isDark: Boolean): Color = if (isDark) Color(0xFF8D8D93) else Color(0xFF8A8A8E)

  /// The accent's words: the accent darkened to read on the page, or in dark mode the accent.
  fun words(theme: AppTheme, isDark: Boolean): Color =
    theme.words(dark = isDark)

  fun scheme(theme: AppTheme, isDark: Boolean): ColorScheme {
    val page = page(isDark)
    val ink = ink(isDark)
    val accent = theme.accent
    val words = words(theme, isDark)
    /// The page, a step toward the ink, with a breath of the accent: a bar, a sheet, a card.
    fun raised(step: Float): Color = lerp(lerp(page, ink, step), accent, step * 0.6f)
    /// The accent thinned over the page.
    fun wash(share: Float): Color = lerp(page, accent, share)
    val onWash = if (isDark) lerp(accent, Color.White, 0.55f) else lerp(words, Color.Black, 0.3f)
    val error = if (isDark) Color(0xFFFF6B5E) else Color(0xFFB3261E)
    val base = if (isDark) darkColorScheme() else lightColorScheme()
    return base.copy(
      primary = accent,
      onPrimary = if (isDark) page else Color.White,
      primaryContainer = wash(if (isDark) 0.30f else 0.34f),
      onPrimaryContainer = onWash,
      inversePrimary = if (isDark) theme.words(dark = false) else lerp(accent, Color.White, 0.25f),
      secondary = words,
      onSecondary = if (isDark) page else Color.White,
      secondaryContainer = wash(if (isDark) 0.24f else 0.26f),
      onSecondaryContainer = onWash,
      tertiary = words,
      onTertiary = if (isDark) page else Color.White,
      tertiaryContainer = wash(if (isDark) 0.18f else 0.16f),
      onTertiaryContainer = onWash,
      background = page,
      onBackground = ink,
      surface = page,
      onSurface = ink,
      surfaceVariant = raised(if (isDark) 0.10f else 0.07f),
      onSurfaceVariant = quietInk(isDark),
      surfaceTint = accent,
      inverseSurface = if (isDark) ink else Color(0xFF2C2C2E),
      inverseOnSurface = if (isDark) page else Color.White,
      error = error,
      onError = if (isDark) page else Color.White,
      errorContainer = lerp(page, error, if (isDark) 0.28f else 0.14f),
      onErrorContainer = if (isDark) lerp(error, Color.White, 0.6f) else lerp(error, Color.Black, 0.35f),
      outline = lerp(page, ink, 0.42f),
      outlineVariant = lerp(page, ink, if (isDark) 0.18f else 0.13f),
      scrim = Color.Black,
      surfaceBright = if (isDark) raised(0.16f) else Color.White,
      surfaceDim = if (isDark) page else raised(0.09f),
      surfaceContainerLowest = if (isDark) lerp(page, Color.Black, 0.45f) else Color.White,
      surfaceContainerLow = if (isDark) raised(0.035f) else lerp(page, Color.White, 0.5f),
      surfaceContainer = raised(if (isDark) 0.06f else 0.03f),
      surfaceContainerHigh = raised(if (isDark) 0.09f else 0.055f),
      surfaceContainerHighest = raised(if (isDark) 0.125f else 0.08f),
    )
  }
}

/// The iPhone's text sizes (PORTING.md §4) on Material's scale, in the phone's own typeface, with
/// a bold display for titles:
///
/// | Material | sp | the iPhone's |
/// |---|---|---|
/// | `displayLarge`, `displayMedium`, `displaySmall` | 44, 38, 34 bold | a page's name; `.largeTitle` |
/// | `headlineLarge`, `headlineMedium`, `headlineSmall` | 28, 22, 20 bold | `.title`, `.title2`, `.title3` |
/// | `titleLarge`, `titleMedium`, `titleSmall` | 22, 17, 15 semibold | a bar's title; `.headline`; a row's |
/// | `bodyLarge`, `bodyMedium`, `bodySmall` | 17, 15, 13 | `.body`, `.subheadline`, `.footnote` |
/// | `labelLarge`, `labelMedium`, `labelSmall` | 17, 13, 12 semibold, medium | a button's words; a tab's; `.caption` |
val HexChessTypography: Typography = run {
  fun style(size: Int, weight: FontWeight, line: Int, tracking: Double = 0.0) =
    TextStyle(fontSize = size.sp, fontWeight = weight, lineHeight = line.sp, letterSpacing = tracking.em)
  Typography(
    displayLarge = style(44, FontWeight.Bold, 50, -0.02),
    displayMedium = style(38, FontWeight.Bold, 44, -0.02),
    displaySmall = style(34, FontWeight.Bold, 41, -0.015),
    headlineLarge = style(28, FontWeight.Bold, 34, -0.01),
    headlineMedium = style(22, FontWeight.Bold, 28, -0.005),
    headlineSmall = style(20, FontWeight.Bold, 25),
    titleLarge = style(22, FontWeight.SemiBold, 28),
    titleMedium = style(17, FontWeight.SemiBold, 22),
    titleSmall = style(15, FontWeight.SemiBold, 20),
    bodyLarge = style(17, FontWeight.Normal, 24),
    bodyMedium = style(15, FontWeight.Normal, 21),
    bodySmall = style(13, FontWeight.Normal, 18),
    labelLarge = style(17, FontWeight.SemiBold, 22),
    labelMedium = style(13, FontWeight.Medium, 16, 0.01),
    labelSmall = style(12, FontWeight.Medium, 16, 0.01),
  )
}

/// Large and soft. A button is fully rounded by itself (Material's own); a card, a dialog and a
/// sheet are 28 dp.
val HexChessShapes = Shapes(
  extraSmall = RoundedCornerShape(10.dp),
  small = RoundedCornerShape(14.dp),
  medium = RoundedCornerShape(28.dp),
  large = RoundedCornerShape(28.dp),
  extraLarge = RoundedCornerShape(32.dp),
)
