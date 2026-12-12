package com.owlorchard.hexchess

import org.junit.Assert.assertEquals
import org.junit.Test

/// 200 games played and recorded by 1.x. These rules must tell the same story about each.
class V1FixtureTests {
  private val glinski = Variant.glinski

  @Test fun thereAreEnoughGamesToMeanSomething() {
    assertEquals(200, Fixtures.v1Games.size)
  }

  @Test fun agreesWith1x() {
    for ((index, v1) in Fixtures.v1Games.withIndex()) {
      val game = Game(glinski, trusting = v1.moves)
      val name = "game $index"

      val letters = CharArray(91) { '.' }
      for (placed in game.position.pieces) {
        val letter = glinski.pieces.first { it.id == placed.piece.kind }.letter
        letters[placed.cell.index] = if (placed.piece.side == Side.white) letter else letter.lowercaseChar()
      }
      assertEquals(name, v1.board, String(letters))
      assertEquals(name, v1.sideToMove == "white", game.sideToMove == Side.white)
      assertEquals(name, v1.halfmoveClock, quietPliesBy1x(game))
      assertEquals(name, v1.promotions, Side.entries.map { game.tally.promotions(by = it) })
      assertEquals(name, v1.timesInCheck, Side.entries.map { game.tally.timesInCheck(it) })
      assertEquals(name, v1.visitedTiles, game.tally.visited.size)
      assertEquals(name, v1.notation, game.records.map { it.notation })
      assertEquals(name, v1.status, description(of = game))
    }
  }

  /// 1.x forgot that promoting is a pawn move, so it did not restart the 50-move count.
  private fun quietPliesBy1x(game: Game): Int =
    game.records.reversed().takeWhile { record ->
      record.captured == null && (record.piece.kind != PieceKind.ID.pawn || record.move.promotion != null)
    }.size

  private fun description(of: Game): String = when (of.outcome) {
    null -> if (of.position.isInCheck) "check" else "ongoing"
    is Outcome.checkmate -> "checkmate"
    is Outcome.stalemate -> "stalemate"
    Outcome.repetition -> "threefold"
    Outcome.quietMoveLimit -> "fiftyMove"
    // 1.x has neither, and no game played on the board alone ends so.
    is Outcome.resignation, Outcome.agreement -> "endedByThePlayers"
  }
}
