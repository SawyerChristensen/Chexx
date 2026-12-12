package com.owlorchard.hexchess

/// A piece on the board that can be recognised from one position to the next, so that it slides
/// instead of vanishing and reappearing.
///
/// The Swift's `PlacedPiece`, under another name: the rules have a `PlacedPiece` of their own
/// here, a piece and its tile (`Position.pieces`), where the Swift has a tuple.
internal data class BoardPlacedPiece(
  /// Where the piece began the game. No two pieces share one, and it lasts through promotion.
  val id: Cell,
  val piece: Piece,
  val cell: Cell,
)

/// Every piece on the board, in an order that does not change as they move.
internal val Game.placedPieces: List<BoardPlacedPiece>
  get() {
    val origins = HashMap<Cell, Cell>()
    for (cell in board.allCells) if (position[cell] != null) origins[cell] = cell
    for (move in moves.asReversed()) {
      val now = origins.remove(move.to)
      if (now != null) origins[move.from] = now
    }
    return origins
      .map { BoardPlacedPiece(id = it.key, piece = position[it.value]!!, cell = it.value) }
      .sortedBy { it.id }
  }
