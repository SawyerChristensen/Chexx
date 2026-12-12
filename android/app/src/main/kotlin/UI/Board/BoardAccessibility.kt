package com.owlorchard.hexchess

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp

/// One invisible element for each tile, for TalkBack and for UI tests to find
/// (`A11y.Board.tile("f5")` is its test tag). Touches go through it to the board.
@Composable
internal fun BoardAccessibility(
  game: Game, layout: BoardLayout, orientation: Side, selected: Cell?, touch: (Cell) -> Unit, modifier: Modifier = Modifier,
) {
  val side = layout.radius * 1.5
  Box(modifier.fillMaxSize()) {
    for (cell in game.board.allCells) {
      val center = layout.center(of = cell, seenFrom = orientation)
      val label = BoardAccessibility.label(`for` = cell, game = game)
      Box(
        Modifier
          .offset(x = (center.x - side / 2).dp, y = (center.y - side / 2).dp)
          .size(side.dp)
          .testTag(A11y.Board.tile(game.board.name(of = cell)))
          .semantics {
            contentDescription = label
            role = Role.Button
            if (cell == selected) this.selected = true
            onClick {
              touch(cell)
              true
            }
          },
      )
    }
  }
}

internal object BoardAccessibility {
  /// For example "f5, White, Pawn": a list, so that no language needs its words to agree.
  fun label(`for`: Cell, game: Game): String {
    val cell = `for`
    val name = game.board.name(of = cell)
    val piece = game.position[cell] ?: return name
    val kind = game.variant.kind(withID = piece.kind) ?: return name
    return listOf(name, sideLabel(piece.side), kindLabel(kind)).joinToString(", ")
  }

  /// A side's and a piece's name in the player's language: the Swift's `localizedName`
  /// (`Strings.swift`), whose strings are `white`, `black` and `piece_` and the kind's name.
  fun sideLabel(side: Side): String = L(side.name)
  fun kindLabel(kind: PieceKind): String = L("piece_${kind.name}")
}
