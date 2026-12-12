package com.owlorchard.hexchess

/// How a game ended on the board.
///
/// ANDROID: the cases keep the Swift's lower-case names and labels: `Outcome.checkmate(winner = side)`,
/// `Outcome.stalemate(by = side)`, `Outcome.repetition`.
sealed interface Outcome {
  data class checkmate(override val winner: Side) : Outcome

  /// Not a draw in Gliński's game: `by` left the other side without a move and scores more.
  data class stalemate(val by: Side) : Outcome {
    override val winner: Side get() = by
  }

  data object quietMoveLimit : Outcome
  data object repetition : Outcome

  /// The other side gave the game up. The players end a game so, not the board (`Game.ended`).
  data class resignation(override val winner: Side) : Outcome

  /// The players agreed a draw.
  data object agreement : Outcome

  /// Whose result this was, however it is scored.
  val winner: Side? get() = null

  /// The rules ended the game, from the position on the board; false where the players did.
  val isOnTheBoard: Boolean
    get() = when (this) {
      is checkmate, is stalemate, quietMoveLimit, repetition -> true
      is resignation, agreement -> false
    }

  companion object
}

/// From 0 to 1. The two sides' scores add up to 1.
fun Variant.score(of: Side, `for`: Outcome): Double = when (`for`) {
  is Outcome.checkmate -> if (of == `for`.winner) 1.0 else 0.0
  is Outcome.resignation -> if (of == `for`.winner) 1.0 else 0.0
  is Outcome.stalemate -> if (of == `for`.by) scoring.stalemate else 1 - scoring.stalemate
  Outcome.quietMoveLimit, Outcome.repetition, Outcome.agreement -> 0.5
}

/// Who won, by this variant's scoring: nil for a draw. A stalemate has a winner in Gliński's
/// game and none where it scores a half each.
fun Variant.winner(of: Outcome): Side? {
  val side = of.winner ?: return null
  return if (score(of = side, `for` = of) > 0.5) side else null
}
