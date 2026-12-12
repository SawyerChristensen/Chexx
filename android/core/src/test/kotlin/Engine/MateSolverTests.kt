package com.owlorchard.hexchess

import com.owlorchard.hexchess.EngineFixtures.randomGames
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/// `MateSolver` against the plainest way to find a mate: the rules' own legal moves, one position
/// at a time.
class MateSolverTests {
  private val glinski = Variant.glinski

  private fun position(white: String, black: String, toMove: Side = Side.white): Position =
    Position(glinski, white = white, black = black, sideToMove = toMove)

  private fun names(moves: List<Move>): Set<String> =
    moves.map { "${glinski.board.name(of = it.from)} ${glinski.board.name(of = it.to)}" }.toSet()

  // MARK: - The plain way

  companion object {
    /// The side to move can force mate within `moves` of its own.
    fun canMate(position: Position, within: Int): Boolean =
      position.legalMoves().any { isLost(position.applying(it), within = within - 1) }

    /// The side to move is mated, or will be within `moves` more of the other side's.
    fun isLost(position: Position, within: Int): Boolean {
      if (within == 0) return position.isInCheck && !position.hasLegalMove
      val replies = position.legalMoves()
      if (replies.isEmpty()) return position.isInCheck
      return replies.all { canMate(position.applying(it), within = within) }
    }

    /// The fewest moves each first move mates in, up to `limit`.
    fun matingMoves(position: Position, within: Int): Map<Move, Int> {
      val found = mutableMapOf<Move, Int>()
      for (move in position.legalMoves()) {
        val next = position.applying(move)
        val left = (0 until within).firstOrNull { isLost(next, within = it) }
        if (left != null) found[move] = left + 1
      }
      return found
    }
  }

  // MARK: - Positions

  /// The king has one tile to go to, f10, and a rook on the f-file takes it away.
  private val boxedIn = "Kf11 Pe10 Pg10 Pe9 Pg9"

  @Test fun findsEveryMateInOne() {
    val solver = MateSolver(glinski)
    val two = solver.matingMoves(`in` = position(white = "Ka1 Rb1", black = boxedIn), within = 1)
    assertEquals(setOf("b1 f5", "b1 f1"), names(two.map { it.move }))
    assertTrue(two.all { it.moves == 1 })

    val one = solver.matingMoves(`in` = position(white = "Ka1 Rb1 Pc1", black = boxedIn), within = 3)
    assertEquals(setOf("b1 f5"), names(one.filter { it.moves == 1 }.map { it.move }))
  }

  @Test fun theStartHoldsNoMate() {
    val solver = MateSolver(glinski)
    assertFalse(solver.canMate(`in` = Position(glinski), within = 2))
    assertTrue(solver.matingMoves(`in` = Position(glinski), within = 2).isEmpty())
  }

  /// Black has no move and is not in check: most of a win in Gliński's game, but no mate.
  @Test fun stalemateIsNotMate() {
    val stalemating = position(white = "Kc2 Qb4", black = "Ka1")
    val solver = MateSolver(glinski)
    val afterwards = stalemating.legalMoves().map { stalemating.applying(it) }.filter { next ->
      !next.hasLegalMove && !next.isInCheck
    }
    assertFalse("the position should offer a stalemate", afterwards.isEmpty())
    for (move in solver.matingMoves(`in` = stalemating, within = 1).map { it.move }) {
      assertTrue(stalemating.applying(move).isInCheck)
    }
  }

  /// Random games leave kings in the open, so mates are common; every answer must be the plain
  /// way's, for the mates and for the moves that only look like one.
  @Test fun agreesWithThePlainWayInRandomGames() {
    val solver = MateSolver(glinski)
    var positions = 0
    var withMate = 0
    for (seed in 1uL..12uL) {
      randomGames(glinski, seed = seed, plies = 120) { game ->
        if (game.outcome != null || game.moves.size % 3 != 0) return@randomGames
        positions += 1
        val expected = matingMoves(game.position, within = 2)
        val found = solver.matingMoves(`in` = game.position, within = 2)
        assertEquals(expected, found.associate { it.move to it.moves })
        assertEquals(found.size, found.map { it.move }.toSet().size)
        assertEquals(expected.isNotEmpty(), solver.canMate(`in` = game.position, within = 2))
        assertEquals(expected.values.contains(1), solver.canMate(`in` = game.position, within = 1))
        if (expected.isNotEmpty()) withMate += 1
      }
    }
    assertTrue(positions > 300)
    assertTrue("random games should hold mates to find", withMate >= 10)
  }

  /// A mate in three is a hundred times the work, so only a few positions, where one is near.
  @Test fun agreesWithThePlainWayThreeMovesDeep() {
    val solver = MateSolver(glinski)
    var checked = 0
    for (seed in 1uL..40uL) {
      if (checked >= 6) break
      randomGames(glinski, seed = seed, plies = 120) { game ->
        if (checked >= 6 || game.outcome != null ||
          !solver.canMate(`in` = game.position, within = 3, startingWithCheck = true) ||
          solver.canMate(`in` = game.position, within = 2)
        ) {
          return@randomGames
        }
        checked += 1
        val expected = matingMoves(game.position, within = 3)
        val found = solver.matingMoves(`in` = game.position, within = 3)
        assertEquals(expected, found.associate { it.move to it.moves })
        assertEquals(found.size, found.map { it.move }.toSet().size)
        assertTrue(expected.values.all { it == 3 })
      }
    }
    assertEquals(6, checked)
  }
}
