package com.owlorchard.hexchess

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.wrapContentWidth
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.constrainHeight
import androidx.compose.ui.unit.constrainWidth
import androidx.compose.ui.unit.dp

/// The pieces a side has taken, small, the pieces of a kind overlapping as chess.com's do, and
/// after them how far ahead the side is: "+3".
///
/// - `pieces`: What the side has taken, the least valuable first (`GameMaterial.taken(by:)`).
/// - `lead`: By how much the side is ahead on the board, if it is.
/// - `size`: A piece's height, and the row's: larger beside the larger name of a tablet's panel.
@Composable
fun TakenPieces(pieces: List<Piece>, lead: Int?, variant: Variant, size: Double = 17.0, modifier: Modifier = Modifier) {
  // For TalkBack: "Pawn, Pawn, Knight, +2".
  val names = pieces.mapNotNull { piece -> variant.kind(withID = piece.kind)?.let { L("piece_${it.name}") } }
  val spoken = (names + listOfNotNull(lead?.let { "+$it" })).joinToString(", ")
  // Smaller where a long game's takings would not fit beside the name.
  Layout(
    content = {
      TakenRow(pieces, lead, variant, size)
      TakenRow(pieces, lead, variant, size * 13 / 17)
    },
    modifier = modifier.height(size.dp).clearAndSetSemantics { if (spoken.isNotEmpty()) contentDescription = spoken },
  ) { measurables, constraints ->
    val ideal = measurables[0].maxIntrinsicWidth(Constraints.Infinity)
    val fits = !constraints.hasBoundedWidth || ideal <= constraints.maxWidth
    val row = measurables[if (fits) 0 else 1].measure(Constraints(maxWidth = constraints.maxWidth))
    val height = constraints.constrainHeight(row.height)
    layout(constraints.constrainWidth(row.width), height) { row.place(0, (height - row.height) / 2) }
  }
}

@Composable
private fun TakenRow(pieces: List<Piece>, lead: Int?, variant: Variant, size: Double) {
  Row(horizontalArrangement = Arrangement.spacedBy(4.dp), verticalAlignment = Alignment.CenterVertically, modifier = Modifier.wrapContentWidth(unbounded = true)) {
    Row(horizontalArrangement = Arrangement.spacedBy(2.dp)) {
      for ((piece, count) in groups(pieces)) {
        Row(horizontalArrangement = Arrangement.spacedBy((-size * 0.52).dp)) {
          repeat(count) {
            PieceOutline(width = 0.6 * size / 17, modifier = Modifier.size(size.dp)) {
              PieceImage(piece = piece, variant = variant, modifier = Modifier.size(size.dp))
            }
          }
        }
      }
    }
    if (lead != null) {
      BasicText(
        "+$lead",
        style = GameLettering.serif(size * 0.76, FontWeight.SemiBold, SystemColors.secondaryLabel(isSystemInDarkTheme()), monospacedDigit = true),
        maxLines = 1, softWrap = false)
    }
  }
}

/// The pieces of a kind together, in the order given.
private fun groups(pieces: List<Piece>): List<Pair<Piece, Int>> {
  val groups = mutableListOf<Pair<Piece, Int>>()
  for (piece in pieces) {
    val last = groups.lastOrNull()
    if (last != null && last.first == piece) groups[groups.size - 1] = last.copy(second = last.second + 1) else groups.add(piece to 1)
  }
  return groups
}
