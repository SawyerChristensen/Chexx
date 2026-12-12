package com.owlorchard.hexchess

import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.composed
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.unit.dp

/// A line of one of iOS's smaller text styles stands taller on an iPhone than the same words do
/// here: SF leaves more room over and under its letters at small sizes than Android's font does at
/// the same size — a caption's line is 15 points there and 14 here, a subheadline's 19 and 17.5 —
/// so words stacked in a column, or a pane sized by them, come out a point or so shorter a line
/// than the Swift's, and a screen of them short by a good deal more.
///
///     Text("Watch an Ad").font(.headline)
///     Text(L("Watch an Ad"), Modifier.iosLineHeight(Font.headline), font = Font.headline)
///
/// This makes up the difference, half over the words and half under them, for a font that is one
/// of the text styles (`Font.isTextStyle`); any other font is left as it is. It's the first line
/// that differs: iOS spaces a paragraph's lines further apart than that, by the style's leading,
/// which `Text`'s `lineSpacing` gives (the leading less 1.2 of the size), and then a paragraph is
/// short by the same amount as a line.
fun Modifier.iosLineHeight(font: Font): Modifier = composed {
  val ios = IosLineHeight.of(font) ?: return@composed this
  val typeScale = LocalDynamicTypeScale.current
  val density = LocalDensity.current.density
  val room = remember(font, typeScale, density) {
    // The line Android's font stands in at this size: its ascent and descent, as `Text` lays it.
    val metrics = android.graphics.Paint().apply {
      typeface = font.typeface
      textSize = (font.size * typeScale * density).toFloat()
    }.fontMetrics
    (ios * typeScale - (metrics.descent - metrics.ascent) / density) / 2
  }
  if (room > 0) padding(vertical = room.dp) else this
}

object IosLineHeight {
  /// How tall SwiftUI stands one line of each text style at the standard text size, by the style's
  /// size (measured with `ImageRenderer`, 2026-11-28): a caption (12 points) 15, a headline (17) 20.05.
  fun of(font: Font): Double? {
    if (!font.isTextStyle) return null
    return when (font.size) {
      34.0 -> 40.1
      28.0 -> 33.0
      22.0 -> 25.95
      20.0 -> 23.6
      17.0 -> 20.05
      16.0 -> 18.85
      15.0 -> 19.0
      13.0 -> 16.0
      12.0 -> 15.0
      11.0 -> 14.0
      else -> null
    }
  }
}
