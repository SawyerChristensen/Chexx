package com.owlorchard.hexchess

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/// The CPU plays moves in place and takes them back; the game makes a new position each time.
/// They must never disagree, in any variant.
class MakeUnmakeTests {
  @Test fun playingInPlaceMatchesPlayingAfresh() {
    for (variant in Variant.testVariants) for (seed in 1uL..6uL) {
      val moves = MoveStack()
      val board = Position(variant).board()

      Game.random(variant, seed = seed, plies = 80) { game ->
        game.lastMove?.let { board.make(it.move) }
        val before = Position(board)
        assertEquals(game.position, before)

        moves.cut(to = 0)
        board.addMoves(to = moves)
        val legal = ArrayList<Move>()
        for (index in 0 until moves.count) {
          val undo = board.make(moves[index])
          val after = Position(board)
          if (!board.leftKingInCheck) legal.add(moves[index])
          assertEquals(before.applying(moves[index]), after)
          assertEquals(after.hashFromScratch, after.hash)
          board.unmake(undo)
          assertTrue(Position(board) == before && Position(board).hash == before.hash)
        }
        assertEquals(game.position.legalMoves(), legal)

        val undo = board.makeNull()
        assertEquals(Position(board).hashFromScratch, Position(board).hash)
        board.unmakeNull(undo)
        assertTrue(Position(board) == before && Position(board).hash == before.hash)
      }
    }
  }

  @Test fun checksAgreeWithTheMovesThatWouldCaptureTheKing() {
    for (variant in Variant.testVariants) {
      Game.random(variant, seed = 99uL, plies = 120) { game ->
        for (side in Side.entries) {
          val king = game.position.royalCell(of = side)!!
          val attackers = game.position.pieces(of = side.opponent).filter { placed ->
            game.position.reach(from = placed.cell).contains(king)
          }
          assertEquals(attackers.map { it.cell }, game.position.attackers(of = king, by = side.opponent))
        }
      }
    }
  }

  @Test fun capturesAreTheMovesThatTakeOrPromote() {
    for (variant in Variant.testVariants) {
      Game.random(variant, seed = 7uL, plies = 120) { game ->
        val board = game.position.board()
        val all = MoveStack()
        val captures = MoveStack()
        board.addMoves(to = all)
        board.addMoves(Board.Wanted.captures, to = captures)
        val expected = (0 until all.count).map { all[it] }.filter { move ->
          val undo = board.make(move)
          val taken = undo.captured != 0 || move.promotion != null
          board.unmake(undo)
          taken
        }
        assertEquals(expected.toSet(), (0 until captures.count).map { captures[it] }.toSet())
      }
    }
  }
}
