package com.owlorchard.hexchess

import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.runtime.Composable
import androidx.compose.ui.graphics.Color

/// The iPhone's system colours, by the names the Swift uses (`Color(.systemGray6)`,
/// `.secondary`, `Color(.separator)`), with the iPhone's own values in light and dark mode: a page
/// ported from the Swift is drawn in the colours it is drawn in there. The one exception is the
/// page itself in dark mode (`systemBackground`), which is `HexChessColors.page`.
///
///     .background(Color(.secondarySystemBackground))     .background(SystemColors.secondarySystemBackground(dark))
///     .foregroundStyle(.secondary)                        color = SystemColors.secondaryLabel(dark)
///
/// `dark` is `isSystemInDarkTheme()`; `SystemColors.current` reads it for you inside a composable.
// ANDROID: no Swift original. `Platform/SwiftUI/Color.kt`'s `Color.secondary` and the like are
// Pocket Poker's, which is always dark: in this app use these.
object SystemColors {
  fun label(dark: Boolean): Color = if (dark) Color.White else Color.Black
  fun secondaryLabel(dark: Boolean): Color = if (dark) Color(0x99EBEBF5) else Color(0x993C3C43)
  fun tertiaryLabel(dark: Boolean): Color = if (dark) Color(0x4DEBEBF5) else Color(0x4D3C3C43)
  fun quaternaryLabel(dark: Boolean): Color = if (dark) Color(0x29EBEBF5) else Color(0x2E3C3C43)

  // ANDROID: the page itself, which in dark mode is Android's dark grey, not the iPhone's black.
  fun systemBackground(dark: Boolean): Color = HexChessColors.page(isDark = dark)
  fun secondarySystemBackground(dark: Boolean): Color = if (dark) Color(0xFF1C1C1E) else Color(0xFFF2F2F7)
  fun tertiarySystemBackground(dark: Boolean): Color = if (dark) Color(0xFF2C2C2E) else Color.White
  fun systemGroupedBackground(dark: Boolean): Color = if (dark) HexChessColors.page(isDark = true) else Color(0xFFF2F2F7)
  fun secondarySystemGroupedBackground(dark: Boolean): Color = if (dark) Color(0xFF1C1C1E) else Color.White
  fun tertiarySystemGroupedBackground(dark: Boolean): Color = if (dark) Color(0xFF2C2C2E) else Color(0xFFF2F2F7)

  fun separator(dark: Boolean): Color = if (dark) Color(0x99545458) else Color(0x4A3C3C43)
  fun opaqueSeparator(dark: Boolean): Color = if (dark) Color(0xFF38383A) else Color(0xFFC6C6C8)

  fun systemGray(dark: Boolean): Color = Color(0xFF8E8E93)
  fun systemGray2(dark: Boolean): Color = if (dark) Color(0xFF636366) else Color(0xFFAEAEB2)
  fun systemGray3(dark: Boolean): Color = if (dark) Color(0xFF48484A) else Color(0xFFC7C7CC)
  fun systemGray4(dark: Boolean): Color = if (dark) Color(0xFF3A3A3C) else Color(0xFFD1D1D6)
  fun systemGray5(dark: Boolean): Color = if (dark) Color(0xFF2C2C2E) else Color(0xFFE5E5EA)
  fun systemGray6(dark: Boolean): Color = if (dark) Color(0xFF1C1C1E) else Color(0xFFF2F2F7)

  fun systemFill(dark: Boolean): Color = if (dark) Color(0x5C787880) else Color(0x33787880)
  fun secondarySystemFill(dark: Boolean): Color = if (dark) Color(0x52787880) else Color(0x29787880)
  fun tertiarySystemFill(dark: Boolean): Color = if (dark) Color(0x3D767680) else Color(0x1F767680)
  fun quaternarySystemFill(dark: Boolean): Color = if (dark) Color(0x2E767680) else Color(0x14747480)

  // The red of iOS 26 and later, measured off the iPhone's Resign button: a touch pinker than the old.
  fun red(dark: Boolean): Color = if (dark) Color(0xFFFF4245) else Color(0xFFFF383C)
  fun orange(dark: Boolean): Color = if (dark) Color(0xFFFF9F0A) else Color(0xFFFF9500)
  fun yellow(dark: Boolean): Color = if (dark) Color(0xFFFFD60A) else Color(0xFFFFCC00)
  fun green(dark: Boolean): Color = if (dark) Color(0xFF30D158) else Color(0xFF34C759)
  fun blue(dark: Boolean): Color = if (dark) Color(0xFF0A84FF) else Color(0xFF007AFF)

  /// Whether the phone is in dark mode: the `dark` every colour here takes.
  val current: Boolean @Composable get() = isSystemInDarkTheme()
}
