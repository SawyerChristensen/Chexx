package com.owlorchard.hexchess

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue

/// What the player is doing with a piece: which is picked up, and what letting go would mean.
///
/// Two ways to move, freely mixed: drag a piece to a tile, or tap the piece and then the tile.
///
/// The Swift's is a value kept in a view's state; this is an object whose `selected` and
/// `legalMoves` are state, so that what shows them is drawn again when they change.
internal class BoardInteraction {
  /// What letting go did.
  sealed class Release {
    data object nothing : Release()
    data class move(val move: Move) : Release()

    /// The same move with each piece the pawn may become.
    data class promotion(val moves: List<Move>) : Release()

    /// Not a legal move.
    data object refused : Release()
  }

  var selected: Cell? by mutableStateOf(null)
    private set
  var legalMoves: List<Move> by mutableStateOf(emptyList())
    private set

  /// The touch began on the selected piece, so moving the finger moves it.
  var isHolding = false
    private set

  /// The piece was already selected when touched, so a tap puts it down.
  private var tapPutsDown = false

  val targets: List<Cell> get() = legalMoves.map { it.to }.distinct()

  /// The targets on which the pawn picked up would be promoted.
  val promotions: Set<Cell> get() = legalMoves.filter { it.promotion != null }.map { it.to }.toSet()

  fun press(cell: Cell?, game: Game, movable: Set<Side>) {
    if (cell == null) return putDown()

    if (cell == selected) {
      isHolding = true
      tapPutsDown = true
    } else if (game.outcome == null && movable.contains(game.sideToMove) && game.position[cell]?.side == game.sideToMove) {
      selected = cell
      legalMoves = game.position.legalMoves(from = cell)
      isHolding = true
      tapPutsDown = false
    }
  }

  fun release(cell: Cell?): Release {
    val selected = selected ?: return Release.nothing
    isHolding = false

    if (cell == selected) {
      if (tapPutsDown) putDown()
      return Release.nothing
    }
    val moves = legalMoves.filter { it.to == cell }
    putDown()
    return when (moves.size) {
      0 -> Release.refused
      1 -> Release.move(moves[0])
      else -> Release.promotion(moves)
    }
  }

  /// The touch was taken away, by a system gesture for example.
  fun cancel() = putDown()

  fun putDown() {
    selected = null
    legalMoves = emptyList()
    isHolding = false
    tapPutsDown = false
  }
}
