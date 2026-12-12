package com.owlorchard.hexchess

import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.drawscope.rotate
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.drawText
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.unit.sp

/// The files' letters and the ranks' numbers, small, round the board's edge, as diagrams of
/// hexagonal chess print them: a file's letter outside the tile at its foot, a rank's number
/// outside its first tile. Outside the tiles, in the room the board's own shape leaves, because a
/// piece covers all of a hexagon but its two pointed corners.
///
/// They belong to the board's rim, as if printed on it: White sees the letters under the board and
/// the numbers up its left side, and Black, for whom the board is turned half way round, sees the
/// letters over it and the numbers down its right side. (Kept under and to the left for Black too,
/// the numbers of the far ranks and the letters would share one edge.) So they are drawn on the
/// board that turns (`BoardView`'s turned board) and go round with it, each kept upright all the
/// way as a piece is. A letter is past the board's own frame, by up to `overflow` radii, which
/// whatever holds the board leaves clear above and below it.
///
/// `turn` is how far the board is turned, in degrees, so the labels can stay upright.
@Composable
internal fun BoardCoordinates(board: BoardShape, layout: BoardLayout, turn: () -> Float, modifier: Modifier = Modifier, opacity: () -> Float = { 1f }) {
  val color = LocalAppTheme.current.coordinates(dark = isSystemInDarkTheme())
  val labels = remember(board) { BoardCoordinates.labels(on = board) }
  val measurer = rememberTextMeasurer(cacheSize = 32)
  Spacer(
    modifier.fillMaxSize().drawBehind {
      // The size is the board's, in pixels, whatever the phone's text size: it is part of the board.
      val style = TextStyle(
        color = color, fontSize = (layout.radius * 0.42 * density / (density * fontScale)).sp, fontWeight = FontWeight.SemiBold,
        fontFamily = FontFamily.Serif,
      )
      val upright = -turn()
      val shown = opacity()
      for (label in labels) {
        val center = layout.center(of = label.cell)
        val middle = Offset(
          ((center.x + label.offset.x * layout.radius) * density).toFloat(),
          ((center.y + label.offset.y * layout.radius) * density).toFloat(),
        )
        val text = measurer.measure(label.text, style)
        rotate(upright, pivot = middle) {
          drawText(text, topLeft = Offset(middle.x - text.size.width / 2f, middle.y - text.size.height / 2f), alpha = shown)
        }
      }
    },
  )
}

internal object BoardCoordinates {
  /// How far past the board's frame, above or below, the labels are drawn, in tile radii.
  const val overflow = 0.6

  /// `offset` is from the tile's centre to the label's, in tile radii, as White sees the board.
  data class Label(val cell: Cell, val text: String, val offset: CGPoint)

  /// Each file's letter outside the tile at its foot, and each rank's number outside its tile in
  /// the earliest file, placed as White sees the board.
  fun labels(on: BoardShape): List<Label> {
    val board = on
    val feet = HashMap<Int, Cell>()
    val first = HashMap<Int, Cell>()
    for (cell in board.allCells) {
      val file = board.file(of = cell)
      val rank = board.rank(of = cell)
      if (feet[file]?.let { rank < board.rank(of = it) } ?: true) feet[file] = cell
      if (first[rank]?.let { file < board.file(of = it) } ?: true) first[rank] = cell
    }
    // A tile's neighbour up and to the left, and down and to the left.
    fun hasNeighbour(cell: Cell, q: Int, r: Int): Boolean {
      val tile = board.coordinate(of = cell)
      return board.cell(at = HexCoordinate(q = tile.q + q, r = tile.r + r)) != null
    }
    val letters = feet.entries.sortedBy { it.key }.map {
      // Under the tile's flat foot.
      Label(cell = it.value, text = board.files[it.key].toString(), offset = CGPoint(x = 0.0, y = 1.16))
    }
    val numbers = first.entries.sortedBy { it.key }.map { (rank, cell) ->
      val above = hasNeighbour(cell, q = -1, r = 1)
      val below = hasNeighbour(cell, q = -1, r = 0)
      // Beside the tile's pointed corner where the board's edge runs straight down past it;
      // otherwise beside whichever of its two left edges is the board's.
      val offset = if (!above && !below) CGPoint(x = -1.32, y = 0.0) else if (!above) CGPoint(x = -1.06, y = -0.6) else CGPoint(x = -1.06, y = 0.6)
      Label(cell = cell, text = rank.toString(), offset = offset)
    }
    return letters + numbers
  }
}
