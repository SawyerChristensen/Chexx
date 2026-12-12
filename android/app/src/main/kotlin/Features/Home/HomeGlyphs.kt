package com.owlorchard.hexchess

import androidx.compose.material3.LocalContentColor
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color

// ANDROID: no Swift original. The iPhone's bars and settings show SF Symbols, which are Apple's.
// Here each is one of Google's Material icons (`Symbols.vector`), asked for by the name the Swift
// gives, and drawn large: Sawyer found Material's own 24 points far too small in these bars
// (December 2026), so the top bar's stand about as large as the iPhone's do.

/// An icon of the home screen's bars, or of a settings row, by the name the Swift asks for: its
/// ink as large as `HomeGlyphs.reach` says, times `scale`, and no room round it, so whoever lays
/// it out places the drawing itself. A name with no icon takes no room.
@Composable
fun HomeGlyph(name: String, modifier: Modifier = Modifier, scale: Double = 1.0, color: Color = LocalContentColor.current) {
  InkedSymbol(HomeGlyphs.icon(name), reach = HomeGlyphs.reach(name) * scale, modifier = modifier, color = color)
}

object HomeGlyphs {
  /// The icon drawn for `name`. The top bar's way back is Android's arrow, not the iPhone's
  /// chevron.
  fun icon(name: String): String = if (name == "chevron.backward") "arrow.backward" else name

  /// How large each is drawn: the longer side of its ink, in points.
  fun reach(name: String): Double = when (name) {
    // The top bar's.
    "trophy.fill" -> 42.0
    "gearshape.fill", "gearshape" -> 44.0
    "chevron.backward" -> 32.0
    "list.bullet" -> 40.0
    "gamecontroller.fill" -> 46.0
    // The close button's cross.
    "xmark" -> 13.0
    // A settings row's, beside the body's 17 points.
    "music.note" -> 19.0
    else -> 21.0
  }

  /// The room an icon's ink takes, in points.
  fun size(name: String): Size = Inked.extent(icon(name), reach(name))
}
