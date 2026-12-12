package com.owlorchard.hexchess

/// Which moves to try first. Alpha-beta search skips more the sooner it meets a good one.
internal class MoveOrdering(variant: Variant) {
  companion object {
    const val maxPly = 128
  }

  /// Quiet moves that refuted a sibling position, two for each depth, side by side, as numbers.
  private val killers = IntArray(maxPly * 2)

  /// How often a quiet move refuted anything. By piece code × cell.
  private val history: IntArray
  private val pieceValues: IntArray
  private val cellCount: Int = variant.board.cellCount

  init {
    history = IntArray(32 * cellCount)
    pieceValues = IntArray(32) { code ->
      val kind = variant.pieces.firstOrNull { it.id.rawValue == code.codeKind }
      if (kind == null) 0 else if (kind.isRoyal) 20 else kind.value
    }
  }

  fun startNewSearch() {
    killers.fill(Move.none.packed)
    for (index in history.indices) history[index] /= 4
  }

  /// Scores the moves from `first` on: the remembered best move, then captures (the most valuable
  /// victim by the least valuable attacker) and promotions, then quiet moves that have worked.
  fun score(moves: MoveStack, from: Int, on: Board, remembered: Move, ply: Int) {
    val board = on
    val cells = board.cells
    val killer1 = if (ply < maxPly) killers[ply * 2] else Move.none.packed
    val killer2 = if (ply < maxPly) killers[ply * 2 + 1] else Move.none.packed
    for (index in from until moves.count) {
      val move = moves[index]
      val score: Int
      if (move == remembered) {
        score = 1 shl 30
      } else {
        val to = move.to.raw
        val victim = cells[to]
        val mover = cells[move.from.raw]
        if (victim != 0 || move.promotes) {
          val gain = pieceValues[victim] + (if (move.promotes) pieceValues[move.promotionRaw] else 0)
          score = (1 shl 28) + gain * 64 - pieceValues[mover]
        } else if (move.packed == killer1) {
          score = 1 shl 27
        } else if (move.packed == killer2) {
          score = 1 shl 26
        } else {
          score = history[mover * cellCount + to]
        }
      }
      moves.setScore(score, at = index)
    }
  }

  /// Remembers a quiet move good enough that the other side would avoid the position.
  fun remember(move: Move, by: Int, depth: Int, ply: Int) {
    if (ply < maxPly && killers[ply * 2] != move.packed) {
      killers[ply * 2 + 1] = killers[ply * 2]
      killers[ply * 2] = move.packed
    }
    val index = by * cellCount + move.to.raw
    history[index] = minOf(history[index] + depth * depth, 1 shl 24)
  }

  fun value(of: Int): Int = pieceValues[of]
}
