package com.owlorchard.hexchess

import com.owlorchard.hexchess.EngineFixtures.randomGames
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/// The mates that `hexchess puzzles` mines: one answer, and the defender holding out.
class PuzzleFinderTests {
  private val glinski = Variant.glinski

  private fun game(white: String, black: String, toMove: Side = Side.white): Game =
    Game(glinski, from = Position(glinski, white = white, black = black, sideToMove = toMove))

  private fun notation(puzzle: Puzzle): List<String> {
    var game = puzzle.game
    return puzzle.line.map { move ->
      game = game.playing(move).game
      game.lastMove!!.notation
    }
  }

  // MARK: - Positions from CPU games

  private class Pieces(val white: String, val black: String)

  /// The queen checks, the bishop can only step between, and the rook mates behind it.
  private val mateInTwo = Pieces(
    white = "Kg2 Qd5 Re1 Ri1 Bh3 Pc2 Pd3 Pf6 Pg5 Pi2 Pk1",
    black = "Kf11 Ql5 Rc6 Ri8 Bc4 Bd7 Pb5 Pd4 Pf7 Pg6 Ph7")

  /// The rook is given up to bring the queen in.
  private val mateInThree = Pieces(
    white = "Kg1 Qg3 Rg5 Bd1 Bh3 Nh6 Pb2 Pc2 Pd4 Pe4",
    black = "Kh8 Qf9 Ri8 Be6 Nf8 Pb3 Pc7 Pd6 Ph5 Pi4 Pk4")

  @Test fun findsAMateInTwo() {
    val start = game(white = mateInTwo.white, black = mateInTwo.black)
    val puzzle = PuzzleFinder(glinski).puzzle(at = start)!!
    assertEquals(2, puzzle.mateIn)
    assertEquals(listOf("Qf9+", "Bf10", "Re10#"), notation(puzzle))
    assertTrue(puzzle.traits.keyChecks)
    assertEquals('Q', puzzle.traits.keyPiece)
    assertEquals(0, puzzle.traits.keyTakes)
    assertEquals(0, puzzle.traits.quietMoves)
    assertEquals(0, puzzle.traits.sacrifices)
    assertEquals(
      "a queen, two rooks and a bishop each; Black has a pawn and a bishop more", -2, puzzle.traits.lead)
    assertEquals(start.position.legalMoves().size, puzzle.traits.choices)
  }

  @Test fun findsAMateInThree() {
    val start = game(white = mateInThree.white, black = mateInThree.black)
    val puzzle = PuzzleFinder(glinski).puzzle(at = start)!!
    assertEquals(3, puzzle.mateIn)
    assertEquals(listOf("Rg9+", "Qxg9", "Qxg9+", "Ki6", "Qh7#"), notation(puzzle))
    assertTrue("the rook can be taken, and is", puzzle.traits.keyIsOffered)
    assertEquals(1, puzzle.traits.sacrifices)
    assertEquals('R', puzzle.traits.keyPiece)

    // Told to look no further than two moves, it finds nothing.
    val finder = PuzzleFinder(glinski)
    finder.longest = 2
    assertNull(finder.puzzle(at = start))
    assertFalse(finder.mayHoldPuzzle(start.position))
  }

  @Test fun aQuickLookLetsThePuzzlesThrough() {
    val finder = PuzzleFinder(glinski)
    assertTrue(finder.mayHoldPuzzle(game(white = mateInTwo.white, black = mateInTwo.black).position))
    assertTrue(finder.mayHoldPuzzle(game(white = mateInThree.white, black = mateInThree.black).position))
    assertFalse(finder.mayHoldPuzzle(Position(glinski)))
  }

  /// The rook mates from f5; with nothing on c1 it mates from f1 as well. Either way the mate is
  /// one move off, and that is no puzzle.
  @Test fun aMateInOneIsNoPuzzle() {
    val boxedIn = "Kf11 Pe10 Pg10 Pe9 Pg9"
    val finder = PuzzleFinder(glinski)
    assertNull(finder.puzzle(at = game(white = "Ka1 Rb1", black = boxedIn)))
    assertNull(finder.puzzle(at = game(white = "Ka1 Rb1 Pc1", black = boxedIn)))
    assertFalse(finder.mayHoldPuzzle(game(white = "Ka1 Rb1 Pc1", black = boxedIn).position))
  }

  @Test fun theStartHoldsNoPuzzle() {
    assertNull(PuzzleFinder(glinski).puzzle(at = Game(glinski)))
  }

  // MARK: - Every puzzle it finds

  /// In random games, where mates are common: a puzzle wherever exactly one move mates in two
  /// and none mates in one, and nowhere else. Its line is that move, a reply, and mate.
  @Test fun setsAPuzzleOnlyWhereOneMoveMates() {
    val finder = PuzzleFinder(glinski)
    finder.longest = 2
    var puzzles = 0
    var twoAnswers = 0
    for (seed in 1uL..12uL) {
      randomGames(glinski, seed = seed, plies = 140) { played ->
        if (played.outcome != null) return@randomGames
        val start = Game(glinski, from = played.position)
        val mating = MateSolverTests.matingMoves(start.position, within = 2)
        val puzzle = finder.puzzle(at = start)
        if (mating.size != 1 || mating.values.first() != 2) {
          assertNull("${mating.size} moves mate after ${played.moves.size} moves, seed $seed", puzzle)
          if (mating.size > 1 && !mating.values.contains(1)) twoAnswers += 1
          return@randomGames
        }
        puzzles += 1
        val line = puzzle!!.line
        assertEquals(3, line.size)
        assertEquals(mating.keys.first(), line[0])
        val end = start.playing(line[0]).game.playing(line[1]).game.playing(line[2]).game
        assertEquals(Outcome.checkmate(winner = start.sideToMove), end.outcome)
      }
    }
    assertTrue("random games should hold puzzles to find", puzzles >= 5)
    assertTrue("and mates with two answers to pass over", twoAnswers >= 5)
  }

  /// With two moves to go the solver has one good move, and the defender has not given in: no
  /// other reply to the first move holds out longer.
  @Test fun theDefenderHoldsOutInAMateInThree() {
    val start = game(white = mateInThree.white, black = mateInThree.black)
    val puzzle = PuzzleFinder(glinski).puzzle(at = start)!!
    val afterKey = start.position.applying(puzzle.line[0])
    val afterReply = afterKey.applying(puzzle.line[1])
    assertFalse("the reply allows no mate at once", MateSolverTests.canMate(afterReply, within = 1))
    val answers = MateSolverTests.matingMoves(afterReply, within = 2)
    assertEquals("one move keeps the mate", listOf(puzzle.line[2]), answers.keys.toList())
  }
}
