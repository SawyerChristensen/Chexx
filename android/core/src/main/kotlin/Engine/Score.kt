package com.owlorchard.hexchess

/// How good a position is for the side to move, in hundredths of a pawn.
object Score {
  internal const val mate = 30_000
  internal const val infinity = 32_000

  /// Any score beyond this is a forced mate.
  internal const val surelyMate = 29_000
  internal const val draw = 0

  /// Being mated this many moves into the search. A later mate is less bad.
  internal fun mated(ply: Int): Int = -mate + ply

  internal fun fromNode(score: Int, ply: Int): Int {
    if (score > surelyMate) return score + ply
    if (score < -surelyMate) return score - ply
    return score
  }

  internal fun toNode(score: Int, ply: Int): Int {
    if (score > surelyMate) return score - ply
    if (score < -surelyMate) return score + ply
    return score
  }

  /// What a result between 0 and 1 is worth. Giving stalemate in Gliński's game scores 0.75,
  /// which makes it worth two pawns.
  fun forResult(result: Double): Int = ((result - 0.5) * 800).toInt()
}
