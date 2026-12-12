package com.owlorchard.hexchess

/// What each piece is worth on each tile, in hundredths of a pawn. Positive is good for White.
///
/// Worked out from how the variant's pieces move, so a new variant needs nothing here: a piece is
/// worth more where it reaches more tiles of an empty board, and a pawn more the closer it is to
/// promoting.
class Evaluation(variant: Variant) {
  private val cellCount: Int = variant.rules.cellCount
  private val values = IntArray(32 * cellCount)

  companion object {
    /// In hundredths of a pawn, for each tile reached above or below the piece's average.
    private const val mobilityWeight = 4
    private val pawnAdvance = intArrayOf(0, 90, 55, 32, 18, 8)

    /// A piece's worth to its own side on each tile.
    private fun worth(of: PieceKind, side: Side, code: Int, variant: Variant): List<Int> {
      val kind = of
      val cells = variant.board.allCells
      if (variant.rules.isPawn[code]) {
        return variant.rules.pushesToPromotion(code).map { left ->
          val advance = if (left != null && left < pawnAdvance.size) pawnAdvance[left] else 0
          kind.value * 100 + advance
        }
      }
      val reach = cells.map { cell ->
        val placed = "${kind.letter}${variant.board.name(of = cell)}"
        val alone = Position(
          variant, white = if (side == Side.white) placed else "", black = if (side == Side.black) placed else "")
        alone.reach(from = cell).size
      }
      val average = reach.sum() / reach.size
      return reach.map { kind.value * 100 + (it - average) * mobilityWeight }
    }
  }

  init {
    val rules = variant.rules
    for (kind in variant.pieces) {
      if (kind.isRoyal) continue
      for (side in Side.entries) {
        val code = Piece(side, kind.id).code
        val worth = worth(of = kind, side, code, variant)
        for ((cell, value) in worth.withIndex()) {
          values[rules.row(code, cell)] = if (side == Side.white) value else -value
        }
      }
    }
  }

  internal operator fun get(code: Int, cell: Int): Int = values[code * cellCount + cell]

  fun total(board: Board): Int {
    var sum = 0
    for (cell in 0 until cellCount) sum += this[board.cells[cell], cell]
    return sum
  }

  /// How much a move changed the total.
  fun change(undo: Board.Undo, board: Board): Int {
    val to = undo.move.to.raw
    var change = this[board.cells[to], to] - this[undo.moved, undo.move.from.raw]
    if (undo.captured != 0) change -= this[undo.captured, undo.capturedOn]
    return change
  }
}
