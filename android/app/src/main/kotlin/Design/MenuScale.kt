package com.owlorchard.hexchess

import androidx.compose.runtime.Composable
import androidx.compose.runtime.ReadOnlyComposable
import androidx.compose.runtime.compositionLocalOf
import kotlin.math.max
import kotlin.math.min

/// How much larger than on a phone the Play tab draws its logo, buttons, pickers and the gaps
/// between them.
///
/// The menu is laid out once, at a phone's size, and drawn larger where there is room, so every
/// page keeps its proportions on every screen: 1 on a phone, about 1.5 on a tablet. `PlayTab` works
/// it out from the space it has, the same for each of its pages, and hands it down
/// (`LocalMenuScale`); `MenuButtonLabel`, `MenuOption` and the submenus multiply their sizes by it.
object MenuScale {
  /// The largest it gets: on a 13-inch tablet the buttons are still well inside the screen.
  const val largest: Double = 1.6

  /// The scale for a page of `size`, laid out stacked or side by side. Each layout has a size at
  /// which the tallest page (single player, with a game to resume) fits with room around it; the
  /// menu grows with whichever of the width and height is shorter of it, never shrinks.
  fun scale(`for`: CGSize, sideBySide: Boolean): Double {
    val size = `for`
    val comfortable = if (sideBySide) CGSize(width = 860.0, height = 520.0) else CGSize(width = 440.0, height = 700.0)
    val scale = min(size.width / comfortable.width, size.height / comfortable.height)
    return min(max(scale, 1.0), largest)
  }
}

/// See `MenuScale`: the Swift's `@Environment(\.menuScale)`.
val LocalMenuScale = compositionLocalOf { 1.0 }

/// `LocalMenuScale.current`, by the Swift's name.
val menuScale: Double
  @Composable @ReadOnlyComposable get() = LocalMenuScale.current
