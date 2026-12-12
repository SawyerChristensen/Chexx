package com.owlorchard.hexchess

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.material3.MaterialTheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.compositionLocalOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color

/// What the home screen sits on: the page (`MaterialTheme.colorScheme.background`), white, or in
/// dark mode Android's very dark grey, whatever the theme.
@Composable
fun MenuBackground(modifier: Modifier = Modifier) {
  Box(modifier.fillMaxSize().background(MaterialTheme.colorScheme.background))
}

/// The same colours, for what is not a view. SwiftUI's `ColorScheme` is a flag here (`dark`), as
/// in `AppTheme`.
object MenuBackground {
  /// The page's colour, for what is filled with it and for the words on what is filled with the
  /// accent in dark mode.
  fun color(dark: Boolean): Color = HexChessColors.page(isDark = dark)

  /// What stands raised off the page, the game-over card: white, or in dark mode a step lighter
  /// than the page's dark grey.
  fun raised(dark: Boolean): Color = if (dark) Color(0xFF232325) else Color.White

  /// What a menu button stands on: the page, or the raised card (`LocalMenuIsRaised`).
  fun color(dark: Boolean, raised: Boolean): Color = if (raised) this.raised(dark) else color(dark)

  /// The pale accent under the menu's text fields.
  fun track(dark: Boolean, theme: AppTheme): Color = theme.accent.opacity(if (dark) 0.18 else 0.13)
}

/// The menu buttons in here stand on the raised card (`MenuBackground.raised`), not the page: the
/// Swift's `menuIsRaised`.
val LocalMenuIsRaised = compositionLocalOf { false }
