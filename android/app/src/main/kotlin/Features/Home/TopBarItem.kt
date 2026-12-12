package com.owlorchard.hexchess

import androidx.compose.runtime.compositionLocalOf

// ANDROID: the Swift's `TopBarItem` is an item of the system's navigation bar, which places it;
// here `HomeTopBar` lays its own row out, to the places the iPhone's bar puts its items
// (`TopBarInset`). What is left of the file is where those places are.

/// Where the top bar's bare items sit: the iPhone's own places, measured from the iPhone app (an
/// iPhone 17 Pro, December 2026), since it is the system's bar that puts them there.
object TopBarInset {
  /// How much further in from the screen's sides the outermost items are than the system puts
  /// them (`topBarEdge`). It is in the places below already.
  const val side: Double = 8.0

  /// The bare icons' size where the window is a tablet's, larger than a phone's on the larger
  /// screen.
  const val iconOnIPad: Double = 40.0

  /// How much lower the items are than the middle of the bar's row, clear of the status bar.
  const val drop: Double = 8.0

  /// From the status bar's foot to the items' middles: the middle of the iPhone's row, 44 tall,
  /// and the drop.
  const val iconMiddle: Double = 44.0 / 2 + drop

  /// From the page's leading side to the middle of a leading button's icon: the trophy, the way
  /// back, Learn's contents.
  const val leadingMiddle: Double = 57.0

  /// From the page's trailing side to the middle of the settings' gear.
  const val trailingMiddle: Double = 60.0

  /// From the page's leading side to what is shown there for information: the puzzle streak.
  const val leading: Double = 18.5

  /// Between two items at the same side.
  const val gap: Double = 8.0
}

/// A bare top-bar icon's size, where the bar sets one: larger along a tablet's top
/// (`TopBarInset.iconOnIPad`). Nil elsewhere, `TopBarIcon.size`. The Swift's `topBarIconSize`.
val LocalTopBarIconSize = compositionLocalOf<Double?> { null }
