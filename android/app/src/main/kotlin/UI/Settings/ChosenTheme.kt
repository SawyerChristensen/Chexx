package com.owlorchard.hexchess

import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.staticCompositionLocalOf

/// What the board and what goes with it are drawn in: the Swift's `@Environment(\.appTheme)`. The
/// app sets it from the player's choice (`ChosenTheme`); elsewhere (a preview) it is beige.
val LocalAppTheme = staticCompositionLocalOf<AppTheme> { AppTheme.beige }

/// Draws `content` and everything it shows in the theme chosen in Settings, and redraws it the
/// moment another is chosen: the Swift's `themed()`. On the app's window.
///
/// The stored choice (`SharedSetting.theme`) goes into the composition, where every view that
/// draws the board or the accent reads it (`LocalAppTheme.current`). The tint of the system's own
/// controls is Material's colour scheme, which `HexChessTheme` makes from the same theme. An id
/// this version does not know reads as beige.
@Composable
fun ChosenTheme(content: @Composable () -> Unit) {
  val theme by rememberTheme()
  CompositionLocalProvider(LocalAppTheme provides theme, content = content)
}

/// The theme chosen in Settings, for what is not a view and reads it once. Beige if none is
/// chosen, or one this version does not know. (`AppTheme.chosen(in:)`: `in` is Kotlin's own word.)
fun AppTheme.Companion.chosen(defaults: UserDefaults = UserDefaults.standard): AppTheme = try {
  AppTheme.fromRaw(defaults.string(forKey = SharedSetting.theme.name)) ?: AppTheme.beige
} catch (_: Exception) {
  // No preferences to read (a `@Preview`).
  AppTheme.beige
}
