package com.owlorchard.hexchess

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.compositionLocalOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.layout.findRootCoordinates
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.positionInWindow
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.unit.dp

/// A board and what goes with it, under a tab's top bar on the home screen's background: the
/// Puzzles tab and a game are both one. Where the space is wide (a tablet on its side, a foldable
/// open) or partly folded, the heading and the footer are a column beside the board
/// (`BoardPageLayout`). Where it stands upright, the heading is over the board and the footer
/// under it, with equal gaps between them and the bars. They are the same views either way.
///
/// The page is the same five parts in that order in every arrangement: `above`, the heading, the
/// board, the footer and `below`, the first two the mirror of the last two (a game's moves over the
/// opponent's bar, and its step buttons under the player's). A builder that gave a part other views
/// in another arrangement would have them built anew there: give the layout the choice of where
/// they go instead.
///
/// - `shape`: The board's shape, which says how large it can be drawn.
/// - `aboveHeight`: The height of `above`, which the gaps over the heading and under the footer
///   keep clear.
/// - `hugsBoard`: The board is in the middle of the screen, the heading and the footer are against
///   it, as a game's player bars are, `above` is a bar across the space, half way between the top
///   bar and the heading, and `below` half way between the footer and the bottom of the space
///   (`BoardPageLayout`).
/// - `above`: Over the heading, half way between it and the top bar, in a band of its own height
///   that is left empty under the footer too, so the board stays centred; at the top of the column
///   where it is wide, and under the heading in a game's panel (its moves).
/// - `heading`: Over the board, or at the top of the column.
/// - `footer`: Under the board, or under the heading in the column.
/// - `below`: The mirror of `above`: under the footer, at the foot of the column, and over the
///   footer in a game's panel (its step buttons).
///
/// ANDROID: the page takes the room it is given, which the home screen has already cleared of the
/// system's bars and its own, so the iPhone Duo's `hasVerticalBar` (a page that runs under the
/// screen's edges) is left out. The fold is `LocalWindowShape`'s, not `MenuFold.band(in:)`. The
/// parts go straight to their places when the window changes shape, where the iPhone's glide.
@Composable
fun BoardPage(
  shape: BoardShape,
  aboveHeight: Double = 0.0,
  hugsBoard: Boolean = false,
  modifier: Modifier = Modifier,
  board: @Composable () -> Unit,
  above: @Composable () -> Unit = {},
  heading: @Composable () -> Unit,
  footer: @Composable (BoardPageArrangement) -> Unit,
  below: @Composable () -> Unit = {},
) {
  val window = LocalWindowShape.current
  val density = LocalDensity.current.density
  // Where the page is in its window, and how tall the window is, in dp: what says where the fold
  // crosses the page, and where the screen's middle is.
  var frame by remember { mutableStateOf<Rect?>(null) }
  var windowHeight by remember { mutableStateOf(0f) }

  // The least gap over the heading and under the footer: room for `above` and a margin round it.
  val gapOutside = if (aboveHeight > 0) aboveHeight + 16 else 8.0

  BoxWithConstraints(
    modifier.fillMaxSize().onGloballyPositioned { coordinates ->
      val origin = coordinates.positionInWindow()
      frame = Rect(
        origin.x / density, origin.y / density,
        (origin.x + coordinates.size.width) / density, (origin.y + coordinates.size.height) / density)
      windowHeight = coordinates.findRootCoordinates().size.height / density
    }
  ) {
    val size = CGSize(width = maxWidth.value.toDouble(), height = maxHeight.value.toDouble())
    val safe = CGRect(x = 0.0, y = 0.0, width = size.width, height = size.height)
    val placed = frame
    // The fold's band in the page's own space, where it crosses the page.
    val band = window.foldBand?.let { fold ->
      val origin = placed?.topLeft ?: return@let null
      CGRect(
        x = (fold.left - origin.x).toDouble(), y = (fold.top - origin.y).toDouble(),
        width = fold.width.toDouble(), height = fold.height.toDouble())
    }?.takeIf { it.maxX > 0 && it.minX < size.width && it.maxY > 0 && it.minY < size.height }
    // How far the screen goes on past the page, over it and under it: the system's bars.
    val bars = if (placed == null || windowHeight <= 0f) EdgeInsets() else EdgeInsets(
      top = placed.top.toDouble(), bottom = maxOf(0.0, (windowHeight - placed.bottom).toDouble()))
    // A foldable open flat: the board with what goes with it beside it, as on an iPhone Duo.
    val opensBeside = window.fold?.let { !it.divides } == true && window.widthClass != WindowClass.compact
    val layout = remember(size, band, shape, gapOutside, hugsBoard, bars, opensBeside) {
      BoardPageLayout(
        size = size, safe = safe, fold = band, board = shape, gapOutside = gapOutside, hugsBoard = hugsBoard,
        bars = bars, opensBeside = opensBeside)
    }
    val between = Arrangement.spacedBy(BoardPageLayout.spacing.dp)
    CompositionLocalProvider(LocalBoardPageArrangement provides layout.arrangement) {
      // The same five parts in every arrangement, each one view whatever its builder gave (none,
      // for no `above` or `below`).
      Layout(
        // Nothing is drawn until the page knows where it is in its window, a pass after it
        // opens: the fold and the screen's middle would move everything then.
        modifier = Modifier.alpha(if (placed == null) 0f else 1f),
        content = {
          Column(verticalArrangement = between) { above() }
          Column(verticalArrangement = between) { heading() }
          Box { board() }
          Column(verticalArrangement = between) { footer(layout.arrangement) }
          Column(verticalArrangement = between) { below() }
        },
        measurePolicy = remember(layout, density) { layout.measurePolicy(density) },
      )
    }
  }
}

/// Where a `BoardPage`'s footer is: in the column beside the board, under it, or at the foot of a
/// game's panel.
enum class BoardPageArrangement {
  column,
  stacked,

  /// A game beside its board, where the room beside it is wide (a tablet on its side): a panel as
  /// tall as the board, as a desktop chess app has: the heading at its top and the footer at its
  /// foot, `above` under the one (the moves) and `below` over the other (the step buttons), all a
  /// size larger than a phone's (`BoardPageLayout`). A phone's column there stood small and
  /// squeezed in the middle of the room (Sawyer, December 2026).
  panel,

  /// The same panel where the room beside the board is narrow (a foldable open, flat or like a
  /// book), at the column's sizes: in a column, the two players' bars stood together in the
  /// middle of the screen, and the moves were a strip over them (Sawyer, December 2026).
  narrowPanel;

  /// A game's panel, of either size, with its moves listed down it (`MoveList`).
  val isPanel: Boolean get() = this == panel || this == narrowPanel

  /// Beside the board, where the room is narrow: the column's sizes.
  val isNarrow: Boolean get() = this == column || this == narrowPanel
}

/// Where the parts of the `BoardPage` a view is in are: under the board's own width, in the
/// narrower column beside it, which has margins of its own, or in a game's panel
/// (`\.boardPageArrangement`).
val LocalBoardPageArrangement = compositionLocalOf { BoardPageArrangement.stacked }
