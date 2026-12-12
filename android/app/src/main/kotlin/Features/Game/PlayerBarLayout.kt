package com.owlorchard.hexchess

import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.constrainHeight
import androidx.compose.ui.unit.dp
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt

/// Lays out a `PlayerBar`: the row of the picture and the words, and what the game says of the
/// player (`PlayerNote`) at its right, as chess.com has a clock, where the name fits whole beside
/// it. Where it does not, the note goes toward the corner of the board's frame next to the bar,
/// which the hexagon leaves empty, at the right, taking no room and moving nothing, and the name
/// has the bar's whole width (Sawyer, December 2026: the note cut long names short; a name that
/// fits keeps it beside it). Each bar decides for itself. Over the player's bar it is against the
/// bar. Under the opponent's it is just under the name, beside the rating and what they have
/// taken, which are at the left, so that it reaches no further down than it must (Sawyer,
/// December 2026: right under the bar it stood too low); where that line leaves no room for it, it
/// is under the bar.
///
/// The note keeps the room of the turn's note and of check whether they show or not
/// (`PlayerNote`), so the note stays where it is from move to move, and the bar is laid out by that
/// room alone. A wider note, a draw offered or the score at the end, stays where the room is and
/// takes only what more the words beside it leave, so the name keeps its room (Sawyer, December
/// 2026: at a resignation the note jumped to the corner, or cut the name shorter).
///
/// In the narrow panel beside a board (a foldable open) there is no such corner, but there is
/// room over and under the bars: where the name does not fit beside the note, the bar is a line
/// taller and the note is in it at the right, under the opponent's name and over the player's
/// (`growsForNote`; Sawyer, December 2026: the CPU's name was cut short at "Medi...").
///
/// Its content is four views: the row; the name alone and the line under it alone, drawn nowhere,
/// which say how long and how tall they are; and the note. The row is the picture and, in the
/// middle of the bar up and down, the name over that line, `lineSpacing` apart.
///
/// ANDROID: the note's room is its width when asked with none offered (`PlayerNote`'s layout), as
/// in the Swift; each of the four is measured once.
///
/// - `boardEdge`: Which side of the bar the board is on (`Edge.top` or `Edge.bottom`: the Swift's
///   `VerticalEdge`).
/// - `noteMayMove`: The note may go to the board's corner: not in the column beside a board, which
///   has none under its bars.
/// - `growsForNote`: Where the name does not fit beside the note, the bar is taller by the note's
///   height, and the note is in that room: under the row for the opponent, over it for the
///   player.
/// - `rowHeight`: The bar's height with its note beside the name: the row's room.
/// - `beforeName`: How far into the row the name begins: the picture and the gap after it.
/// - `lineSpacing`: Between the name and the line under it.
@Composable
fun PlayerBarLayout(
  boardEdge: Edge,
  noteMayMove: Boolean,
  growsForNote: Boolean = false,
  rowHeight: Double = 0.0,
  beforeName: Double,
  lineSpacing: Double,
  modifier: Modifier = Modifier,
  content: @Composable () -> Unit,
) {
  Layout(content = content, modifier = modifier) { measurables, constraints ->
    if (measurables.size != 4) return@Layout layout(0, 0) {}
    val row = measurables[0]
    val note = measurables[3]
    val gap = PlayerBarGap.dp.toPx()
    val before = beforeName.dp.toPx()
    val rowPx = rowHeight.dp.roundToPx()
    /// Words `width` wide fit beside a note `noteWidth` wide, after the picture. Half a point
    /// spare for the words' fractional widths.
    fun fits(width: Float, noteWidth: Float, barWidth: Float) = before + width + gap + noteWidth <= barWidth + 0.5.dp.toPx()

    // The note's room, not the note: what the bar is laid out by.
    val noteWidth = note.maxIntrinsicWidth(Constraints.Infinity)
    val noteHeight = note.maxIntrinsicHeight(Constraints.Infinity)
    if (!constraints.hasBoundedWidth) {
      // Asked how wide it would be: the row as long as it is, and the note's room beside it.
      val ideal = row.maxIntrinsicWidth(rowPx) + gap.roundToInt() + noteWidth
      return@Layout layout(ideal, max(rowPx, constraints.minHeight)) {}
    }
    val name = measurables[1].measure(Constraints())
    val underName = measurables[2].measure(Constraints())
    val width = constraints.maxWidth
    val fitsBeside = fits(name.width.toFloat(), noteWidth.toFloat(), width.toFloat())
    val grows = growsForNote && !fitsBeside
    val height = constraints.constrainHeight(if (grows) rowPx + noteHeight else rowPx)

    if (grows) {
      // The row in its own room and the note in the line the bar grew by, at the right: under
      // the row for the opponent, over it for the player. A note taller than its room (a draw
      // offered, over two lines) reaches out of the bar, away from the row.
      val noteOver = boardEdge == Edge.top
      val rowPlaced = row.measure(Constraints.fixed(width, rowPx))
      val fitted = note.measure(Constraints(maxWidth = max(noteWidth, (width - before).roundToInt())))
      return@Layout layout(width, height) {
        rowPlaced.place(0, if (noteOver) height - rowPx else 0)
        fitted.place(width - fitted.width, if (noteOver) noteHeight - fitted.height else rowPx)
      }
    }
    if (fitsBeside || !noteMayMove) {
      val rowPlaced = row.measure(Constraints.fixed(max(0, width - noteWidth - gap.roundToInt()), height))
      // A wider note takes what room the name and the line under it leave, and no more.
      val words = max(name.width, underName.width)
      val fitted = note.measure(Constraints(maxWidth = max(noteWidth, (width - before - words - gap).roundToInt())))
      return@Layout layout(width, height) {
        rowPlaced.place(0, 0)
        fitted.place(width - fitted.width, (height - fitted.height) / 2)
      }
    }
    val rowPlaced = row.measure(Constraints.fixed(width, height))
    val corner = (width * PlayerBarCornerShare).roundToInt()
    if (boardEdge != Edge.bottom) {
      // Over the player's bar, against it.
      val fitted = note.measure(Constraints(maxWidth = corner))
      return@Layout layout(width, height) {
        rowPlaced.place(0, 0)
        fitted.place(width - fitted.width, -fitted.height)
      }
    }
    // Just under the name, if the line under it leaves room; else under the bar. Its room says
    // which, so a wider note later stays there, taking what the line leaves.
    val room = min(noteWidth, corner)
    var top = height
    var offered = corner
    if (fits(underName.width.toFloat(), room.toFloat(), width.toFloat())) {
      val words = name.height + (if (underName.height > 0) lineSpacing.dp.roundToPx() + underName.height else 0)
      top = min(top, height / 2 - words / 2 + name.height + PlayerBarUnderName.dp.roundToPx())
      offered = max(room, min(corner, (width - before - underName.width - gap).roundToInt()))
    }
    val fitted = note.measure(Constraints(maxWidth = offered))
    layout(width, height) {
      rowPlaced.place(0, 0)
      fitted.place(width - fitted.width, top)
    }
  }
}

/// Between the name and the note beside it.
private const val PlayerBarGap = 6.0
/// Between the opponent's name and the note under it (Sawyer, December 2026: at 2 it stood a
/// little too close).
private const val PlayerBarUnderName = 6.0
/// The widest the note in the board's corner may be, for each point of the bar's width: as wide
/// as the corner is empty at its height on a phone, the narrowest board for its bar. Words longer
/// than that shrink, or wrap.
private const val PlayerBarCornerShare = 0.36
