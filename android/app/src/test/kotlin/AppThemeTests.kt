package com.owlorchard.hexchess

import androidx.compose.ui.graphics.Color
import kotlin.math.abs
import kotlin.math.max
import kotlin.math.min
import kotlin.math.pow
import kotlin.math.sqrt
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/// The themes' colours: that each reads where it is drawn, in light and dark mode, so a new theme
/// or a retouched one cannot quietly lose its legal-move dots or its coordinates. The bars are
/// what beige, the first theme, reaches.
class AppThemeTests {
  /// The menu's background: white, and the system's dark grey.
  private val white = RGB(1.0, 1.0, 1.0)
  private val darkGrey = RGB(0x1C / 255.0, 0x1C / 255.0, 0x1E / 255.0)

  /// What is stored is the id: renaming one would lose every player's choice.
  @Test fun theIdsAreTheStoredOnes() {
    assertEquals(listOf("beige", "green", "blue"), AppTheme.all.map { it.rawValue })
    assertNull(AppTheme.fromRaw("walnut"))
  }

  /// Beige is 1.x's board, and what a player who never chooses keeps.
  @Test fun beigeIsTheBoardAsItWas() {
    assertEquals(listOf(RGB(0xE8AB6F), RGB(0xD18B47), RGB(0xFFCE9E)), AppTheme.beige.tiles.map { RGB(it) })
    assertEquals(RGB(0xE8AB6F), RGB(AppTheme.beige.accent))
  }

  @Test fun theThreeShadesStandApart() {
    for (theme in AppTheme.all) {
      val tiles = theme.tiles.map { RGB(it) }
      assertEquals(3, tiles.size)
      for ((a, b) in listOf(0 to 1, 0 to 2, 1 to 2)) assertTrue(theme.name, tiles[a].difference(tiles[b]) > 12)
    }
  }

  /// Over the last move's two tiles the tint shows on every shade, and a legal move's dot shows
  /// on every tile, tinted or not.
  @Test fun theLastMoveAndTheDotsShowOnEveryTile() {
    for (theme in AppTheme.all) {
      val tiles = theme.tiles.map { RGB(it) }
      val lit = tiles.map { over(theme.lastMove, it) }
      for ((tile, tinted) in tiles.zip(lit)) assertTrue(theme.name, tinted.difference(tile) > 20)
      for (tile in tiles + lit) assertTrue(theme.name, over(theme.target, tile).difference(tile) > 15)
    }
  }

  /// The coordinates round the board, and the words of an outlined button or a chosen option.
  @Test fun theWordsReadInLightAndDarkMode() {
    for (theme in AppTheme.all) {
      assertTrue(theme.name, RGB(theme.coordinates(dark = false)).contrast(white) >= 4.5)
      assertTrue(theme.name, RGB(theme.coordinates(dark = true)).contrast(darkGrey) >= 4.5)
      assertTrue(theme.name, RGB(theme.words(dark = false)).contrast(white) >= 4.5)
      assertTrue(theme.name, RGB(theme.words(dark = true)).contrast(darkGrey) >= 4.5)
    }
  }

  /// A filled button's words: white on the accent in light mode, as beige has them, and the dark
  /// grey on it in dark mode.
  @Test fun aFilledButtonsWordsRead() {
    for (theme in AppTheme.all) {
      val accent = RGB(theme.accent)
      assertTrue(theme.name, accent.contrast(white) >= 2)
      assertTrue(theme.name, accent.contrast(darkGrey) >= 4.5)
    }
  }

  /// A colour with its opacity, laid over another.
  private fun over(top: Color, below: RGB): RGB {
    val opacity = top.alpha.toDouble()
    fun mix(top: Double, bottom: Double) = top * opacity + bottom * (1 - opacity)
    val color = RGB(top)
    return RGB(mix(color.red, below.red), mix(color.green, below.green), mix(color.blue, below.blue))
  }

  /// A colour's sRGB components, from 0 to 1.
  private class RGB(val red: Double, val green: Double, val blue: Double) {
    constructor(hex: Int) : this(((hex shr 16) and 0xFF) / 255.0, ((hex shr 8) and 0xFF) / 255.0, (hex and 0xFF) / 255.0)
    constructor(color: Color) : this(color.red.toDouble(), color.green.toDouble(), color.blue.toDouble())

    override fun equals(other: Any?): Boolean =
      other is RGB && abs(red - other.red) < 0.002 && abs(green - other.green) < 0.002 && abs(blue - other.blue) < 0.002

    override fun hashCode(): Int = 0
    override fun toString(): String = "RGB($red, $green, $blue)"

    /// WCAG's contrast ratio, from 1 to 21.
    fun contrast(other: RGB): Double {
      val a = luminance
      val b = other.luminance
      return (max(a, b) + 0.05) / (min(a, b) + 0.05)
    }

    /// How different the two look (CIE76 ΔE in L*a*b*): about 2 is just noticeable; beige's tiles
    /// are 14 apart and more.
    fun difference(other: RGB): Double {
      val a = lab
      val b = other.lab
      return sqrt((a[0] - b[0]) * (a[0] - b[0]) + (a[1] - b[1]) * (a[1] - b[1]) + (a[2] - b[2]) * (a[2] - b[2]))
    }

    private val linear: DoubleArray
      get() {
        fun linear(c: Double) = if (c <= 0.04045) c / 12.92 else ((c + 0.055) / 1.055).pow(2.4)
        return doubleArrayOf(linear(red), linear(green), linear(blue))
      }

    private val luminance: Double
      get() {
        val (r, g, b) = linear
        return 0.2126 * r + 0.7152 * g + 0.0722 * b
      }

    private val lab: DoubleArray
      get() {
        val (r, g, b) = linear
        val x = (0.4124 * r + 0.3576 * g + 0.1805 * b) / 0.95047
        val y = 0.2126 * r + 0.7152 * g + 0.0722 * b
        val z = (0.0193 * r + 0.1192 * g + 0.9505 * b) / 1.08883
        fun f(t: Double) = if (t > 0.008856) t.pow(1.0 / 3) else 7.787 * t + 16.0 / 116
        return doubleArrayOf(116 * f(y) - 16, 500 * (f(x) - f(y)), 200 * (f(y) - f(z)))
      }
  }
}
