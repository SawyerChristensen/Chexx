package com.owlorchard.hexchess

import androidx.compose.ui.graphics.Color
import kotlinx.serialization.Serializable

/// The colours the board is drawn in, and what goes with them: the menu's buttons and pickers, the
/// icons in the top bar, a game's bars and its game-over card. Chosen in Settings, as a row of
/// swatches; beige, 1.x's, until then.
///
/// Views read it from the composition (`LocalAppTheme.current`, in `ChosenTheme.kt`), which the app
/// sets from the stored choice, so a new choice redraws everything at once. What shows no board
/// keeps its own colours: the streak's flame, the leaderboard's medals, the red of a check.
///
/// The port: `AppTheme(rawValue:)` is `AppTheme.fromRaw(…)`, `allCases` is `AppTheme.all` (or
/// `entries`), and SwiftUI's `ColorScheme` is a flag, since Material has a `ColorScheme` of its
/// own: `words(in: colorScheme)` is `words(dark = isSystemInDarkTheme())`, and so `coordinates`.
@Serializable
enum class AppTheme(val rawValue: String) {
  /// The id is what is stored: never rename one. Settings calls them Honey, Fern and Navy
  /// (`ThemePicker`), in that order.
  beige("beige"),
  green("green"),
  blue("blue");

  /// What is stored: the raw value.
  val id: String get() = rawValue

  /// The tiles' three shades, by `BoardShape.shade(of:)`: the middle one, the darkest, the
  /// lightest.
  val tiles: List<Color>
    get() = when (this) {
      beige -> beigeTiles
      green -> greenTiles
      blue -> blueTiles
    }

  /// The lightest tile: a filled menu button under a pointer.
  val lightTile: Color get() = tiles[2]

  /// For what is filled, framed or picked out: the page's main button, an outlined button's
  /// frame, the top bar's icons, a piece to promote to. Beige's is its middle tile.
  val accent: Color
    get() = when (this) {
      beige -> hex(0xE8AB6F)
      green -> hex(0x7FA650)
      blue -> hex(0x7392B2)
    }

  /// The accent darkened, for words on white, where the accent itself is too faint to read: an
  /// outlined button's, a chosen option's. In dark mode the accent itself reads.
  fun words(dark: Boolean): Color {
    if (dark) return accent
    return when (this) {
      beige -> hex(0xA3662E)
      green -> hex(0x4C7529)
      blue -> hex(0x3F5F80)
    }
  }

  /// Over the two tiles of the last move: a pale gold, which keeps the tiles' three shades apart
  /// and differs from every one of them.
  val lastMove: Color
    get() = when (this) {
      beige -> Color(red = 1.0, green = 0.93, blue = 0.38).opacity(0.5)
      green -> Color(red = 1.0, green = 0.96, blue = 0.40).opacity(0.55)
      blue -> Color(red = 1.0, green = 0.93, blue = 0.43).opacity(0.55)
    }

  /// The dot on a tile the piece picked up may move to, and the star on one a pawn would be
  /// promoted on: the darkest tile's hue, nearly black, that every shade of tile shows through.
  val target: Color
    get() = when (this) {
      beige -> Color(red = 0.22, green = 0.11, blue = 0.02).opacity(0.3)
      green -> Color(red = 0.09, green = 0.16, blue = 0.04).opacity(0.33)
      blue -> Color(red = 0.05, green = 0.09, blue = 0.17).opacity(0.33)
    }

  /// A file's letter or a rank's number round the board's edge: on a light background the
  /// darkest tile, darkened to read at that size; on a dark one the middle tile.
  fun coordinates(dark: Boolean): Color {
    if (dark) return tiles[0]
    return when (this) {
      beige -> hex(0xA3662E)
      green -> hex(0x587D3A)
      blue -> hex(0x4A6886)
    }
  }

  companion object {
    /// Every theme, in Settings' order.
    val all: List<AppTheme> get() = entries
    val allCases: List<AppTheme> get() = entries

    /// The theme with this id, or nil for one this version does not know.
    fun fromRaw(rawValue: String?): AppTheme? = entries.firstOrNull { it.rawValue == rawValue }

    private val beigeTiles = listOf(hex(0xE8AB6F), hex(0xD18B47), hex(0xFFCE9E))
    private val greenTiles = listOf(hex(0xB0C48C), hex(0x7E9E5C), hex(0xE9EDCD))
    private val blueTiles = listOf(hex(0xA6B9CA), hex(0x7A93AB), hex(0xDDE5EC))
  }
}

private fun hex(hex: Int): Color = Color(0xFF000000L or hex.toLong())
